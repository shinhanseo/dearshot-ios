import SwiftUI

struct CatalogSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var model: CatalogModel
    @State private var reload = 0
    let onApply: (CompositionDetail) -> Void

    init(catalog: any CompositionCatalog, onApply: @escaping (CompositionDetail) -> Void) {
        _model = State(initialValue: CatalogModel(catalog: catalog))
        self.onApply = onApply
    }

    var body: some View {
        NavigationStack {
            Group {
                if let selected = model.selection {
                    detail(selected)
                } else {
                    browser
                }
            }
            .background(Brand.paper)
            .navigationTitle(model.selection == nil ? "Choose a composition" : "Composition")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if model.selection != nil {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Back") { model.selection = nil }
                            .disabled(model.isApplying)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly)
                        .disabled(model.isApplying)
                }
            }
        }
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
        Menu {
            ForEach(scenes) { scene in
                Button {
                    model.scene = scene
                } label: {
                    if model.scene?.key == scene.key {
                        Label(scene.displayName, systemImage: "checkmark")
                    } else {
                        Text(scene.displayName)
                    }
                }
            }
        } label: {
            HStack {
                Image(systemName: "location")
                Text(model.scene?.displayName ?? "")
                Spacer()
                Image(systemName: "chevron.down")
            }
            .font(.subheadline.weight(.semibold))
            .padding(14)
            .background(Brand.accent.opacity(0.09), in: RoundedRectangle(cornerRadius: 16))
        }
        .accessibilityLabel("Location")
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
                                VStack(alignment: .leading, spacing: 7) {
                                    RemotePhoto(url: item.thumbnailUrl, mode: .fill)
                                        .frame(height: 210)
                                        .clipShape(RoundedRectangle(cornerRadius: 14))
                                    Text(item.title)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(Brand.ink)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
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
                    .frame(maxHeight: 420)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                Text(item.title).font(.title2.bold())
                Text(item.summary).foregroundStyle(.secondary)
                if model.applyFailed { Text("Could not apply this composition.").foregroundStyle(Brand.accent) }
            }
            .padding(20)
        }
        .safeAreaInset(edge: .bottom) {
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
                .padding(.vertical, 8)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("apply-composition")
            .disabled(model.isApplying)
            .padding(20)
            .background(Brand.paper)
        }
    }

    private func retry(_ action: @escaping () -> Void) -> some View {
        ContentUnavailableView {
            Label("Could not load the catalog", systemImage: "wifi.exclamationmark")
        } actions: {
            Button("Try again", action: action).buttonStyle(.bordered)
        }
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
