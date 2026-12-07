import SwiftUI

@main
struct DearShotApp: App {
    private static let baseURL = URL(string: "https://api.dearshot.kr/api/v1/")!
    private let catalog = RemoteCompositionCatalog(
        baseURL: Self.baseURL,
        locale: Locale.preferredLanguages.first?.hasPrefix("ko") == true ? "ko-KR" : "en-US"
    )
    @State private var welcomeCompleted: Bool
    @State private var account = AccountModel(
        api: AccountAPI(baseURL: Self.baseURL),
        providers: AccountProviders()
    )
    @State private var camera = CameraModel(
        camera: CameraService(),
        photoStore: PhotoStore(
            directory: .cachesDirectory
                .appending(path: "Captures")
                .appending(path: UUID().uuidString)
        )
    )

    init() {
        let completed = UserDefaults.standard.bool(forKey: "dearshot.welcome.completed")
        #if targetEnvironment(simulator)
        let reset = ProcessInfo.processInfo.arguments.contains("--reset-welcome")
        _welcomeCompleted = State(initialValue: completed && !reset)
        #else
        _welcomeCompleted = State(initialValue: completed)
        #endif
    }

    private func completeWelcome() {
        UserDefaults.standard.set(true, forKey: "dearshot.welcome.completed")
        welcomeCompleted = true
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if welcomeCompleted || account.session != nil {
                    CameraScreen(model: camera, catalog: catalog, account: account, api: RecommendationAPI(baseURL: Self.baseURL))
                } else {
                    WelcomeScreen(account: account, onContinue: completeWelcome)
                }
            }
            .onChange(of: account.session != nil) { _, signedIn in
                if signedIn { completeWelcome() }
            }
            .onAppear { account.providers.configureKakao() }
            .onOpenURL { account.providers.open($0) }
            .tint(Brand.accent)
            .preferredColorScheme(.light)
        }
    }
}

enum Brand {
    static let paper = Color(red: 0.97, green: 0.95, blue: 0.91)
    static let ink = Color(red: 0.16, green: 0.14, blue: 0.12)
    static let accent = Color(red: 0.67, green: 0.26, blue: 0.19)
}
