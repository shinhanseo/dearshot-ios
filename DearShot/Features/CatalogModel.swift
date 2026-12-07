import Foundation
import Observation

@MainActor
@Observable
final class CatalogModel {
    enum Load<Value> {
        case idle, loading, loaded(Value), failed
    }

    private let catalog: any CompositionCatalog
    private(set) var scenes: Load<[SceneCategory]> = .idle
    private(set) var items: Load<[Composition]> = .idle
    var scene: SceneCategory?
    var selection: Composition?
    private(set) var isApplying = false
    private(set) var applyFailed = false

    init(catalog: any CompositionCatalog) {
        self.catalog = catalog
    }

    func loadScenes() async {
        scenes = .loading
        do {
            let list = try await catalog.scenes()
            try Task.checkCancellation()
            scenes = .loaded(list)
            if scene == nil { scene = list.first }
        } catch is CancellationError {
            scenes = .idle
        } catch {
            scenes = .failed
        }
    }

    func loadItems(for key: String?) async {
        selection = nil
        applyFailed = false
        guard let key else { items = .idle; return }
        items = .loading
        do {
            let list = try await catalog.compositions(scene: key)
            try Task.checkCancellation()
            guard scene?.key == key else { return }
            items = .loaded(list)
        } catch {
            guard !Task.isCancelled, scene?.key == key else { return }
            items = .failed
        }
    }

    func apply(_ selected: Composition) async -> CompositionDetail? {
        guard !isApplying else { return nil }
        isApplying = true
        applyFailed = false
        defer { isApplying = false }
        do {
            let result = try await catalog.detail(for: selected)
            try Task.checkCancellation()
            return result
        } catch {
            applyFailed = !Task.isCancelled
            return nil
        }
    }
}
