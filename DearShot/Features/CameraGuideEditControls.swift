import SwiftUI

struct CameraGuideEditControls: View {
    let onReset: () -> Void
    let onDone: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                hint.fixedSize()
                actions
            }
            VStack(alignment: .leading, spacing: 8) {
                hint
                actions
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Brand.paper, in: RoundedRectangle(cornerRadius: 18))
    }

    private var hint: some View {
        Text("Drag to move. Pinch to resize.")
            .font(.caption.weight(.medium))
            .foregroundStyle(Brand.ink)
    }

    private var actions: some View {
        HStack(spacing: 8) {
            Button("Reset", action: onReset)
                .buttonStyle(.borderless)
            Button("Done", action: onDone)
                .buttonStyle(.borderedProminent)
        }
        .font(.footnote.weight(.semibold))
        .fixedSize()
    }
}
