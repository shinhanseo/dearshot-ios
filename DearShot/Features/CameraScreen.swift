import SwiftUI

struct CameraScreen: View {
    private enum Sheet: String, Identifiable {
        case catalog, example, photos, settings
        var id: Self { self }
    }

    @Environment(\.scenePhase) private var scenePhase
    @State private var sheet: Sheet?
    @State private var adjusting = false
    @State private var offset = CGSize.zero
    @State private var scale = 1.0
    @GestureState private var drag = CGSize.zero
    @GestureState private var pinch = 1.0

    @Bindable var model: CameraModel
    let catalog: any CompositionCatalog
    let account: AccountModel

    var body: some View {
        VStack(spacing: 0) {
            topBar
            GeometryReader { geometry in
                ZStack {
                    preview
                    if let detail = model.activeGuide, model.guideVisible {
                        guide(detail, availableSize: geometry.size)
                    }
                    if let detail = model.activeGuide, !adjusting {
                        Text(detail.summary)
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
            }
            controls
        }
        .background(Brand.paper)
        .foregroundStyle(Brand.ink)
        .preferredColorScheme(.light)
        .sheet(item: $sheet, content: sheetContent)
        .task(id: scenePhase) {
            if scenePhase == .active { await model.start() }
            else { model.stop() }
        }
        .alert("Could not save the photo", isPresented: Binding(
            get: { model.captureFailed },
            set: { if !$0 { model.clearCaptureError() } }
        )) {
            Button("OK", role: .cancel) {}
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
                Button {
                    sheet = .example
                } label: {
                    RemotePhoto(url: detail.thumbnailUrl, mode: .fill)
                        .frame(width: 32, height: 40)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                }
                .accessibilityLabel("View example")
                .accessibilityIdentifier("composition-example")
            }
            Button {
                sheet = .catalog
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
            Spacer(minLength: 0)
            icon("person.crop.circle", label: "My page") { sheet = .settings }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    private var preview: some View {
        ZStack {
            Color(red: 0.19, green: 0.22, blue: 0.21)
            CameraPreview(session: model.camera.session)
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

    private var controls: some View {
        VStack(spacing: 8) {
            if adjusting {
                HStack {
                    Button("Reset", action: resetGuide)
                    Spacer()
                    Button("Done") { adjusting = false }.fontWeight(.semibold)
                }
            } else if model.activeGuide != nil {
                HStack {
                    Button(model.guideVisible ? "Hide guide" : "Show guide") { model.guideVisible.toggle() }
                    Spacer()
                    Button("Adjust guide") { adjusting = true }.disabled(!model.guideVisible)
                }
            }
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
                    Task { await model.capture() }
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
                .disabled(model.availability != .ready || model.isCapturing)
            }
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
                model.apply(detail)
                resetGuide()
                adjusting = false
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
        case .settings:
            NavigationStack {
                List {
                    AccountSection(model: account)
                    Button("Photos from this session") { sheet = .photos }
                    if model.activeGuide != nil {
                        Button("Clear guide") {
                            model.clearGuide()
                            adjusting = false
                            resetGuide()
                            sheet = nil
                        }
                    }
                    Link("Privacy policy", destination: privacyURL)
                }
                .navigationTitle("My page")
                .toolbar { Button("Close") { sheet = nil } }
            }
        }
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
