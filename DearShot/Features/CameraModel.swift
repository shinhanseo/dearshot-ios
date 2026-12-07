import AVFoundation
import Foundation
import Observation

@MainActor
@Observable
final class CameraModel {
    enum Availability { case starting, ready, denied, unavailable }

    let camera: CameraService
    let photoStore: PhotoStore
    private(set) var availability = Availability.starting
    private(set) var photos: [CapturedPhoto] = []
    private(set) var activeGuide: CompositionDetail?
    private(set) var zoom: CameraService.Zoom?
    private(set) var isCapturing = false
    private(set) var captureFailed = false
    private(set) var position: AVCaptureDevice.Position = .back
    private var cameraGeneration = 0
    var flashEnabled = false
    var guideVisible = true

    init(camera: CameraService, photoStore: PhotoStore) {
        self.camera = camera
        self.photoStore = photoStore
    }

    func start(position requested: AVCaptureDevice.Position? = nil) async {
        cameraGeneration += 1
        let generation = cameraGeneration
        let target = requested ?? position
        let previousAvailability = availability
        availability = .starting
        do {
            try await camera.start(position: target)
            guard generation == cameraGeneration else { return }
            let zoom = await camera.zoom()
            guard generation == cameraGeneration else { return }
            position = target
            self.zoom = zoom
            availability = .ready
        } catch CameraService.Failure.permissionDenied {
            if generation == cameraGeneration { availability = .denied }
        } catch {
            guard generation == cameraGeneration else { return }
            availability = requested == nil ? .unavailable : previousAvailability
        }
    }

    func stop() {
        cameraGeneration += 1
        camera.stop()
    }

    func setZoom(_ ratio: Double) async {
        guard availability == .ready, !isCapturing else { return }
        let generation = cameraGeneration
        let result = await camera.zoom(to: ratio)
        if generation == cameraGeneration { zoom = result }
    }

    func focus(at devicePoint: CGPoint) {
        guard availability == .ready, !isCapturing else { return }
        camera.focus(at: devicePoint)
    }

    func capture() async -> CapturedPhoto? {
        guard availability == .ready, !isCapturing else { return nil }
        isCapturing = true
        captureFailed = false
        defer { isCapturing = false }
        do {
            let bytes = try await camera.takePhoto(flash: flashEnabled)
            let photo = try await photoStore.save(bytes)
            photos.insert(photo, at: 0)
            return photo
        } catch {
            captureFailed = true
            return nil
        }
    }

    func clearCaptureError() { captureFailed = false }

    func apply(_ detail: CompositionDetail) {
        activeGuide = detail
        guideVisible = true
    }

    func clearGuide() { activeGuide = nil }
}
