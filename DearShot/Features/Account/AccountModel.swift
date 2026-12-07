import AuthenticationServices
import Foundation
import Observation

@MainActor
@Observable
final class AccountModel {
    private let api: AccountAPI
    private let keychain = AccountKeychain()
    private let guestKeychain = AccountKeychain(account: "guest")
    private var guest: MemberSession?
    private var analysisAuthentication: Task<String?, Error>?
    private var analysisAuthorizationRevision = 0
    private let device: AccountAPI.Device
    private(set) var session: MemberSession?
    private(set) var isWorking = false
    private(set) var failed = false
    let providers: AccountProviders

    init(api: AccountAPI, providers: AccountProviders) {
        self.api = api
        self.providers = providers
        let defaults = UserDefaults.standard
        let key = "dearshot.account.installationId"
        let existing = defaults.string(forKey: key).flatMap(UUID.init(uuidString:))
        let id = existing ?? UUID()
        defaults.set(id.uuidString, forKey: key)
        device = AccountAPI.Device(installationId: id)
        session = keychain.load()
        guest = guestKeychain.load()
    }

    func completeApple(_ result: Result<ASAuthorization, Error>, nonce: String) async {
        await perform {
            let authorization = try result.get()
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let idToken = credential.identityToken.flatMap({ String(data: $0, encoding: .utf8) }),
                  let code = credential.authorizationCode.flatMap({ String(data: $0, encoding: .utf8) })
            else { throw AccountProviders.Failure.missingToken }
            try await save(api.apple(.init(idToken: idToken, authorizationCode: code, nonce: nonce, device: device)))
        }
    }

    func signInWithGoogle() async {
        await perform {
            let nonce = UUID().uuidString
            let token = try await providers.google(nonce: nonce)
            try await save(api.google(.init(idToken: token, nonce: nonce, device: device)))
        }
    }

    func signInWithKakao() async {
        await perform {
            let token = try await providers.kakao()
            try await save(api.kakao(.init(accessToken: token, device: device)))
        }
    }

    func logout() async {
        await endSession(api.logout)
    }

    func deleteAccount() async {
        await endSession(api.deleteAccount)
    }

    func authorizeAnalysis(_ enabled: Bool, locale: String) async throws -> String? {
        let previous = analysisAuthentication
        analysisAuthorizationRevision += 1
        let revision = analysisAuthorizationRevision
        let task = Task { @MainActor in
            _ = try? await previous?.value
            guard let token = try await self.analysisToken(locale: locale, createGuest: enabled) else {
                return nil as String?
            }
            try await self.api.consent(enabled: enabled, accessToken: token)
            return token
        }
        analysisAuthentication = task
        defer { if revision == analysisAuthorizationRevision { analysisAuthentication = nil } }
        return try await task.value
    }

    private func analysisToken(locale: String, createGuest: Bool) async throws -> String? {
        let member = session
        let existing = member ?? guest
        let store = member == nil ? guestKeychain : keychain
        if let existing, let value = existing.accessTokenExpiresAt {
            let format = ISO8601DateFormatter()
            format.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let expiry = format.date(from: value), expiry.timeIntervalSinceNow > 90 {
                return existing.accessToken
            }
        }
        let updated: MemberSession
        if let existing {
            do {
                var refreshed = try await api.refresh(existing.refreshToken)
                refreshed.keepProfile(from: existing)
                updated = refreshed
            } catch let error as AccountAPI.Failure where error.status == 401 && member == nil {
                if !createGuest { return nil }
                updated = try await api.guest(device: device, locale: locale)
            }
        } else {
            guard createGuest else { return nil }
            updated = try await api.guest(device: device, locale: locale)
        }
        try store.save(updated)
        if member == nil { guest = updated }
        else { session = updated }
        return updated.accessToken
    }

    func clearFailure() { failed = false }

    private func save(_ newSession: MemberSession) throws {
        try keychain.save(newSession)
        session = newSession
    }

    private func endSession(_ operation: (MemberSession) async throws -> Void) async {
        guard let session else { return }
        await perform {
            do {
                try await operation(session)
            } catch let error as AccountAPI.Failure where error.status == 401 {
                var refreshed = try await api.refresh(session.refreshToken)
                refreshed.keepProfile(from: session)
                try save(refreshed)
                try await operation(refreshed)
            }
            try keychain.clear()
            self.session = nil
        }
    }

    private func perform(_ action: () async throws -> Void) async {
        guard !isWorking else { return }
        isWorking = true
        failed = false
        defer { isWorking = false }
        do { try await action() }
        catch is CancellationError {}
        catch let error as ASAuthorizationError where error.code == .canceled {}
        catch { failed = true }
    }
}
