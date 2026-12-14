import SwiftUI

struct CameraScanOverlay: View {
    let phase: RecommendationModel.Phase
    let progress: Double
    let hints: SceneHints?
    let matchedPlace: SceneHints.Place?
    let onManualSelection: () -> Void
    let onRetry: () -> Void

    private var isScanning: Bool {
        phase == .analyzing || phase == .recommending
    }

    private var needsAction: Bool {
        phase == .unavailable || phase == .analysisFailed || phase == .connectionFailed
    }

    var body: some View {
        ZStack {
            if isScanning {
                CameraScanSweep()
                    .transition(.opacity)
            }
            if let hints, isScanning {
                ScanDetections(hints: hints)
                    .transition(.opacity)
            }
            if let matchedPlace, phase == .complete {
                PlaceChips(places: [matchedPlace])
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .transition(.opacity)
                    .allowsHitTesting(false)
            }
            VStack(spacing: 0) {
                if !needsAction && phase != .complete {
                    Text(message)
                        .font(.footnote.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 9)
                        .background(Color(red: 0.09, green: 0.14, blue: 0.18).opacity(0.87), in: Capsule())
                        .accessibilityAddTraits(.updatesFrequently)
                        .allowsHitTesting(false)
                }
                Spacer()
                statusCard
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 12)
        }
        .animation(.easeInOut(duration: 0.24), value: phase)
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .center, spacing: 10) {
                Text(message)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Brand.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if phase != .complete {
                    Button("Direct selection", action: onManualSelection)
                        .font(.caption.weight(.semibold))
                        .frame(minHeight: 38)
                }
            }
            if needsAction {
                Button("Try again", action: onRetry)
                    .font(.caption.weight(.semibold))
            } else {
                ScanSteps(phase: phase, progress: progress)
            }
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 12)
        .background(Brand.paper, in: RoundedRectangle(cornerRadius: 22))
    }

    private var message: LocalizedStringKey {
        switch phase {
        case .idle, .stabilizing: "Hold the camera steady"
        case .waitingForSteadyFrame: "Still waiting for a steady frame"
        case .analyzing: "Analyzing the scene"
        case .recommending: "Finding a composition"
        case .complete: "Composition ready"
        case .unavailable: "No automatic composition this time"
        case .analysisFailed: "Scene analysis did not finish"
        case .connectionFailed: "Could not complete the recommendation request"
        }
    }
}

private struct ScanSteps: View {
    let phase: RecommendationModel.Phase
    let progress: Double
    private let labels: [LocalizedStringKey] = ["Stability", "Recognition", "Composition recommendation"]
    private let track = Color(red: 0.79, green: 0.75, blue: 0.70)

    var body: some View {
        ZStack(alignment: .top) {
            GeometryReader { geometry in
                let width = geometry.size.width * 2 / 3
                ZStack(alignment: .leading) {
                    Capsule().fill(track)
                    Capsule().fill(Brand.accent).frame(width: width * progress)
                }
                .frame(width: width, height: 2)
                .position(x: geometry.size.width / 2, y: 7)
                .animation(.linear(duration: phase == .recommending ? 1.4 : 0.42), value: progress)
            }
            .accessibilityHidden(true)
            HStack(spacing: 0) {
                ForEach(labels.indices, id: \.self) { index in
                    let position = Double(index) / 2
                    let reached = progress + 0.002 >= position
                    let complete = progress > min(1, position + 0.01) || phase == .complete
                    VStack(spacing: 5) {
                        ZStack {
                            Circle().fill(complete ? Brand.accent : Brand.paper)
                            Circle().strokeBorder(reached ? Brand.accent : track, lineWidth: 1.5)
                            if reached && !complete {
                                Circle().fill(Brand.accent).frame(width: 5, height: 5)
                            }
                        }
                        .frame(width: 14, height: 14)
                        Text(labels[index])
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(reached ? Brand.accent : Brand.ink.opacity(0.65))
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .frame(height: 34)
    }
}

private struct ScanDetections: View {
    let hints: SceneHints
    @State private var showPlaces = false
    @State private var showObjects = false

    var body: some View {
        GeometryReader { geometry in
            if showObjects {
                let objects = (hints.objectDetector?.objects ?? []).prefix(6)
                ForEach(Array(objects.enumerated()), id: \.offset) { _, object in
                    let box = object.box
                    let x = box.left * geometry.size.width
                    let y = box.top * geometry.size.height
                    let width = (box.right - box.left) * geometry.size.width
                    let height = (box.bottom - box.top) * geometry.size.height
                    RoundedRectangle(cornerRadius: 7)
                        .strokeBorder(Color(red: 1, green: 0.75, blue: 0.57), lineWidth: 1.25)
                        .frame(width: width, height: height)
                        .overlay(alignment: .topLeading) {
                            objectText(object.label)
                                .font(.caption2.weight(.semibold))
                                .fixedSize()
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(.black.opacity(0.77), in: Capsule())
                                .foregroundStyle(.white)
                                .padding(3)
                        }
                        .position(x: x + width / 2, y: y + height / 2)
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                if showPlaces && !hints.places.isEmpty {
                    PlaceChips(places: Array(hints.places.prefix(2)))
                }
                Spacer()
                if showObjects && !hints.objectLabels.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(hints.objectLabels, id: \.self) { term in
                            objectText(term)
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(.black.opacity(0.72), in: Capsule())
                                .foregroundStyle(.white)
                        }
                    }
                    .padding(.leading, 16)
                    .padding(.bottom, 112)
                }
            }
        }
        .allowsHitTesting(false)
        .task {
            try? await Task.sleep(for: .milliseconds(150))
            if !Task.isCancelled { withAnimation(.easeIn(duration: 0.23)) { showPlaces = true } }
            try? await Task.sleep(for: .milliseconds(300))
            if !Task.isCancelled { withAnimation(.easeIn(duration: 0.23)) { showObjects = true } }
            try? await Task.sleep(for: .milliseconds(1_250))
            if !Task.isCancelled { withAnimation(.easeOut(duration: 0.25)) { showObjects = false } }
        }
    }

    private func objectText(_ label: String) -> Text {
        let normalized = label.lowercased().replacingOccurrences(of: " ", with: "_")
        switch normalized {
        case "person", "dog", "cat", "table", "chair", "bench", "car", "bicycle",
             "boat", "cup", "book", "umbrella", "drinking_glass", "surfboard":
            return Text(LocalizedStringKey("scan.object.\(normalized)"))
        default:
            return Text(verbatim: label.replacingOccurrences(of: "_", with: " ").capitalized)
        }
    }
}


private struct PlaceChips: View {
    let places: [SceneHints.Place]

    var body: some View {
        HStack(spacing: 7) {
            ForEach(places) { place in
                HStack(spacing: 5) {
                    Circle().fill(Color(red: 0.46, green: 0.74, blue: 0.86))
                        .frame(width: 5, height: 5)
                    Text(String(localized: place.displayName))
                    Text(place.confidence, format: .percent.precision(.fractionLength(0)))
                        .monospacedDigit()
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(.black.opacity(0.72), in: Capsule())
            }
        }
        .padding(.top, 62)
        .padding(.leading, 16)
    }
}
