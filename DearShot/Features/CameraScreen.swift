import SwiftUI

struct CameraScreen: View {
    private enum Sheet: String, Identifiable {
        case catalog, example, photos, settings, guideOptions, login
        var id: Self { self }
    }

    @Environment(\.scenePhase) private var scenePhase
    @State private var sheet: Sheet?
    @Environment(\.locale) private var locale
    @AppStorage("dearshot.camera-ai-v2") private var aiChoice = "undecided"
    @State private var showAiNotice = false
    @State private var scanRevision = 0
    @State private var previewAspectRatio = 0.0
    @State private var autoScanPaused = false
    @State private var intro: CompositionDetail?
    @State private var showThumbnail = true
    @State private var focusPoint: CGPoint?
    @State private var focusTask: Task<Void, Never>?
    @State private var pinchStart: Double?
    @State private var recommendation: RecommendationModel
    @State private var adjusting = false
    @State private var offset = CGSize.zero
    @State private var scale = 1.0
    @GestureState private var drag = CGSize.zero
    @GestureState private var pinch = 1.0

    @Bindable var model: CameraModel
    let catalog: any CompositionCatalog
    let account: AccountModel
    let analytics: AnalyticsTracker
    @State private var guideIsManual = false

    init(model: CameraModel, catalog: any CompositionCatalog, account: AccountModel, api: RecommendationAPI, analytics: AnalyticsTracker) {
        self.model = model
        self.catalog = catalog
        self.account = account
        self.analytics = analytics
        _recommendation = State(initialValue: RecommendationModel(api: api, catalog: catalog))
    }

    private struct ScanKey: Hashable {
        let active: Bool
        let revision: Int
        let member: Bool
    }

    private var scanKey: ScanKey {
        ScanKey(active: previewAspectRatio > 0 && !autoScanPaused && aiChoice == "enabled" && !showAiNotice && scenePhase == .active &&
                model.availability == .ready && model.activeGuide == nil &&
                !model.isCapturing && sheet == nil,
                revision: scanRevision, member: account.session != nil)
    }

