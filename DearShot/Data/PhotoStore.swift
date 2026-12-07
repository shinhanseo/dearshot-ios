import Foundation
import Photos

struct CapturedPhoto: Identifiable, Sendable {
    let url: URL
    var id: URL { url }
}

actor PhotoStore {
    private let directory: URL

    init(directory: URL) {
        self.directory = directory
    }

    func save(_ jpeg: Data) throws -> CapturedPhoto {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appending(path: UUID().uuidString + ".jpg")
        try jpeg.write(to: url, options: .atomic)
        return CapturedPhoto(url: url)
    }

    func export(_ photo: CapturedPhoto) async throws {
        let authorization = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard authorization == .authorized || authorization == .limited else {
            throw ExportError.permissionDenied
        }

        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCreationRequest.forAsset()
            request.addResource(with: .photo, fileURL: photo.url, options: nil)
        }
    }

    enum ExportError: Error { case permissionDenied }
}
