import SwiftUI

struct WelcomeScreen: View {
    let account: AccountModel
    let onContinue: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: "viewfinder")
                    .font(.system(size: 36, weight: .light))
                    .foregroundStyle(Brand.accent)
                    .accessibilityHidden(true)
                Text("DearShot")
                    .font(.largeTitle.weight(.semibold))
                    .foregroundStyle(Brand.ink)
                    .accessibilityAddTraits(.isHeader)
                Text("Find a composition and take the shot.")
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 24)
            .padding(.top, 32)

            List {
                AccountSection(model: account)
                    .listRowBackground(Color.white.opacity(0.58))
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)

            Button(action: onContinue) {
                Text("Continue without signing in")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(.bordered)
            .disabled(account.isWorking)
            .accessibilityIdentifier("continue-as-guest")
            .padding(.horizontal, 24)
            .padding(.bottom, 18)
        }
        .background(Brand.paper.ignoresSafeArea())
    }
}
