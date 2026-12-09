import SwiftUI

extension View {
    func dearShotDialog<Actions: View>(
        isPresented: Bool,
        icon: String,
        title: LocalizedStringKey,
        message: LocalizedStringKey? = nil,
        @ViewBuilder actions: () -> Actions
    ) -> some View {
        ZStack {
            self
                .accessibilityHidden(isPresented)
                .allowsHitTesting(!isPresented)

            if isPresented {
                Color.black.opacity(0.40)
                    .ignoresSafeArea()
                    .accessibilityHidden(true)

                ViewThatFits(in: .vertical) {
                    dialogCard(icon: icon, title: title, message: message, actions: actions())
                    ScrollView {
                        dialogCard(icon: icon, title: title, message: message, actions: actions())
                    }
                }
                .frame(maxWidth: 368)
                .padding(20)
                .accessibilityElement(children: .contain)
                .accessibilityAddTraits(.isModal)
            }
        }
    }
}

private func dialogCard<Actions: View>(
    icon: String,
    title: LocalizedStringKey,
    message: LocalizedStringKey?,
    actions: Actions
) -> some View {
    VStack(alignment: .leading, spacing: 14) {
        Image(systemName: icon)
            .font(.system(size: 21, weight: .semibold))
            .foregroundStyle(Brand.accent)
            .frame(width: 44, height: 44)
            .background(Brand.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
            .accessibilityHidden(true)
        Text(title)
            .font(.title3.bold())
            .accessibilityAddTraits(.isHeader)
        if let message {
            Text(message)
                .font(.subheadline)
                .foregroundStyle(Brand.ink.opacity(0.74))
                .fixedSize(horizontal: false, vertical: true)
        }
        VStack(spacing: 8) { actions }
            .padding(.top, 4)
    }
    .padding(24)
    .frame(maxWidth: .infinity, alignment: .leading)
    .foregroundStyle(Brand.ink)
    .background(Brand.paper, in: RoundedRectangle(cornerRadius: 28))
    .shadow(color: .black.opacity(0.16), radius: 20, y: 8)
}

struct DecisionButtonStyle: ButtonStyle {
    var secondary = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 48)
            .foregroundStyle(secondary ? Brand.ink : .white)
            .background(secondary ? Color.clear : Brand.accent, in: RoundedRectangle(cornerRadius: 14))
            .overlay {
                if secondary {
                    RoundedRectangle(cornerRadius: 14)
                        .strokeBorder(Brand.ink.opacity(0.20))
                }
            }
            .opacity(configuration.isPressed ? 0.76 : 1)
    }
}
