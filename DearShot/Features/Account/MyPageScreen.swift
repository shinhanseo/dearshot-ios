import SwiftUI

struct MyPageScreen: View {
    private enum AccountAction: String, Identifiable {
        case logout, delete
        var id: Self { self }
        var title: LocalizedStringKey { self == .logout ? "Sign out of DearShot?" : "Delete your DearShot account?" }
        var label: LocalizedStringKey { self == .logout ? "Sign out" : "Delete account" }
    }

    let account: AccountModel
    @Binding var aiEnabled: Bool
    let privacyURL: URL
    let guideURL: URL
    let onClose: () -> Void
    let onLogin: () -> Void
    let onPhotos: () -> Void

    @State private var action: AccountAction?
    @State private var accountDialogHeight: CGFloat = 250

    var body: some View {
        VStack(spacing: 0) {
            Text("My page")
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, minHeight: 58)
                .overlay(alignment: .leading) {
                    Button("Back", systemImage: "chevron.left", action: onClose)
                        .labelStyle(.iconOnly)
                        .font(.body.weight(.medium))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                        .buttonStyle(.plain)
                        .padding(.leading, 8)
                }

            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    if account.session == nil { guestCard }

                    section("Capture & composition") {
                        Button(action: onPhotos) {
                            row("Photos from this session", icon: "photo.on.rectangle")
                        }
                        .buttonStyle(.plain)
                    }

                    section("Capture settings") {
                        Toggle(isOn: $aiEnabled) {
                            Label {
                                Text("AI analysis")
                            } icon: {
                                badge("sparkles")
                            }
                        }
                        .font(.subheadline.weight(.semibold))
                        .tint(Brand.accent)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                    }

                    if account.session != nil {
                        section("Account") {
                            VStack(spacing: 0) {
                                Button { action = .logout } label: { row("Sign out") }
                                rule
                                Button { action = .delete } label: { row("Delete account", destructive: true) }
                            }
                            .buttonStyle(.plain)
                            .disabled(account.isWorking)
                        }
                    }

                    section("Service information") {
                        VStack(spacing: 0) {
                            Link(destination: guideURL) { row("App user guide", icon: "book", external: true) }
                            rule
                            Link(destination: privacyURL) { row("Privacy policy", icon: "hand.raised", external: true) }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 28)
            }
        }
        .foregroundStyle(Brand.ink)
        .background(Brand.paper.ignoresSafeArea())
        .sheet(item: $action) { action in
            accountDialog(action)
                .presentationDetents([.height(accountDialogHeight)])
                .presentationDragIndicator(.visible)
                .interactiveDismissDisabled(account.isWorking)
        }
    }

    private var guestCard: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                guestLabel.fixedSize()
                Spacer(minLength: 0)
                loginButton
            }
            VStack(alignment: .leading, spacing: 10) {
                guestLabel
                loginButton.frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.accent.opacity(0.09), in: RoundedRectangle(cornerRadius: 22))
    }

    private var guestLabel: some View {
        Label {
            Text("Using a guest account").font(.headline)
        } icon: {
            badge("person", size: 46)
        }
    }

    private var loginButton: some View {
        Button(action: onLogin) {
            Text("Sign in")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(Brand.accent, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func section<Content: View>(_ title: LocalizedStringKey,
                                       @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Brand.ink.opacity(0.70))
                .padding(.leading, 4)
                .accessibilityAddTraits(.isHeader)
            content()
                .background(.white.opacity(0.58), in: RoundedRectangle(cornerRadius: 18))
                .overlay {
                    RoundedRectangle(cornerRadius: 18)
                        .strokeBorder(Brand.ink.opacity(0.09))
                        .allowsHitTesting(false)
                }
        }
    }

    private func row(_ title: LocalizedStringKey, icon: String? = nil,
                     external: Bool = false, destructive: Bool = false) -> some View {
        HStack(spacing: 12) {
            if let icon { badge(icon) }
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(destructive ? Brand.accent : Brand.ink)
            Spacer()
            Image(systemName: external ? "arrow.up.right" : "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(minHeight: icon == nil ? 56 : 64)
        .contentShape(Rectangle())
    }

    private var rule: some View { Divider().padding(.horizontal, 16) }

    private func badge(_ icon: String, size: CGFloat = 36) -> some View {
        Image(systemName: icon)
            .font(.system(size: 17, weight: .medium))
            .foregroundStyle(Brand.accent)
            .frame(width: size, height: size)
            .background(Brand.accent.opacity(0.09), in: Circle())
            .accessibilityHidden(true)
    }

    private func accountDialog(_ selected: AccountAction) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 13) {
                badge(selected == .logout ? "rectangle.portrait.and.arrow.right" : "person.crop.circle.badge.minus", size: 44)
                Text(selected.title).font(.title3.bold()).accessibilityAddTraits(.isHeader)
                if selected == .logout {
                    Text("You can sign in again at any time.").foregroundStyle(.secondary)
                } else {
                    Text("Your DearShot account and data stored on the server will be deleted.")
                    Text("Photos saved to this device will stay.").foregroundStyle(.secondary)
                }
                if account.failed {
                    Text("Could not complete the account request").foregroundStyle(Brand.accent)
                }
                HStack {
                    Button("Cancel") { action = nil; account.clearFailure() }
                        .buttonStyle(.bordered)
                    Spacer()
                    Button(selected.label) {
                        Task {
                            switch selected {
                            case .logout: await account.logout()
                            case .delete: await account.deleteAccount()
                            }
                            if account.session == nil {
                                action = nil
                                onLogin()
                            }
                        }
                    }
                    .buttonStyle(.borderedProminent)
                }
                .disabled(account.isWorking)
                if account.isWorking { ProgressView() }
            }
            .font(.subheadline)
            .padding(.horizontal, 24)
            .padding(.top, 24)
            .padding(.bottom, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { geometry in
                ceil(geometry.size.height)
            } action: { height in
                if height > 0 { accountDialogHeight = height }
            }
        }
        .foregroundStyle(Brand.ink)
        .background(Brand.paper.ignoresSafeArea())
        .onAppear { account.clearFailure() }
    }
}
