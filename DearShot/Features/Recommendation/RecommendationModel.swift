import Foundation
import Observation

@MainActor
@Observable
final class RecommendationModel {
    enum Phase: Hashable { case idle, stabilizing, waitingForSteadyFrame, analyzing, recommending, complete, unavailable, analysisFailed, connectionFailed }

    private let api: RecommendationAPI
    private let catalog: any CompositionCatalog
    private(set) var phase: Phase = .idle
    private(set) var progress = 0.0
    private(set) var hints: SceneHints?
    private(set) var matchedPlace: SceneHints.Place?
    private(set) var isLocalFallback = false
    private(set) var references: [RecommendationAPI.Reference] = []
    private(set) var selectedIndex = 0
    private(set) var switching = false
    private var feedbackByTemplate: [String: FeedbackState] = [:]
    private var feedbackTask: Task<Void, Never>?

    enum FeedbackState {
        case checking, unavailable, ready(String)
    }
    private var revision = 0

    init(api: RecommendationAPI, catalog: any CompositionCatalog) {
        self.api = api
        self.catalog = catalog
    }

    func reset() {
        revision += 1
        phase = .idle
        progress = 0
        references = []
        hints = nil
        matchedPlace = nil
        isLocalFallback = false
        selectedIndex = 0
        switching = false
        clearFeedback()
    }

    func clearFeedback() {
        feedbackTask?.cancel()
        feedbackTask = nil
        feedbackByTemplate = [:]
    }

    func feedback(for detail: CompositionDetail) -> FeedbackState? {
        feedbackByTemplate["\(detail.id):\(detail.version)"]
    }

    func requestFeedback(photo: CapturedPhoto, detail: CompositionDetail, account: AccountModel, locale: String) {
        guard !isLocalFallback, references.contains(where: { $0.id == detail.id && $0.version == detail.version }),
              feedbackTask == nil else { return }
        let key = "\(detail.id):\(detail.version)"
        guard feedbackByTemplate[key] == nil else { return }
        feedbackByTemplate[key] = .checking
        feedbackTask = Task {
            defer { if !Task.isCancelled { feedbackTask = nil } }
            do {
                let image = try await FeedbackImage.load(photo.url)
                try Task.checkCancellation()
                guard let token = try await account.authorizeAnalysis(true, locale: locale) else {
                    throw RecommendationAPI.Failure(status: nil)
                }
                try Task.checkCancellation()
                let code = try await api.feedback(image: image, template: detail, locale: locale, token: token)
                try Task.checkCancellation()
                feedbackByTemplate[key] = code.map(FeedbackState.ready) ?? .unavailable
            } catch {
                if !Task.isCancelled { feedbackByTemplate[key] = .unavailable }
            }
        }
    }

