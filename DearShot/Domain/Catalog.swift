import Foundation

struct SceneCategory: Decodable, Identifiable, Sendable {
    let key: String
    let displayName: String
    let templateCount: Int
    let active: Bool

    var id: String { key }
}

struct Composition: Decodable, Identifiable, Sendable {
    let id: String
    let version: Int
    let title: String
    let summary: String
    let thumbnailUrl: URL
    let previewUrl: URL

    var versionedID: String { "\(id):\(version)" }
}

struct CompositionDetail: Decodable, Sendable {
    struct Guide: Decodable, Sendable {
        struct SubjectBox: Decodable, Sendable {
            let left: Double
            let top: Double
            let right: Double
            let bottom: Double
        }

        let targetSubjectBox: SubjectBox?
        let type: String
        let assetUrl: URL
        let referenceWidth: Int
        let referenceHeight: Int

        var aspectRatio: Double {
            guard referenceWidth > 0, referenceHeight > 0 else { return 9.0 / 16 }
            return Double(referenceWidth) / Double(referenceHeight)
        }
    }

    let id: String
    let version: Int
    let title: String
    let summary: String
    let previewUrl: URL
    let thumbnailUrl: URL
    let guide: Guide
}

protocol CompositionCatalog: Sendable {
    func scenes() async throws -> [SceneCategory]
    func compositions(scene: String) async throws -> [Composition]
    func detail(id: String, version: Int) async throws -> CompositionDetail
}


extension CompositionCatalog {
    func detail(for composition: Composition) async throws -> CompositionDetail {
        try await detail(id: composition.id, version: composition.version)
    }
}
