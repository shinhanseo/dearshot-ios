import AmplitudeSwift
import Foundation

enum CameraAnalyticsEvent {
    case exampleOpened(templateID: String, manual: Bool)
    case pickerOpened(entryPoint: String)
    case recommendationChanged(templateID: String, fromIndex: Int, toIndex: Int)
    case templateApplied(templateID: String, version: Int)
    case guidedPhotoCaptured(templateID: String, version: Int)

    var payload: (name: String, properties: [String: Any]) {
        switch self {
        case let .exampleOpened(id, manual):
            ("template_example_opened", ["template_id": id, "guide_source": manual ? "manual" : "auto"])
        case let .pickerOpened(entryPoint):
            ("template_picker_opened", ["entry_point": entryPoint])
        case let .recommendationChanged(id, from, to):
            ("recommendation_changed", ["template_id": id, "from_rank": from + 1, "to_rank": to + 1])
        case let .templateApplied(id, version):
            ("template_applied", ["template_id": id, "template_version": version, "guide_source": "manual"])
        case let .guidedPhotoCaptured(id, version):
            ("guided_photo_captured", ["template_id": id, "template_version": version])
        }
    }
}

final class AnalyticsTracker {
    private let amplitude: Amplitude?

    init(bundle: Bundle = .main) {
        let key = (bundle.object(forInfoDictionaryKey: "DearShotAmplitudeAPIKey") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        amplitude = key.flatMap { key in
            guard !key.isEmpty else { return nil }
            return Amplitude(configuration: Configuration(
                apiKey: key,
                trackingOptions: TrackingOptions()
                    .disableTrackIDFV()
                    .disableTrackCity()
                    .disableTrackRegion()
                    .disableTrackDMA(),
                autocapture: [],
                enableAutoCaptureRemoteConfig: false
            ))
        }
    }

    func track(_ event: CameraAnalyticsEvent) {
        let payload = event.payload
        _ = amplitude?.track(eventType: payload.name, eventProperties: payload.properties)
    }
}