    func scan(
        camera: CameraService, previewAspectRatio: Double, account: AccountModel, locale: String
    ) async -> CompositionDetail? {
        let current = revision
        hints = nil
        matchedPlace = nil
        phase = .stabilizing
        progress = 0
        let clock = ContinuousClock()
        let startedAt = clock.now
        let showSteadyHintAt = startedAt + .seconds(7)
        do {
            var snapshot: CameraService.Snapshot?
            while snapshot == nil && current == revision {
                try Task.checkCancellation()
                snapshot = await camera.stableSnapshot(previewAspectRatio: previewAspectRatio)
                if snapshot == nil {
                    if clock.now >= showSteadyHintAt { phase = .waitingForSteadyFrame }
                    try await Task.sleep(for: .milliseconds(180))
                }
            }
            guard let snapshot, !Task.isCancelled, current == revision else {
                if current == revision, !Task.isCancelled { phase = .unavailable }
                return nil
            }
            #if DEBUG
            print("[DearShot AI] stable snapshot encoded after \(startedAt.duration(to: clock.now))")
            #endif
            phase = .analyzing
            progress = 0.5
            let classificationStartedAt = clock.now
            let hints = await SceneHints.analyze(jpeg: snapshot.jpeg)
            #if DEBUG
            let place = hints?.confidentlyMatchedPlace?.key ?? "unknown"
            print("[DearShot AI] Vision place=\(place) time=\(classificationStartedAt.duration(to: clock.now))")
            #endif
            try Task.checkCancellation()
            guard current == revision else { return nil }
            self.hints = hints
            let detectionsVisibleUntil = clock.now + .milliseconds(1050)
            guard current == revision,
                  let token = try await account.authorizeAnalysis(true, locale: locale) else { return nil }
            try Task.checkCancellation()
            guard current == revision else { return nil }
            #if DEBUG
            print("[DearShot AI] requesting recommendation")
            #endif
            phase = .recommending
            progress = 0.85
            let requestStartedAt = clock.now
            let outcome = try await api.recommend(snapshot: snapshot, hints: hints, revision: current,
                                                  locale: locale, token: token)
            try Task.checkCancellation()
            guard current == revision else { return nil }
            #if DEBUG
            print("[DearShot AI] server recommendation time=\(requestStartedAt.duration(to: clock.now))")
            #endif
            let detail: CompositionDetail
            switch outcome {
            case .recommendations(let matches, let place):
                guard let first = matches.first else { phase = .unavailable; return nil }
                #if DEBUG
                print("[DearShot AI] received \(matches.count) candidates")
                #endif
                detail = try await catalog.detail(id: first.id, version: first.version)
                try Task.checkCancellation()
                guard current == revision else { return nil }
                references = matches
                matchedPlace = place
            case .noMatch(let reason):
                #if DEBUG
                print("[DearShot AI] no match: \(reason ?? "unknown")")
                #endif
                guard let fallback = try await localFallback(hints, revision: current) else {
                    if current == revision { phase = .unavailable }
                    return nil
                }
                detail = fallback
            case .analysisFailed(let code):
                #if DEBUG
                print("[DearShot AI] analysis failed: \(code ?? "unknown")")
                #endif
                guard let fallback = try await localFallback(hints, revision: current) else {
                    if current == revision { phase = .analysisFailed }
                    return nil
                }
                detail = fallback
            }
            if clock.now < detectionsVisibleUntil {
                try await clock.sleep(until: detectionsVisibleUntil)
            }
            guard current == revision else { return nil }
            phase = .complete
            progress = 1
            try await Task.sleep(for: .milliseconds(780))
            guard current == revision, !Task.isCancelled else { return nil }
            phase = .idle
            return detail
        } catch {
            #if DEBUG
            if !Task.isCancelled {
                let status = (error as? RecommendationAPI.Failure)?.status ?? (error as? AccountAPI.Failure)?.status
                print("[DearShot AI] request ended without a result, status=\(status.map(String.init) ?? "none")")
            }
            #endif
            if current == revision { phase = Task.isCancelled ? .idle : .connectionFailed }
            return nil
        }
    }

    private func localFallback(_ hints: SceneHints?, revision current: Int) async throws -> CompositionDetail? {
        guard let place = hints?.confidentlyMatchedPlace else { return nil }
        let entries = try await catalog.compositions(scene: place.key)
        try Task.checkCancellation()
        guard current == revision, let first = entries.first else { return nil }
        let detail = try await catalog.detail(for: first)
        try Task.checkCancellation()
        guard current == revision else { return nil }
        isLocalFallback = true
        matchedPlace = place
        return detail
    }

    func select(_ index: Int) async -> CompositionDetail? {
        guard references.indices.contains(index), index != selectedIndex, !switching else { return nil }
        switching = true
        let current = revision
        defer { if current == revision { switching = false } }
        let reference = references[index]
        guard let detail = try? await catalog.detail(id: reference.id, version: reference.version),
              current == revision, !Task.isCancelled else { return nil }
        selectedIndex = index
        return detail
    }
}