    private var apiLocale: String { locale.language.languageCode?.identifier == "ko" ? "ko-KR" : "en-US" }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            GeometryReader { geometry in
                ZStack {
                    preview
                    if let detail = model.activeGuide, model.guideVisible {
                        guide(detail, availableSize: geometry.size)
                        if !adjusting, intro == nil,
                           let region = guideSubjectRegion(detail.guide, in: geometry.size) {
                            Button(action: beginGuideAdjustment) {
                                Color.clear
                                    .frame(width: region.width, height: region.height)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Adjust guide")
                            .accessibilityIdentifier("guide-subject")
                            .position(x: region.midX, y: region.midY)
                        }
                    }
                    if let focusPoint {
                        Image(systemName: "viewfinder")
                            .font(.system(size: 38, weight: .light))
                            .foregroundStyle(.yellow)
                            .position(focusPoint)
                            .allowsHitTesting(false)
                    }
                    if scanKey.active && recommendation.phase != .idle {
                        CameraScanOverlay(phase: recommendation.phase,
                                          progress: recommendation.progress,
                                          hints: recommendation.hints,
                                          matchedPlace: recommendation.matchedPlace,
                                          onManualSelection: { openCatalog(from: scanPickerEntryPoint) },
                                          onRetry: restartAnalysis)
                    } else {
                        VStack {
                            if model.activeGuide == nil && autoScanPaused && aiChoice == "enabled" {
                                Button("Analyze scene again", action: restartAnalysis)
                                    .font(.footnote.weight(.semibold))
                                    .padding(10)
                                    .foregroundStyle(.white)
                                    .background(.black.opacity(0.65), in: Capsule())
                            }
                            Spacer()
                            zoomControl
                        }
                        .padding(12)
                    }
                    if adjusting {
                        CameraGuideEditControls(onReset: resetGuide, onDone: { adjusting = false })
                            .padding(12)
                            .frame(maxHeight: .infinity, alignment: .top)
                    }
                    if let detail = model.activeGuide, !adjusting, intro == nil {
                        hint(for: detail)
                            .font(.footnote.weight(.semibold))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(.black.opacity(0.65), in: Capsule())
                            .foregroundStyle(.white)
                            .padding(12)
                            .frame(maxHeight: .infinity, alignment: .top)
                            .allowsHitTesting(false)
                    }
                }
                .clipped()
                .onAppear { updatePreviewAspect(geometry.size) }
                .onChange(of: geometry.size) { _, size in updatePreviewAspect(size) }
            }
            controls
        }
        .overlayPreferenceValue(ExampleThumbnailBounds.self) { anchor in
            GeometryReader { geometry in
                if let intro {
                    CameraExampleIntro(url: intro.previewUrl, destination: anchor.map { geometry[$0] }) {
                        showThumbnail = true
                    } onFinish: {
                        self.intro = nil
                    }
                    .id("\(intro.id):\(intro.version)")
                }
            }
            .allowsHitTesting(false)
        }
        .background(Brand.paper)
        .foregroundStyle(Brand.ink)
        .preferredColorScheme(.light)
        .sheet(item: $sheet, content: sheetContent)
        .task(id: scenePhase) {
            if scenePhase == .active { await model.start() }
            else { model.stop() }
        }
        .task(id: scanKey) {
            guard scanKey.active else { return }
            if let detail = await recommendation.scan(camera: model.camera, previewAspectRatio: previewAspectRatio, account: account, locale: apiLocale) {
                guard !Task.isCancelled, model.activeGuide == nil else { return }
                apply(detail)
            }
        }
        .onChange(of: sheet) { _, value in
            if value != nil { adjusting = false }
        }
        .onChange(of: model.guideVisible) { _, visible in
            if !visible { adjusting = false }
        }
        .onChange(of: model.availability) { _, available in
            if available == .ready && aiChoice == "undecided" { showAiNotice = true }
        }
        .dearShotDialog(
            isPresented: showAiNotice,
            icon: "sparkles",
            title: "Enable AI composition analysis?",
            message: "When the camera is steady, DearShot sends one frame and analysis results for composition suggestions. The frame and the first photo taken with the recommended guide may be sent to the server and its AI provider."
        ) {
            Button("Enable") {
                showAiNotice = false
                aiChoice = "enabled"
                restartAnalysis()
            }
            .buttonStyle(DecisionButtonStyle())
            Button("Skip", role: .cancel) {
                showAiNotice = false
                aiChoice = "disabled"
            }
            .buttonStyle(DecisionButtonStyle(secondary: true))
        }
        .dearShotDialog(
            isPresented: model.captureFailed && !showAiNotice,
            icon: "camera",
            title: "Could not save the photo"
        ) {
            Button("OK", action: model.clearCaptureError)
                .buttonStyle(DecisionButtonStyle())
        }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            icon(model.flashEnabled ? "bolt.fill" : "bolt.slash", label: "Flash") {
                model.flashEnabled.toggle()
            }
            .disabled(model.availability != .ready)
            Spacer(minLength: 0)
            if let detail = model.activeGuide {
                Group {
                    if intro == nil {
                        Button {
                            sheet = .example
                            analytics.track(.exampleOpened(templateID: detail.id, manual: guideIsManual))
                        } label: {
                            RemotePhoto(url: detail.thumbnailUrl, mode: .fill)
                                .frame(width: 32, height: 40)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("View example")
                        .accessibilityIdentifier("composition-example")
                    } else {
                        Color.clear
                            .frame(width: 32, height: 40)
                            .accessibilityHidden(true)
                    }
                }
                .anchorPreference(key: ExampleThumbnailBounds.self, value: .bounds) { $0 }
                .frame(width: showThumbnail ? 32 : 0)
            }
            Button {
                if model.activeGuide == nil { openCatalog(from: "camera_top_bar") }
                else { sheet = .guideOptions }
            } label: {
                HStack(spacing: 6) {
                    if let detail = model.activeGuide { Text(detail.title).lineLimit(1) }
                    else { Text("Choose a composition").lineLimit(1) }
                    Image(systemName: "chevron.down").font(.caption2.bold())
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Brand.ink)
            }
            .accessibilityIdentifier("composition-picker")
            if recommendation.references.count > 1 {
                HStack(spacing: 2) {
                    recommendationArrow(-1, symbol: "chevron.left")
                    Text("\(recommendation.selectedIndex + 1)/\(recommendation.references.count)")
                        .font(.caption2.monospacedDigit())
                    recommendationArrow(1, symbol: "chevron.right")
                }
            }
            Spacer(minLength: 0)
            icon("person.crop.circle", label: "My page") { sheet = .settings }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    private var preview: some View {
        ZStack {
            Color(red: 0.19, green: 0.22, blue: 0.21)
            CameraPreview(session: model.camera.session) { point, devicePoint in
                guard model.availability == .ready, !adjusting else { return }
                model.focus(at: devicePoint)
                focusTask?.cancel()
                focusPoint = point
                focusTask = Task {
                    try? await Task.sleep(for: .milliseconds(850))
                    if !Task.isCancelled { focusPoint = nil }
                }
            }
            .simultaneousGesture(MagnifyGesture()
                .onChanged { value in
                    guard !adjusting, let zoom = model.zoom else { return }
                    let base = pinchStart ?? zoom.ratio
                    pinchStart = base
                    Task { await model.setZoom(base * value.magnification) }
                }
                .onEnded { _ in
                    pinchStart = nil
                    if model.activeGuide == nil { restartAnalysis() }
                }
            )
            switch model.availability {
            case .starting:
                ProgressView().tint(.white)
            case .unavailable:
                ContentUnavailableView("Camera unavailable", systemImage: "camera",
                                       description: Text("You can still browse compositions."))
                    .foregroundStyle(.white)
            case .denied:
                ContentUnavailableView {
                    Label("Camera access is off", systemImage: "camera")
                } actions: {
                    Link("Open Settings", destination: URL(string: UIApplication.openSettingsURLString)!)
                }
                .foregroundStyle(.white)
            case .ready:
                EmptyView()
            }
        }
    }

    private func guide(_ detail: CompositionDetail, availableSize: CGSize) -> some View {
        ZStack {
            GuideOverlay(guide: detail.guide)
                .id("\(detail.id):\(detail.version)")
                .frame(width: availableSize.width, height: availableSize.height)
                .scaleEffect(clamped(scale * pinch))
                .offset(x: offset.width + drag.width, y: offset.height + drag.height)
            Color.clear
        }
            .contentShape(Rectangle())
            .gesture(DragGesture().updating($drag) { value, state, _ in
                state = value.translation
            }.onEnded { value in
                offset.width = min(max(offset.width + value.translation.width, -availableSize.width), availableSize.width)
                offset.height = min(max(offset.height + value.translation.height, -availableSize.height), availableSize.height)
            })
            .simultaneousGesture(MagnifyGesture().updating($pinch) { value, state, _ in
                state = value.magnification
            }.onEnded { value in
                scale = clamped(scale * value.magnification)
            })
            .allowsHitTesting(adjusting)
    }

    private func beginGuideAdjustment() {
        focusTask?.cancel()
        focusPoint = nil
        adjusting = true
    }

    private func guideSubjectRegion(_ guide: CompositionDetail.Guide, in size: CGSize) -> CGRect? {
        guard ["SVG_OVERLAY", "RASTER_OVERLAY"].contains(guide.type),
              let box = guide.targetSubjectBox,
              (0...1).contains(box.left), (0...1).contains(box.top),
              (0...1).contains(box.right), (0...1).contains(box.bottom),
              box.right > box.left, box.bottom > box.top else { return nil }
        let width = min(size.width, size.height * guide.aspectRatio) * scale
        let height = width / guide.aspectRatio
        let originX = (size.width - width) / 2 + offset.width
        let originY = (size.height - height) / 2 + offset.height
        let region = CGRect(x: originX + width * box.left, y: originY + height * box.top,
                            width: width * (box.right - box.left), height: height * (box.bottom - box.top))
            .intersection(CGRect(origin: .zero, size: size))
        return region.isEmpty ? nil : region
    }

    private var controls: some View {
        HStack {
            icon("photo.on.rectangle", label: "Photos") { sheet = .photos }
                .overlay(alignment: .topTrailing) {
                    if !model.photos.isEmpty {
                        Text(model.photos.count, format: .number)
                            .font(.caption2.bold())
                            .padding(4)
                            .background(Brand.accent, in: Circle())
                            .foregroundStyle(.white)
                            .allowsHitTesting(false)
                    }
                }
            Spacer()
            Button {
                Task { await capture() }
            } label: {
                ZStack {
                    Circle().strokeBorder(Brand.accent, lineWidth: 2).frame(width: 66, height: 66)
                    Circle().fill(Brand.accent).frame(width: 55, height: 55)
                    if model.isCapturing { ProgressView().tint(.white) }
                }
                .opacity(model.availability == .ready ? 1 : 0.45)
            }
            .buttonStyle(.plain)
            .disabled(model.availability != .ready || model.isCapturing || adjusting)
            .accessibilityLabel("Take photo")
            Spacer()
            icon("arrow.triangle.2.circlepath.camera", label: "Switch camera") {
                Task { await model.start(position: model.position == .back ? .front : .back) }
            }
            .disabled(model.availability != .ready || model.isCapturing || adjusting)
        }
        .font(.footnote)
        .padding(.horizontal, 26)
        .padding(.vertical, 10)
    }

    @ViewBuilder
    private func sheetContent(_ item: Sheet) -> some View {
        switch item {
        case .catalog:
            CatalogSheet(catalog: catalog) { detail in
                recommendation.reset()
                apply(detail, manual: true)
                analytics.track(.templateApplied(templateID: detail.id, version: detail.version))
            }
        case .guideOptions:
            if let detail = model.activeGuide {
                CurrentCompositionSheet(
                    detail: detail,
                    isGuideVisible: $model.guideVisible,
                    onSelectAnother: { openCatalog(from: "guide_settings") },
                    onAnalyze: aiChoice == "enabled" ? {
                        model.clearGuide()
                        intro = nil
                        restartAnalysis()
                        sheet = nil
                    } : nil,
                    onClear: clearGuide,
                    onClose: { sheet = nil }
                )
            }
        case .example:
            if let detail = model.activeGuide {
                NavigationStack {
                    RemotePhoto(url: detail.previewUrl, mode: .fit)
                        .padding()
                        .navigationTitle(detail.title)
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar { Button("Close") { sheet = nil } }
                }
            }
        case .photos:
            PhotoGallery(photos: model.photos, store: model.photoStore)
        case .login:
            WelcomeScreen(account: account, onClose: { sheet = nil })
                .onChange(of: account.session != nil) { _, signedIn in
                    if signedIn { sheet = .settings }
                }
        case .settings:
            MyPageScreen(
                account: account,
                aiEnabled: Binding(
                        get: { aiChoice == "enabled" },
                        set: { enabled in
                            if enabled {
                                sheet = nil
                                Task {
                                    try? await Task.sleep(for: .milliseconds(350))
                                    showAiNotice = true
                                }
                            } else {
                                aiChoice = "disabled"
                                recommendation.reset()
                                Task { _ = try? await account.authorizeAnalysis(false, locale: apiLocale) }
                            }
                        }
                    ),
                privacyURL: privacyURL,
                guideURL: URL(string: "https://shinhanseo.github.io/dearshot/?lang=\(apiLocale == "ko-KR" ? "ko" : "en")")!,
                onClose: { sheet = nil },
                onLogin: { sheet = .login },
                onPhotos: { sheet = .photos }
            )
        }
    }

    private func capture() async {
        let guide = model.activeGuide
        let guideWasVisible = model.guideVisible && ["SVG_OVERLAY", "RASTER_OVERLAY"].contains(guide?.guide.type ?? "")
        let feedbackWasEnabled = aiChoice == "enabled"
        guard let photo = await model.capture(), let guide, guideWasVisible else { return }
        analytics.track(.guidedPhotoCaptured(templateID: guide.id, version: guide.version))
        guard feedbackWasEnabled, aiChoice == "enabled",
              model.activeGuide?.id == guide.id, model.activeGuide?.version == guide.version else { return }
        recommendation.requestFeedback(photo: photo, detail: guide, account: account, locale: apiLocale)
    }

    private func hint(for detail: CompositionDetail) -> Text {
        guard aiChoice == "enabled", model.guideVisible else { return Text(detail.summary) }
        if recommendation.isLocalFallback { return Text("Suggested from the detected location") }
        switch recommendation.feedback(for: detail) {
        case .checking: return Text("Checking the photo you just took…")
        case .unavailable: return Text("Couldn’t get a tip for this photo.")
        case let .ready(code): return Text(FeedbackImage.message(for: code))
        case nil: return Text(detail.summary)
        }
    }

    private var scanPickerEntryPoint: String {
        switch recommendation.phase {
        case .unavailable, .analysisFailed, .connectionFailed: "recommendation_banner"
        default: "scan_overlay"
        }
    }

    private func openCatalog(from entryPoint: String) {
        guard sheet != .catalog else { return }
        sheet = .catalog
        analytics.track(.pickerOpened(entryPoint: entryPoint))
    }

    private func apply(_ detail: CompositionDetail, animate: Bool = true, manual: Bool = false) {
        guideIsManual = manual
        model.apply(detail)
        resetGuide()
        adjusting = false
        showThumbnail = !animate
        intro = animate ? detail : nil
    }

    private func restartAnalysis() {
        autoScanPaused = false
        scanRevision += 1
        recommendation.reset()
        resetGuide()
        adjusting = false
        model.camera.resetStability()
    }

    private func clearGuide() {
        model.clearGuide()
        intro = nil
        restartAnalysis()
        autoScanPaused = true
        sheet = nil
    }

    private func recommendationArrow(_ direction: Int, symbol: String) -> some View {
        let original = recommendation.selectedIndex
        let destination = original + direction
        return Button {
            Task {
                if let detail = await recommendation.select(destination) {
                    apply(detail, animate: false)
                    analytics.track(.recommendationChanged(templateID: detail.id, fromIndex: original, toIndex: destination))
                }
            }
        } label: {
            Image(systemName: symbol).font(.caption.bold()).frame(width: 30, height: 44)
        }
        .disabled(!recommendation.references.indices.contains(destination) || recommendation.switching)
        .accessibilityLabel(direction < 0 ? "Previous composition" : "Next composition")
    }

    @ViewBuilder
    private var zoomControl: some View {
        if model.availability == .ready, let zoom = model.zoom, !adjusting {
            HStack(spacing: 3) {
                ForEach(zoom.presets, id: \.self) { preset in
                    let selected = abs(zoom.ratio - preset) < 0.025
                    Button {
                        Task {
                            await model.setZoom(preset)
                            if model.activeGuide == nil { restartAnalysis() }
                        }
                    } label: {
                        Text(zoomLabel(preset)).font(.subheadline.monospacedDigit().weight(.semibold))
                            .frame(minWidth: 42, minHeight: 34)
                            .background(selected ? Brand.paper : .clear, in: Capsule())
                            .foregroundStyle(selected ? Brand.ink : .white)
                    }
                    .buttonStyle(.plain)
                }
                if !zoom.presets.contains(where: { abs($0 - zoom.ratio) < 0.025 }) {
                    Text(zoomLabel(zoom.ratio))
                        .font(.subheadline.monospacedDigit().weight(.semibold))
                        .padding(.horizontal, 8)
                        .foregroundStyle(.white)
                }
            }
            .padding(4)
            .background(.black.opacity(0.68), in: Capsule())
        }
    }

    private func zoomLabel(_ ratio: Double) -> String {
        ratio.formatted(.number.precision(.fractionLength(0...1))) + "×"
    }

    private func updatePreviewAspect(_ size: CGSize) {
        if size.height > 0 { previewAspectRatio = size.width / size.height }
    }

    private var privacyURL: URL {
        let korean = Locale.preferredLanguages.first?.hasPrefix("ko") == true
        let id = korean ? "Dearshot-42912450961b8080b60ae38e8a2c82a8" : "42912450961b80f1be02d8796fa47a74"
        return URL(string: "https://quiet-lifter-473.notion.site/\(id)")!
    }

    private func icon(_ systemName: String, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.title3)
                .frame(width: 44, height: 44)
                .foregroundStyle(Brand.ink)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func clamped(_ value: Double) -> Double { min(max(value, 0.5), 2.5) }

    private func resetGuide() {
        offset = .zero
        scale = 1
    }
}
