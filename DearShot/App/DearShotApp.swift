import SwiftUI

@main
struct DearShotApp: App {
    private static let baseURL = URL(string: "https://api.dearshot.kr/api/v1/")!
    private let analytics = AnalyticsTracker()
    private let catalog = RemoteCompositionCatalog(
        baseURL: Self.baseURL,
        locale: Locale.preferredLanguages.first?.hasPrefix("ko") == true ? "ko-KR" : "en-US"
    )
    @State private var welcomeCompleted: Bool
    @State private var onboardingCompleted: Bool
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
        let defaults = UserDefaults.standard
        let completed = defaults.bool(forKey: "dearshot.welcome.completed")
        let onboarded = defaults.bool(forKey: "dearshot.onboarding.v1")
        #if targetEnvironment(simulator)
        let reset = ProcessInfo.processInfo.arguments.contains("--reset-welcome")
        _welcomeCompleted = State(initialValue: completed && onboarded && !reset)
        _onboardingCompleted = State(initialValue: onboarded && !reset)
        #else
        _welcomeCompleted = State(initialValue: completed && onboarded)
        _onboardingCompleted = State(initialValue: onboarded)
        #endif
    }

    private func completeOnboarding() {
        UserDefaults.standard.set(true, forKey: "dearshot.onboarding.v1")
        onboardingCompleted = true
    }

    private func completeWelcome() {
        UserDefaults.standard.set(true, forKey: "dearshot.welcome.completed")
        welcomeCompleted = true
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if account.session != nil || (welcomeCompleted && onboardingCompleted) {
                    CameraScreen(model: camera, catalog: catalog, account: account, api: RecommendationAPI(baseURL: Self.baseURL), analytics: analytics)
                } else if !onboardingCompleted {
                    OnboardingScreen(onContinue: completeOnboarding)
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
