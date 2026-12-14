import SwiftUI

@main
struct DearShotApp: App {
    private static let baseURL = URL(string: "https://api.dearshot.kr/api/v1/")!
    private static let locale = Locale.preferredLanguages.first?.hasPrefix("ko") == true ? "ko-KR" : "en-US"
    @Environment(\.scenePhase) private var scenePhase
    @State private var startupPolicy: StartupPolicy?
    @State private var checkedStartupPolicy = false
    @State private var checkingStartupPolicy = false
    private let analytics = AnalyticsTracker()
    private let catalog = RemoteCompositionCatalog(
        baseURL: Self.baseURL,
        locale: Self.locale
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

    private func refreshStartupPolicy() async {
        guard !checkingStartupPolicy else { return }
        checkingStartupPolicy = true
        defer { checkingStartupPolicy = false }
        do {
            startupPolicy = try await StartupPolicy.fetch(baseURL: Self.baseURL, locale: Self.locale)
        } catch is CancellationError {
            return
        } catch {
            // Retain any known restriction when the network is unavailable.
        }
        if !Task.isCancelled { checkedStartupPolicy = true }
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if let policy = startupPolicy, policy.maintenance || policy.forceUpdate {
                    StartupNotice(policy: policy) { Task { await refreshStartupPolicy() } }
                } else if !checkedStartupPolicy {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Brand.paper.ignoresSafeArea())
                } else if account.session != nil || (welcomeCompleted && onboardingCompleted) {
                    CameraScreen(model: camera, catalog: catalog, account: account, api: RecommendationAPI(baseURL: Self.baseURL), analytics: analytics)
                } else if !onboardingCompleted {
                    OnboardingScreen(onContinue: completeOnboarding)
                } else {
                    WelcomeScreen(account: account, onContinue: completeWelcome)
                }
            }
            .task { await refreshStartupPolicy() }
            .onChange(of: scenePhase) { previous, phase in
                if previous == .background && phase == .active {
                    Task { await refreshStartupPolicy() }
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
