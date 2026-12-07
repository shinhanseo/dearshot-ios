import SwiftUI

struct CurrentCompositionSheet: View {
    let detail: CompositionDetail
    @Binding var isGuideVisible: Bool
    let onSelectAnother: () -> Void
    let onAnalyze: (() -> Void)?
    let onClear: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            CompositionSheetHeader(title: "Current composition", onClose: onClose)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(alignment: .center, spacing: 14) {
                        RemotePhoto(url: detail.thumbnailUrl, mode: .fill)
                            .frame(width: 54, height: 78)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        VStack(alignment: .leading, spacing: 6) {
                            Text(detail.title).font(.headline)
                            Text(detail.summary).font(.footnote).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(.white.opacity(0.58), in: RoundedRectangle(cornerRadius: 16))

                    Toggle("Show guide", isOn: $isGuideVisible)
                        .font(.subheadline.weight(.medium))
                        .padding(12)

                    VStack(spacing: 0) {
                        row("Choose another composition", icon: "square.grid.2x2", action: onSelectAnother)
                        if let onAnalyze {
                            Divider().padding(.horizontal, 14)
                            row("Analyze scene again", icon: "viewfinder", action: onAnalyze)
                        }
                        Divider().padding(.horizontal, 14)
                        row("Clear guide", icon: "xmark.circle", action: onClear)
                    }
                    .background(.white.opacity(0.58), in: RoundedRectangle(cornerRadius: 16))
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
            }
        }
        .foregroundStyle(Brand.ink)
        .background(Brand.paper.ignoresSafeArea())
        .presentationDragIndicator(.visible)
        .presentationDetents([.medium, .large])
    }

    private func row(_ title: LocalizedStringKey, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .foregroundStyle(Brand.accent)
                    .frame(width: 22)
                Text(title)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
