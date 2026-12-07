import AuthenticationServices
import GoogleSignIn
import KakaoSDKAuth
import KakaoSDKCommon
import KakaoSDKUser
import UIKit

struct AccountProviders {
    private let bundle = Bundle.main

    var appleEnabled: Bool { setting("DearShotAppleSignIn") == "YES" }
    var googleEnabled: Bool {
        !setting("DearShotGoogleClientID").isEmpty && !setting("DearShotGoogleServerClientID").isEmpty
    }
    var kakaoEnabled: Bool { !setting("DearShotKakaoAppKey").isEmpty }

    @MainActor
    func configureKakao() {
        if kakaoEnabled { KakaoSDK.initSDK(appKey: setting("DearShotKakaoAppKey")) }
    }

    @MainActor
    func open(_ url: URL) {
        if kakaoEnabled, AuthApi.isKakaoTalkLoginUrl(url) {
            _ = AuthController.handleOpenUrl(url: url)
        } else if googleEnabled {
            _ = GIDSignIn.sharedInstance.handle(url)
        }
    }

    @MainActor
    func google(nonce: String) async throws -> String {
        guard googleEnabled, let presenter = presentationController else { throw Failure.unconfigured }
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(
            clientID: setting("DearShotGoogleClientID"),
            serverClientID: setting("DearShotGoogleServerClientID")
        )
        let result = try await GIDSignIn.sharedInstance.signIn(
            withPresenting: presenter,
            hint: nil,
            additionalScopes: nil,
            nonce: nonce
        )
        guard let token = result.user.idToken?.tokenString else { throw Failure.missingToken }
        return token
    }

    @MainActor
    func kakao() async throws -> String {
        guard kakaoEnabled else { throw Failure.unconfigured }
        return try await withCheckedThrowingContinuation { continuation in
            let complete: (OAuthToken?, Error?) -> Void = { token, error in
                if let error { continuation.resume(throwing: error) }
                else if let token { continuation.resume(returning: token.accessToken) }
                else { continuation.resume(throwing: Failure.missingToken) }
            }

            if UserApi.isKakaoTalkLoginAvailable() {
                UserApi.shared.loginWithKakaoTalk(completion: complete)
            } else {
                UserApi.shared.loginWithKakaoAccount(completion: complete)
            }
        }
    }

    private func setting(_ key: String) -> String {
        bundle.object(forInfoDictionaryKey: key) as? String ?? ""
    }

    @MainActor
    private var presentationController: UIViewController? {
        let root = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }?
            .keyWindow?.rootViewController
        var controller = root
        while let presented = controller?.presentedViewController { controller = presented }
        return controller
    }

    enum Failure: Error { case unconfigured, missingToken }
}
