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
        .dearShotDialog(
            isPresented: confirmDeletion,
            icon: "person.crop.circle.badge.minus",
            title: "Delete your DearShot account?",
            message: "Your account data will be deleted and you will be signed out."
        ) {
            Button("Delete account", role: .destructive) {
                confirmDeletion = false
                Task { await model.deleteAccount() }
            }
            .buttonStyle(DecisionButtonStyle())
            Button("Cancel", role: .cancel) { confirmDeletion = false }
                .buttonStyle(DecisionButtonStyle(secondary: true))
        }
        .dearShotDialog(
            isPresented: model.failed && !confirmDeletion,
            icon: "exclamationmark.circle",
            title: "Could not complete the account request"
        ) {
            Button("OK", action: model.clearFailure)
                .buttonStyle(DecisionButtonStyle())
        }
    }
}
