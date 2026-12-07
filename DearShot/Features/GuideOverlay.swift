import SwiftUI
import WebKit

struct GuideOverlay: View {
    let guide: CompositionDetail.Guide
    @State private var svg: Data?

    var body: some View {
        Group {
            switch guide.type {
            case "SVG_OVERLAY":
                if let svg { SVGImage(data: svg) }
            case "RASTER_OVERLAY":
                AsyncImage(url: guide.assetUrl) { image in image.resizable() }
                    placeholder: { Color.clear }
            default:
                Color.clear
            }
        }
        .aspectRatio(guide.aspectRatio, contentMode: .fit)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
        .task(id: guide.assetUrl) {
            svg = nil
            guard guide.type == "SVG_OVERLAY", guide.assetUrl.scheme == "https" else { return }
            guard let (bytes, response) = try? await URLSession.shared.data(from: guide.assetUrl),
                  let response = response as? HTTPURLResponse,
                  (200..<300).contains(response.statusCode),
                  bytes.count <= 4_000_000, !Task.isCancelled else { return }
            svg = bytes
        }
    }
}

private struct SVGImage: UIViewRepresentable {
    let data: Data

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        configuration.websiteDataStore = .nonPersistent()
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.isScrollEnabled = false
        webView.loadHTMLString("""
            <meta name="viewport" content="width=device-width, initial-scale=1">
            <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src data:; style-src 'unsafe-inline'">
            <style>html,body,img{margin:0;width:100%;height:100%}img{object-fit:contain}</style>
            <img src="data:image/svg+xml;base64,\(data.base64EncodedString())">
            """, baseURL: nil)
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
