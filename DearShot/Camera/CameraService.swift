@preconcurrency import AVFoundation
import Foundation

final class CameraService: NSObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    enum Failure: Error { case unavailable, permissionDenied, busy, noImage }

    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "com.hanseo.dearshot.camera")
    private let output = AVCapturePhotoOutput()
    private var input: AVCaptureDeviceInput?
    private var capture: (id: Int64, continuation: CheckedContinuation<Data, Error>)?

    func start(position: AVCaptureDevice.Position = .back) async throws {
        guard AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position) != nil else {
            throw Failure.unavailable
        }
        guard await AVCaptureDevice.requestAccess(for: .video) else {
            throw Failure.permissionDenied
        }
        try Task.checkCancellation()
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async {
                do {
                    try self.configure(position: position)
                    if !self.session.isRunning { self.session.startRunning() }
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    func stop() {
        queue.async {
            if self.session.isRunning { self.session.stopRunning() }
        }
    }

    func takePhoto(flash: Bool) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                guard self.session.isRunning else {
                    continuation.resume(throwing: Failure.unavailable)
                    return
                }
                guard self.capture == nil else {
                    continuation.resume(throwing: Failure.busy)
                    return
                }
                let settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
                if flash, self.output.supportedFlashModes.contains(.on) {
                    settings.flashMode = .on
                }
                if let connection = self.output.connection(with: .video),
                   connection.isVideoRotationAngleSupported(90) {
                    connection.videoRotationAngle = 90
                }
                self.capture = (settings.uniqueID, continuation)
                self.output.capturePhoto(with: settings, delegate: self)
            }
        }
    }

    private func configure(position: AVCaptureDevice.Position) throws {
        guard input?.device.position != position else { return }
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position) else {
            throw Failure.unavailable
        }
        let replacement = try AVCaptureDeviceInput(device: device)

        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .photo
        let previous = input
        if let previous { session.removeInput(previous) }
        guard session.canAddInput(replacement) else {
            if let previous { session.addInput(previous) }
            throw Failure.unavailable
        }
        session.addInput(replacement)
        if !session.outputs.contains(output) {
            guard session.canAddOutput(output) else {
                session.removeInput(replacement)
                if let previous { session.addInput(previous) }
                throw Failure.unavailable
            }
            session.addOutput(output)
        }
        input = replacement
    }

    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingPhoto photo: AVCapturePhoto,
        error: Error?
    ) {
        let id = photo.resolvedSettings.uniqueID
        let result = Result {
            if let error { throw error }
            guard let bytes = photo.fileDataRepresentation() else { throw Failure.noImage }
            return bytes
        }
        finish(id: id, result: result)
    }

    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings,
        error: Error?
    ) {
        if let error { finish(id: resolvedSettings.uniqueID, result: .failure(error)) }
    }

    private func finish(id: Int64, result: Result<Data, Error>) {
        queue.async {
            guard let capture = self.capture, capture.id == id else { return }
            self.capture = nil
            capture.continuation.resume(with: result)
        }
    }
}
