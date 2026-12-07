import Foundation

struct RemoteCompositionCatalog: CompositionCatalog {
    private struct Items<Item: Decodable>: Decodable {
        let items: [Item]
    }

    private struct Page: Decodable {
        let items: [Composition]
        let nextCursor: String?
        let hasNext: Bool
    }

    enum CatalogError: Error {
        case invalidURL
        case badResponse
        case httpStatus(Int)
        case invalidPagination
    }

    private let baseURL: URL
    private let session: URLSession
    private let locale: String

    init(baseURL: URL, session: URLSession = .shared, locale: String) {
        self.baseURL = baseURL
        self.session = session
        self.locale = locale
    }

    func scenes() async throws -> [SceneCategory] {
        let response: Items<SceneCategory> = try await get(path: ["scenes"])
        return response.items.filter(\.active)
    }

    func compositions(scene: String) async throws -> [Composition] {
        var cursor: String?
        var seenCursors = Set<String>()
        var compositions: [Composition] = []
        repeat {
            var query = [URLQueryItem(name: "scene", value: scene)]
            if let cursor { query.append(URLQueryItem(name: "cursor", value: cursor)) }
            let page: Page = try await get(path: ["templates"], query: query)
            compositions.append(contentsOf: page.items)
            guard page.hasNext else { return compositions }
            guard let next = page.nextCursor, seenCursors.insert(next).inserted else {
                throw CatalogError.invalidPagination
            }
            cursor = next
        } while cursor != nil
        return compositions
    }

    func detail(for composition: Composition) async throws -> CompositionDetail {
        try await get(
            path: ["templates", composition.id],
            query: [URLQueryItem(name: "version", value: String(composition.version))]
        )
    }

    private func get<Value: Decodable>(path: [String], query: [URLQueryItem] = []) async throws -> Value {
        let url = path.reduce(baseURL) { $0.appending(path: $1, directoryHint: .notDirectory) }
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        components?.queryItems = [URLQueryItem(name: "locale", value: locale)] + query
        guard let requestURL = components?.url else { throw CatalogError.invalidURL }

        let (data, response) = try await session.data(from: requestURL)
        guard let response = response as? HTTPURLResponse else { throw CatalogError.badResponse }
        guard (200..<300).contains(response.statusCode) else {
            throw CatalogError.httpStatus(response.statusCode)
        }
        return try JSONDecoder().decode(Value.self, from: data)
    }
}
