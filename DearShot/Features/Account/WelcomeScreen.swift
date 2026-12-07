import AuthenticationServices
import SwiftUI

struct WelcomeScreen: View {
    let account: AccountModel
    var onClose: (() -> Void)?
    var onContinue: (() -> Void)?
    @State private var appleNonce = ""

    @Environment(\.locale) private var locale

    var body: some View {
        EntryLayout(onClose: onClose) {
            VStack(spacing: 14) {
                EntryArtwork()
                Text("Good moments, framed your way.")
                    .font(.title2.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Text(onContinue == nil ? "Sign in to save your favorite templates." : "Sign in or start as a guest to find your next composition.")
                    .font(.subheadline)
                    .foregroundStyle(Brand.ink.opacity(0.70))
            }
            .multilineTextAlignment(.center)
        } actions: {
            VStack(spacing: 12) {
                SignInWithAppleButton(.signIn) { request in
                    let nonce = UUID().uuidString
                    appleNonce = nonce
                    request.nonce = nonce
                } onCompletion: { result in
                    let nonce = appleNonce
                    Task { await account.completeApple(result, nonce: nonce) }
                }
                .signInWithAppleButtonStyle(.black)
                .frame(height: 52)
                .disabled(!account.providers.appleEnabled)

                if locale.language.languageCode?.identifier == "ko" {
                    providerButton("Sign in with Kakao", mark: "kakaoLogin",
                                   color: Color(red: 1, green: 0.90, blue: 0),
                                   enabled: account.providers.kakaoEnabled) {
                        Task { await account.signInWithKakao() }
                    }
                } else {
                    providerButton("Sign in with Google", mark: "googleLogin", color: .white,
                                   enabled: account.providers.googleEnabled) {
                        Task { await account.signInWithGoogle() }
                    }
                }

                if let onContinue {
                    Button(action: onContinue) {
                        Text("Start as a guest")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .foregroundStyle(.white)
                            .background(Brand.accent, in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("continue-as-guest")
                    Text("You can get composition recommendations and take photos as a guest.")
                        .font(.footnote)
                        .foregroundStyle(Brand.ink.opacity(0.70))
                        .multilineTextAlignment(.center)
                }
                if !account.providers.appleEnabled ||
                    !(locale.language.languageCode?.identifier == "ko" ? account.providers.kakaoEnabled : account.providers.googleEnabled) {
                    Text("Some sign-in options are unavailable in this build.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                if account.isWorking { ProgressView() }
                if account.failed {
                    Text("Could not complete the account request")
                        .font(.footnote)
                        .foregroundStyle(Brand.accent)
                }
            }
            .disabled(account.isWorking)
        }
    }

    private func providerButton(_ title: LocalizedStringKey, mark: String, color: Color,
                                enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Brand.ink)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(color, in: RoundedRectangle(cornerRadius: 12))
                .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Brand.ink.opacity(0.13)) }
                .overlay(alignment: .leading) {
                    Image(mark)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 27, height: 27)
                        .padding(.leading, 14)
                        .accessibilityHidden(true)
                }
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.57)
        .disabled(!enabled)
    }
}

struct OnboardingScreen: View {
    let onContinue: () -> Void

    var body: some View {
        EntryLayout {
            VStack(spacing: 18) {
                EntryArtwork()
                Text("Good moments, framed your way.")
                    .font(.title2.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)

                VStack(alignment: .leading, spacing: 14) {
                    Label("Find a composition for your scene", systemImage: "viewfinder")
                    Label("Line up your shot with the guide", systemImage: "person.crop.rectangle")
                    Label("Get a tip after your first shot", systemImage: "camera")
                }
                .font(.subheadline)
                .foregroundStyle(Brand.ink.opacity(0.74))
                .padding(.top, 4)
            }
        } actions: {
            Button(action: onContinue) {
                Text("Get started")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .foregroundStyle(.white)
                    .background(Brand.accent, in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("onboarding-continue")
        }
    }
}

private struct EntryArtwork: View {
    var body: some View {
        Image("StartIllustration")
            .resizable()
            .scaledToFit()
            .frame(width: 200, height: 200)
            .accessibilityHidden(true)
    }
}

private struct EntryLayout<Hero: View, Actions: View>: View {
    var onClose: (() -> Void)?
    @ViewBuilder let hero: () -> Hero
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 20) {
                    Text("DearShot")
                        .font(.headline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .overlay(alignment: .trailing) {
                            if let onClose {
                                Button("Close", systemImage: "xmark", action: onClose)
                                    .labelStyle(.iconOnly)
                                    .frame(width: 44, height: 44)
                            }
                        }
                    Spacer(minLength: 8)
                    hero()
                    Spacer(minLength: 8)
                    actions()
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 18)
                .frame(minHeight: geometry.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .foregroundStyle(Brand.ink)
        .background(Brand.paper.ignoresSafeArea())
    }
}
