import ImageIO

import SwiftUI

struct PhotoGallery: View {
    @Environment(\.dismiss) private var dismiss
    @State private var selected: CapturedPhoto?
    let photos: [CapturedPhoto]
    let store: PhotoStore

    var body: some View {
        NavigationStack {
            Group {
                if photos.isEmpty {
                    ContentUnavailableView("No photos yet", systemImage: "photo.on.rectangle")
                } else {
                    ScrollView {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3)) {
                            ForEach(photos) { photo in
                                Button {
                                    selected = photo
                                } label: {
                                    LocalPhoto(url: photo.url, maxDimension: 360)
                                        .aspectRatio(1, contentMode: .fit)
                                        .clipped()
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("View photo")
                            }
                        }
                        .padding()
                    }
                }
            }
            .navigationTitle("Photos from this session")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Close") { dismiss() } }
            .sheet(item: $selected) { photo in
                PhotoViewer(photos: photos, initialPhoto: photo, store: store)
            }
        }
    }
}

private struct PhotoViewer: View {
    @Environment(\.dismiss) private var dismiss
    @State private var selected: URL
    @State private var saving = false
    @State private var exportSucceeded: Bool?
    let photos: [CapturedPhoto]
    let store: PhotoStore

    init(photos: [CapturedPhoto], initialPhoto: CapturedPhoto, store: PhotoStore) {
        _selected = State(initialValue: initialPhoto.id)
        self.photos = photos
        self.store = store
    }

    var body: some View {
        NavigationStack {
            TabView(selection: $selected) {
                ForEach(photos) { photo in
                    LocalPhoto(url: photo.url, maxDimension: 1800, mode: .fit)
                        .tag(photo.id)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .background(.black)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save to Photos", action: save).disabled(saving)
                }
            }
        }
        .dearShotDialog(
            isPresented: exportSucceeded != nil,
            icon: exportSucceeded == true ? "checkmark.circle" : "exclamationmark.circle",
            title: exportSucceeded == true ? "Saved to Photos" : "Could not save to Photos"
        ) {
            Button("OK") { exportSucceeded = nil }
                .buttonStyle(DecisionButtonStyle())
        }
    }

    private func save() {
        guard let photo = photos.first(where: { $0.id == selected }) else { return }
        saving = true
        Task {
            defer { saving = false }
            do {
                try await store.export(photo)
                exportSucceeded = true
            } catch {
                exportSucceeded = false
            }
        }
    }
}

private struct LocalPhoto: View {
    let url: URL
    let maxDimension: Int
    var mode: ContentMode = .fill
    @State private var image: UIImage?

    var body: some View {
        GeometryReader { geometry in
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: mode)
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .clipped()
            } else {
                Color.secondary.opacity(0.15)
            }
        }
        .task(id: url) {
            image = await Task.detached(priority: .utility) {
                guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                      let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                          kCGImageSourceCreateThumbnailFromImageAlways: true,
                          kCGImageSourceCreateThumbnailWithTransform: true,
                          kCGImageSourceThumbnailMaxPixelSize: maxDimension,
                      ] as CFDictionary) else { return nil as UIImage? }
                return UIImage(cgImage: thumbnail)
            }.value
        }
    }
}
