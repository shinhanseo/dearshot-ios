import AuthenticationServices
import SwiftUI

struct AccountSection: View {
    @Environment(\.locale) private var locale
    @State private var appleNonce = UUID().uuidString
    @State private var confirmDeletion = false
    let model: AccountModel

    var body: some View {
        Section("Account") {
            if let session = model.session {
                Text(session.user?.displayName ?? "DearShot")
                Button("Sign out") { Task { await model.logout() } }
                Button("Delete account", role: .destructive) { confirmDeletion = true }
            } else {
                if model.providers.appleEnabled {
                    SignInWithAppleButton(.signIn) { request in
                        let nonce = UUID().uuidString
                        appleNonce = nonce
                        request.nonce = nonce
                    } onCompletion: { result in
                        let nonce = appleNonce
                        Task { await model.completeApple(result, nonce: nonce) }
                    }
                    .signInWithAppleButtonStyle(.black)
                    .frame(height: 48)
                }
                if locale.language.languageCode?.identifier == "ko" {
                    if model.providers.kakaoEnabled {
                        Button("Sign in with Kakao") { Task { await model.signInWithKakao() } }
                    }
                } else if model.providers.googleEnabled {
                    Button("Sign in with Google") { Task { await model.signInWithGoogle() } }
                }
                if !model.providers.appleEnabled &&
                    !(locale.language.languageCode?.identifier == "ko" ? model.providers.kakaoEnabled : model.providers.googleEnabled) {
                    Text("You can use the camera without signing in.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            if model.isWorking { ProgressView() }
        }
        .disabled(model.isWorking)
        .confirmationDialog("Delete your DearShot account?", isPresented: $confirmDeletion, titleVisibility: .visible) {
            Button("Delete account", role: .destructive) { Task { await model.deleteAccount() } }
        } message: {
            Text("Your account data will be deleted and you will be signed out.")
        }
        .alert("Could not complete the account request", isPresented: Binding(
            get: { model.failed },
            set: { if !$0 { model.clearFailure() } }
        )) { Button("OK", role: .cancel) {} }
    }
}
