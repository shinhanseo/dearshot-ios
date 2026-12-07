import Foundation
import Vision

struct SceneHints: Encodable, Sendable {
    struct Classifier: Encodable, Sendable {
        struct Candidate: Encodable, Sendable {
            let label: String
            let confidence: Float
        }
        let model = "vision-image-classification"
        let modelVersion = "1"
        let runtime = "apple-vision"
        let candidates: [Candidate]
    }

    struct Detector: Encodable, Sendable {
        struct Box: Encodable, Sendable {
            let left: Double
            let top: Double
            let right: Double
            let bottom: Double

            init(_ rect: CGRect) {
                left = rect.minX
                top = 1 - rect.maxY
                right = rect.maxX
                bottom = 1 - rect.minY
            }
        }

        struct Object: Encodable, Sendable {
            let label: String
            let confidence: Float
            let box: Box
        }

        let model = "vision-human-and-animal-rectangles"
        let modelVersion = "1"
        let runtime = "apple-vision"
        let objects: [Object]
    }

    struct Place: Sendable, Identifiable {
        let key: String
        let confidence: Float
        var id: String { key }

        var displayName: String.LocalizationValue {
            switch key {
            case "waterfront": "scene.waterfront"
            case "cafe": "scene.cafe"
            case "green-space": "scene.green-space"
            case "urban-street": "scene.urban-street"
            case "library": "scene.library"
            case "museum": "scene.museum"
            case "greenhouse": "scene.greenhouse"
            case "flower-greenhouse": "scene.flower-greenhouse"
            case "hanok-alley": "scene.hanok-alley"
            case "stairs-architecture": "scene.stairs-architecture"
            default: "scene.unknown"
            }
        }
    }

    let sceneClassifier: Classifier?
    let objectDetector: Detector?
    var objectLabels: [String] = []

    private enum CodingKeys: String, CodingKey {
        case sceneClassifier, objectDetector
    }

    var places: [Place] {
        var matches: [String: Float] = [:]
        for candidate in sceneClassifier?.candidates ?? [] {
            guard let key = Self.placeKeys[candidate.label] else { continue }
            matches[key] = max(matches[key] ?? 0, candidate.confidence)
        }
        return matches.map { Place(key: $0.key, confidence: $0.value) }
            .sorted { $0.confidence == $1.confidence ? $0.key < $1.key : $0.confidence > $1.confidence }
    }

    var confidentlyMatchedPlace: Place? {
        guard let first = places.first, first.confidence >= 0.42,
              first.confidence - (places.dropFirst().first?.confidence ?? 0) >= 0.15 else { return nil }
        return first
    }

    private static let aliases: [String: String] = [
        "seashore": "coast", "seacoast": "coast", "coastline": "coast", "shore": "coast",
        "sea": "ocean", "oceanfront": "ocean", "ocean_wave": "wave",
        "harbour": "harbor", "café": "coffee_shop", "cafe": "coffee_shop",
        "coffeehouse": "coffee_shop", "road": "street", "sidewalk": "street", "pedestrian_crossing": "crosswalk",
        "forest": "forest_path", "garden": "formal_garden", "grass": "lawn",
        "library": "library_indoor", "museum": "museum_indoor", "greenhouse": "greenhouse_indoor",
    ]

    private static let placeKeys: [String: String] = [
        "beach": "waterfront", "coast": "waterfront", "ocean": "waterfront",
        "wave": "waterfront", "pier": "waterfront", "harbor": "waterfront",
        "river": "waterfront", "lake_natural": "waterfront",
        "coffee_shop": "cafe", "restaurant": "cafe", "restaurant_patio": "cafe",
        "street": "urban-street", "crosswalk": "urban-street", "alley": "urban-street",
        "downtown": "urban-street", "plaza": "urban-street",
        "park": "green-space", "forest_path": "green-space", "formal_garden": "green-space",
        "botanical_garden": "green-space", "lawn": "green-space",
        "bookstore": "library", "library_indoor": "library", "museum_indoor": "museum",
        "art_gallery": "museum", "greenhouse_indoor": "greenhouse",
    ]

    static func analyze(jpeg: Data) async -> Self? {
        await Task.detached(priority: .userInitiated) {
            let handler = VNImageRequestHandler(data: jpeg)
            let classify = VNClassifyImageRequest()
            classify.revision = VNClassifyImageRequestRevision1
            let people = VNDetectHumanRectanglesRequest()
            people.upperBodyOnly = false
            let animals = VNRecognizeAnimalsRequest()
            // A detector failure must not discard an otherwise usable place result.
            let classified = (try? handler.perform([classify])) != nil
            let detectedPeople = (try? handler.perform([people])) != nil
            let detectedAnimals = (try? handler.perform([animals])) != nil

            let observations = Array((classify.results ?? []).prefix(25))
            var measured: [Classifier.Candidate] = []
            var seen = Set<String>()
            var objectLabels: [String] = []
            let objectHints: Set<String> = [
                "table", "chair", "bench", "car", "bicycle", "boat", "cup",
                "book", "umbrella", "drinking_glass", "surfboard",
            ]
            for observation in observations {
                let labels = observation.identifier.lowercased().split(separator: ",").map {
                    $0.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: " ", with: "_")
                }.map { aliases[$0] ?? $0 }.filter {
                    $0.range(of: "^[a-z0-9][a-z0-9_/-]{0,63}$", options: .regularExpression) != nil
                }
                if let label = labels.first(where: { placeKeys[$0] != nil }) ?? labels.first,
                   seen.insert(label).inserted {
                    measured.append(.init(label: label, confidence: observation.confidence))
                }
                if observation.confidence >= 0.45, objectLabels.count < 3,
                   let label = labels.first(where: { objectHints.contains($0) }),
                   !objectLabels.contains(label) {
                    objectLabels.append(label)
                }
            }
            // Vision can rank parent labels like "outdoor" and "sky" ahead
            // of "beach". Keep recognized place labels in the server shortlist.
            let usefulPlaces = measured.filter { placeKeys[$0.label] != nil && $0.confidence >= 0.18 }
            let otherLabels = measured.filter { placeKeys[$0.label] == nil || $0.confidence < 0.18 }
            let candidates = Array((usefulPlaces + otherLabels).prefix(5))

            let frame = CGRect(x: 0, y: 0, width: 1, height: 1)
            let humans = (people.results ?? []).compactMap { result -> Detector.Object? in
                let box = result.boundingBox.intersection(frame)
                guard !box.isEmpty, result.confidence >= 0.3 else { return nil }
                return .init(label: "person", confidence: result.confidence, box: .init(box))
            }
            let pets = (animals.results ?? []).compactMap { result -> Detector.Object? in
                let box = result.boundingBox.intersection(frame)
                guard !box.isEmpty, let label = result.labels.first, label.confidence >= 0.35,
                      ["dog", "cat"].contains(label.identifier.lowercased()) else { return nil }
                return .init(label: label.identifier.lowercased(), confidence: label.confidence, box: .init(box))
            }
            guard classified || detectedPeople || detectedAnimals else { return nil }
            let objects = (humans + pets).sorted { $0.confidence > $1.confidence }
            return Self(
                sceneClassifier: classified ? .init(candidates: candidates) : nil,
                objectDetector: detectedPeople || detectedAnimals ? .init(objects: Array(objects.prefix(20))) : nil,
                objectLabels: objectLabels
            )
        }.value
    }
}
