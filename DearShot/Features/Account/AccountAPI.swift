import Foundation
import Security

struct MemberSession: Codable {
    struct Member: Codable {
        let displayName: String
    }

    let accessToken: String
    let refreshToken: String
    var user: Member?
    let accessTokenExpiresAt: String?

    mutating func keepProfile(from previous: MemberSession) {
        if user == nil { user = previous.user }
    }
}

struct AccountAPI {
    struct Failure: Error { let status: Int }

    struct Device: Encodable {
        let installationId: UUID
        let platform = "IOS"
        let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0"
    }

    struct AppleRequest: Encodable {
        let idToken: String
        let authorizationCode: String
        let nonce: String
        let device: Device
    }

    struct GoogleRequest: Encodable {
        let idToken: String
        let nonce: String
        let device: Device
    }

    struct KakaoRequest: Encodable {
        let accessToken: String
        let device: Device
    }

    private struct GuestRequest: Encodable {
        let installationId: UUID
        let appVersion: String
        let locale: String
    }

    private struct ConsentRequest: Encodable {
        let enabled: Bool
        let noticeVersion = "camera-ai-v2"
    }

    private struct RefreshRequest: Encodable { let refreshToken: String }
    private let baseURL: URL

    init(baseURL: URL) { self.baseURL = baseURL }

    func apple(_ input: AppleRequest) async throws -> MemberSession {
        try await signIn("auth/apple", input)
    }

    func google(_ input: GoogleRequest) async throws -> MemberSession {
        try await signIn("auth/google", input)
    }

    func kakao(_ input: KakaoRequest) async throws -> MemberSession {
        try await signIn("auth/kakao", input)
    }

    func guest(device: Device, locale: String) async throws -> MemberSession {
        try await signIn("auth/guest", GuestRequest(
            installationId: device.installationId, appVersion: device.appVersion, locale: locale
        ))
    }

    func consent(enabled: Bool, accessToken: String) async throws {
        _ = try await send(
            "me/ai-analysis-consent", method: "PUT",
            body: JSONEncoder().encode(ConsentRequest(enabled: enabled)),
            bearer: accessToken
        )
    }

    func refresh(_ token: String) async throws -> MemberSession {
        try await signIn("auth/refresh", RefreshRequest(refreshToken: token))
    }

    func logout(_ session: MemberSession) async throws {
        _ = try await send(
            "auth/logout", method: "POST",
            body: JSONEncoder().encode(RefreshRequest(refreshToken: session.refreshToken)),
            bearer: session.accessToken
        )
    }

    func deleteAccount(_ session: MemberSession) async throws {
        _ = try await send("me", method: "DELETE", bearer: session.accessToken)
    }

    private func signIn<Input: Encodable>(_ path: String, _ input: Input) async throws -> MemberSession {
        let data = try await send(path, method: "POST", body: JSONEncoder().encode(input))
        return try JSONDecoder().decode(MemberSession.self, from: data)
    }

    private func send(_ path: String, method: String, body: Data? = nil, bearer: String? = nil) async throws -> Data {
        var request = URLRequest(url: baseURL.appending(path: path), timeoutInterval: 20)
        request.httpMethod = method
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        if let bearer {
            request.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization")
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let response = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        guard (200..<300).contains(response.statusCode) else { throw Failure(status: response.statusCode) }
        return data
    }
}

struct AccountKeychain {
    private let query: [String: Any]

    init(account: String = "member") {
        query = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "com.hanseo.dearshot.ios.session",
        kSecAttrAccount as String: account,
        ]
    }

    func load() -> MemberSession? {
        var request = query
        request[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(MemberSession.self, from: data)
    }

    func save(_ session: MemberSession) throws {
        let data = try JSONEncoder().encode(session)
        let update = [kSecValueData as String: data]
        var status = SecItemUpdate(query as CFDictionary, update as CFDictionary)
        if status == errSecItemNotFound {
            var item = query
            item[kSecValueData as String] = data
            item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            status = SecItemAdd(item as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw KeychainFailure(status: status) }
    }

    func clear() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainFailure(status: status)
        }
    }

    private struct KeychainFailure: Error { let status: OSStatus }
}
