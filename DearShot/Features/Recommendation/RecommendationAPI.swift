import Foundation

struct RecommendationAPI: Sendable {
    struct Reference: Decodable, Sendable {
        let id: String
        let version: Int
    }

    enum Outcome: Sendable {
        case recommendations([Reference], place: SceneHints.Place?)
        case noMatch(reason: String?)
        case analysisFailed(code: String?)
    }

    struct Failure: Error {
        let status: Int?
    }

    private struct Upload: Decodable { let uploadId: String }
    private struct Started: Decodable { let analysisId: String; let pollAfterMs: Int }
    private struct Status: Decodable {
        struct Result: Decodable {
            struct Item: Decodable { let template: Reference }
            struct Scene: Decodable {
                let sceneKey: String
                let confidence: Float

                var place: SceneHints.Place { .init(key: sceneKey, confidence: confidence) }
            }
            let scene: Scene?
            let recommendation: Item?
            let recommendations: [Item]?
            let reasonCode: String?
        }
        let status: String
        let pollAfterMs: Int?
        let result: Result?
        let failureCode: String?
    }

    private struct Request: Encodable {
        let uploadId: String
        let sceneRevision: Int
        let capturedAt: Date
        let locale: String
        let deviceAnalysis: SceneHints?
    }

    private struct FeedbackRequest: Encodable {
        struct Template: Encodable { let id: String; let version: Int }
        struct Capture: Encodable {
            let aspectRatio: String
            let orientation = "PORTRAIT"
            let guideEnabled = true
        }
        let uploadId: String
        let locale: String
        let template: Template
        let capture: Capture
    }

    private struct FeedbackStarted: Decodable { let feedbackId: String; let pollAfterMs: Int }
    private struct FeedbackStatus: Decodable {
        struct Result: Decodable {
            struct Primary: Decodable { let actionCode: String }
            let primary: Primary
        }
        let status: String
        let pollAfterMs: Int?
        let result: Result?
    }

    private let baseURL: URL

    init(baseURL: URL) { self.baseURL = baseURL }

    func recommend(
        snapshot: CameraService.Snapshot,
        hints: SceneHints?,
        revision: Int,
        locale: String,
        token: String
    ) async throws -> Outcome {
        let upload = try await uploadImage(snapshot.jpeg, purpose: "SCENE_ANALYSIS", token: token)
        var analysisID: String?
        do {
            try Task.checkCancellation()
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let request = Request(uploadId: upload.uploadId, sceneRevision: revision,
                                  capturedAt: snapshot.capturedAt, locale: locale, deviceAnalysis: hints)
            let started: Started = try await decode("scene-analyses", token: token, body: encoder.encode(request))
            analysisID = started.analysisId
            let path = "scene-analyses/\(started.analysisId)"
            let clock = ContinuousClock()
            let deadline = clock.now + .seconds(22)
            var delay = started.pollAfterMs

            while clock.now < deadline {
                try await Task.sleep(for: .milliseconds(min(max(delay, 250), 2_000)))
                let status: Status = try await decode(path, token: token)
                switch status.status {
                case "QUEUED", "PROCESSING":
                    delay = status.pollAfterMs ?? delay
                case "COMPLETED":
                    if let choices = status.result?.recommendations, !choices.isEmpty {
                        return .recommendations(Array(choices.prefix(3)).map(\.template), place: status.result?.scene?.place)
                    }
                    if let choice = status.result?.recommendation {
                        return .recommendations([choice.template], place: status.result?.scene?.place)
                    }
                    return .noMatch(reason: status.result?.reasonCode)
                case "NEEDS_USER_SELECTION":
                    return .noMatch(reason: status.result?.reasonCode)
                case "FAILED":
                    return .analysisFailed(code: status.failureCode)
                case "CANCELLED", "EXPIRED":
                    throw CancellationError()
                default:
                    throw Failure(status: nil)
                }
            }
            throw Failure(status: nil)
        } catch {
            let endpoint = analysisID.map { "scene-analyses/\($0)" } ?? "uploads/\(upload.uploadId)"
            let cleanup = Task.detached {
                _ = try? await send(endpoint, method: "DELETE", token: token)
            }
            await cleanup.value
            throw error
        }
    }

    func feedback(
        image: FeedbackImage, template: CompositionDetail, locale: String, token: String
    ) async throws -> String? {
        let upload = try await uploadImage(image.jpeg, purpose: "PHOTO_FEEDBACK", token: token)
        var feedbackID: String?
        do {
            try Task.checkCancellation()
            let input = FeedbackRequest(uploadId: upload.uploadId, locale: locale,
                                        template: .init(id: template.id, version: template.version),
                                        capture: .init(aspectRatio: image.aspectRatio))
            let started: FeedbackStarted = try await decode("photo-feedbacks", token: token, body: JSONEncoder().encode(input))
            feedbackID = started.feedbackId
            let clock = ContinuousClock()
            let deadline = clock.now + .seconds(30)
            var delay = started.pollAfterMs
            while clock.now < deadline {
                try await Task.sleep(for: .milliseconds(min(max(delay, 250), 2_000)))
                let result: FeedbackStatus = try await decode("photo-feedbacks/\(started.feedbackId)", token: token)
                switch result.status {
                case "QUEUED", "PROCESSING": delay = result.pollAfterMs ?? delay
                case "COMPLETED": return result.result?.primary.actionCode
                default: return nil
                }
            }
            throw Failure(status: nil)
        } catch {
            let endpoint = feedbackID.map { "photo-feedbacks/\($0)" } ?? "uploads/\(upload.uploadId)"
            let cleanup = Task.detached {
                _ = try? await send(endpoint, method: "DELETE", token: token)
            }
            await cleanup.value
            throw error
        }
    }

    private func uploadImage(_ jpeg: Data, purpose: String, token: String) async throws -> Upload {
        let boundary = UUID().uuidString
        var body = Data()
        body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"purpose\"\r\n\r\n\(purpose)\r\n".utf8))
        body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"image\"; filename=\"snapshot.jpg\"\r\nContent-Type: image/jpeg\r\n\r\n".utf8))
        body.append(jpeg)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))

        try Task.checkCancellation()
        return try await decode("uploads", token: token, body: body,
                                               contentType: "multipart/form-data; boundary=\(boundary)")
    }

    private func decode<Value: Decodable>(
        _ path: String, token: String, body: Data? = nil, contentType: String = "application/json"
    ) async throws -> Value {
        let data = try await send(path, method: body == nil ? "GET" : "POST",
                                  token: token, body: body, contentType: contentType)
        return try JSONDecoder().decode(Value.self, from: data)
    }

    private func send(
        _ path: String, method: String, token: String, body: Data? = nil, contentType: String = "application/json"
    ) async throws -> Data {
        let url = path.split(separator: "/").reduce(baseURL) { $0.appending(path: String($1)) }
        var request = URLRequest(url: url, timeoutInterval: 12)
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body {
            request.httpBody = body
            request.setValue(UUID().uuidString, forHTTPHeaderField: "Idempotency-Key")
            request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode
        guard let status, (200..<300).contains(status) else { throw Failure(status: status) }
        return data
    }
}
