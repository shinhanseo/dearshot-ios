import SwiftUI

struct ExampleThumbnailBounds: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

struct CameraExampleIntro: View {
    let url: URL
    let destination: CGRect?
    let onDock: () -> Void
    let onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var image: UIImage?
    @State private var docking = false

    var body: some View {
        GeometryReader { geometry in
            if let image {
                let width = min(geometry.size.width * 0.62, geometry.size.height * 0.62 * 9 / 16)
                let origin = CGPoint(x: geometry.size.width / 2, y: geometry.size.height / 2)
                let target = destination ?? CGRect(x: origin.x, y: origin.y, width: 32, height: 40)
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: docking ? target.width : width,
                           height: docking ? target.height : width * 16 / 9)
                    .clipShape(RoundedRectangle(cornerRadius: docking ? 6 : 16))
                    .shadow(color: .black.opacity(docking ? 0 : 0.3), radius: 12, y: 8)
                    .position(docking ? CGPoint(x: target.midX, y: target.midY) : origin)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: url) { await animate() }
    }

    private func animate() async {
        guard !reduceMotion else { onDock(); onFinish(); return }
        do {
            let request = URLRequest(url: url, timeoutInterval: 2.5)
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let response = response as? HTTPURLResponse,
                  (200..<300).contains(response.statusCode),
                  let loaded = UIImage(data: data) else { onDock(); onFinish(); return }
            try Task.checkCancellation()
            image = loaded
            try await Task.sleep(for: .milliseconds(1400))
            withAnimation(.easeInOut(duration: 0.65)) {
                onDock()
                docking = true
            }
            try await Task.sleep(for: .milliseconds(650))
            onFinish()
        } catch {
            if !Task.isCancelled { onDock(); onFinish() }
        }
    }
}
