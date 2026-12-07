import SwiftUI

struct CatalogSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var model: CatalogModel
    @State private var reload = 0
    @State private var showsLocations = false
    let onApply: (CompositionDetail) -> Void

    init(catalog: any CompositionCatalog, onApply: @escaping (CompositionDetail) -> Void) {
        _model = State(initialValue: CatalogModel(catalog: catalog))
        self.onApply = onApply
    }

    var body: some View {
        VStack(spacing: 0) {
            CompositionSheetHeader(
                title: model.selection == nil ? "Choose a composition" : "Composition",
                onBack: model.selection == nil ? nil : { model.selection = nil },
                onClose: { dismiss() }
            )
            .disabled(model.isApplying)
            if let selected = model.selection {
                detail(selected)
            } else {
                browser
            }
        }
        .background(Brand.paper.ignoresSafeArea())
        .foregroundStyle(Brand.ink)
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(model.isApplying)
        .task {
            await model.loadScenes()
        }
        .task(id: model.scene.map { "\($0.key):\(reload)" }) {
            await model.loadItems(for: model.scene?.key)
        }
    }

    private var browser: some View {
        VStack(alignment: .leading, spacing: 16) {
            switch model.scenes {
            case .idle, .loading:
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed:
                retry { Task { await model.loadScenes() } }
            case let .loaded(scenes):
                if scenes.isEmpty {
                    ContentUnavailableView("No locations available", systemImage: "map")
                } else {
                    sceneMenu(scenes)
                    compositionGrid
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func sceneMenu(_ scenes: [SceneCategory]) -> some View {
        VStack(spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { showsLocations.toggle() }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "mappin")
                        .frame(width: 34, height: 34)
                        .background(Brand.accent.opacity(0.10), in: Circle())
                        .foregroundStyle(Brand.accent)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Location").font(.caption).foregroundStyle(.secondary)
                        Text(model.scene?.displayName ?? "").font(.subheadline.weight(.semibold))
                    }
                    Spacer()
                    Image(systemName: showsLocations ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Brand.accent)
                }
                .padding(12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("composition-locations")
            .accessibilityValue(showsLocations ? Text("Expanded") : Text("Collapsed"))

            if showsLocations {
                Divider().padding(.horizontal, 12)
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(scenes) { scene in
                            let selected = model.scene?.key == scene.key
                            Button {
                                model.scene = scene
                                withAnimation(.easeInOut(duration: 0.2)) { showsLocations = false }
                            } label: {
                                HStack {
                                    Text(scene.displayName)
                                    Spacer()
                                    if selected { Image(systemName: "checkmark").accessibilityHidden(true) }
                                }
                                .font(.subheadline.weight(selected ? .semibold : .regular))
                                .foregroundStyle(selected ? Brand.accent : Brand.ink)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 12)
                                .frame(minHeight: 44)
                                .background(selected ? Brand.accent.opacity(0.08) : .clear,
                                            in: RoundedRectangle(cornerRadius: 10))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(selected ? .isSelected : [])
                            .accessibilityIdentifier("composition-location-\(scene.key)")
                        }
                    }
                    .padding(6)
                }
                .frame(height: 220)
            }
        }
        .background(.white.opacity(0.52), in: RoundedRectangle(cornerRadius: 18))
        .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(Brand.accent.opacity(0.16)).allowsHitTesting(false) }
    }

    @ViewBuilder
    private var compositionGrid: some View {
        switch model.items {
        case .idle, .loading:
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed:
            retry { reload += 1 }
        case let .loaded(items):
            if items.isEmpty {
                ContentUnavailableView("No compositions available", systemImage: "photo")
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 20) {
                        ForEach(items, id: \.versionedID) { item in
                            Button {
                                model.selection = item
                            } label: {
                                VStack(alignment: .leading, spacing: 9) {
                                    RemotePhoto(url: item.thumbnailUrl, mode: .fill)
                                        .overlay(alignment: .bottomTrailing) {
                                            Image(systemName: "arrow.up.right")
                                                .font(.caption.weight(.semibold))
                                                .foregroundStyle(Brand.ink)
                                                .frame(width: 30, height: 30)
                                                .background(Brand.paper, in: Circle())
                                                .padding(8)
                                                .accessibilityHidden(true)
                                        }
                                        .clipShape(RoundedRectangle(cornerRadius: 15))
                                    Text(item.title)
                                        .font(.subheadline.weight(.semibold))
                                        .lineLimit(2, reservesSpace: true)
                                        .multilineTextAlignment(.leading)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.horizontal, 2)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("composition-card-\(item.versionedID)")
                        }
                    }
                    .padding(.bottom, 20)
                }
            }
        }
    }

    private func detail(_ item: Composition) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                RemotePhoto(url: item.previewUrl, mode: .fit)
                    .frame(maxWidth: 240)
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                    .frame(maxWidth: .infinity)
                Text(item.title).font(.title2.weight(.semibold))
                Text(item.summary).font(.body).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if model.applyFailed { Text("Could not apply this composition.").foregroundStyle(Brand.accent) }
                applyButton(for: item)
                    .padding(.top, 4)
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .padding(.bottom, 20)
        }
    }

    private func applyButton(for item: Composition) -> some View {
        Button {
            Task {
                if let detail = await model.apply(item) {
                    onApply(detail)
                    dismiss()
                }
            }
        } label: {
            Group {
                if model.isApplying { ProgressView().tint(.white) }
                else { Text("Apply composition").fontWeight(.semibold) }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .foregroundStyle(.white)
            .background(Brand.accent, in: RoundedRectangle(cornerRadius: 15))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("apply-composition")
        .disabled(model.isApplying)
    }

    private func retry(_ action: @escaping () -> Void) -> some View {
        ContentUnavailableView {
            Label("Could not load the catalog", systemImage: "wifi.exclamationmark")
        } actions: {
            Button("Try again", action: action).buttonStyle(.bordered)
        }
    }
}

struct CompositionSheetHeader: View {
    let title: LocalizedStringKey
    var onBack: (() -> Void)?
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            if let onBack {
                icon("chevron.left", label: "Back", action: onBack)
            }
            Text(title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Brand.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            icon("xmark", label: "Close", action: onClose)
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 8)
    }

    private func icon(_ symbol: String, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .frame(width: 44, height: 44)
                .background(Brand.accent.opacity(0.08), in: Circle())
                .foregroundStyle(Brand.ink)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

struct RemotePhoto: View {
    let url: URL
    let mode: ContentMode

    var body: some View {
        Color.secondary.opacity(0.12).overlay {
            AsyncImage(url: url) { phase in
                switch phase {
                case let .success(image):
                    image.resizable().aspectRatio(contentMode: mode)
                case .failure:
                    Image(systemName: "photo").foregroundStyle(.secondary)
                default:
                    ProgressView()
                }
            }
        }
        .aspectRatio(9.0 / 16, contentMode: .fit)
        .clipped()
    }
}
