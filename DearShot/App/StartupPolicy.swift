import SwiftUI

struct StartupPolicy: Decodable {
    let maintenance: Bool
    let forceUpdate: Bool
    let minimumSupportedVersion: String

    static func fetch(baseURL: URL, locale: String) async throws -> Self {
        let endpoint = baseURL.appending(path: "app-config")
        var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false)!
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
        components.queryItems = [
            URLQueryItem(name: "platform", value: "ios"),
            URLQueryItem(name: "appVersion", value: version),
            URLQueryItem(name: "locale", value: locale),
        ]
        let request = URLRequest(url: components.url!, timeoutInterval: 5)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(Self.self, from: data)
    }
}

struct StartupNotice: View {
    let policy: StartupPolicy
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: policy.maintenance ? "wrench.and.screwdriver" : "arrow.down.app")
                .font(.largeTitle)
                .foregroundStyle(Brand.accent)
            Text(policy.maintenance ? "startup.maintenance.title" : "startup.update.title")
                .font(.title2.bold())
            Text(policy.maintenance ? "startup.maintenance.body" : "startup.update.body")
                .multilineTextAlignment(.center)
            if !policy.maintenance {
                Text(policy.minimumSupportedVersion)
                    .font(.subheadline.monospacedDigit())
            }
            Button("startup.retry", action: onRetry)
                .buttonStyle(.borderedProminent)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(Brand.ink)
        .background(Brand.paper.ignoresSafeArea())
    }
}
