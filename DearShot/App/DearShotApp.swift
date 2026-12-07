import SwiftUI

@main
struct DearShotApp: App {
    private let catalog = RemoteCompositionCatalog(
        baseURL: URL(string: "https://api.dearshot.kr/api/v1/")!,
        locale: Locale.preferredLanguages.first?.hasPrefix("ko") == true ? "ko-KR" : "en-US"
    )
    @State private var camera = CameraModel(
        camera: CameraService(),
        photoStore: PhotoStore(
            directory: .cachesDirectory
                .appending(path: "Captures")
                .appending(path: UUID().uuidString)
        )
    )

    var body: some Scene {
        WindowGroup {
            CameraScreen(model: camera, catalog: catalog)
                .tint(Brand.accent)
        }
    }
}

enum Brand {
    static let paper = Color(red: 0.97, green: 0.95, blue: 0.91)
    static let ink = Color(red: 0.16, green: 0.14, blue: 0.12)
    static let accent = Color(red: 0.67, green: 0.26, blue: 0.19)
}
