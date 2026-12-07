@preconcurrency import AVFoundation
import CoreImage
import CoreMotion
import Foundation

final class CameraService: NSObject, AVCapturePhotoCaptureDelegate, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    enum Failure: Error { case unavailable, permissionDenied, busy, noImage }

    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "com.hanseo.dearshot.camera")
    private let output = AVCapturePhotoOutput()
    private let videoOutput = AVCaptureVideoDataOutput()
    private let imageContext = CIContext()
    private var stability = PreviewStability()
    private var latestFrame: CVPixelBuffer?
    private var latestFrameTime: TimeInterval = 0
    private var diagnosticTime: TimeInterval = 0
    private let motion = CMMotionManager()
    private var motionStableSince: TimeInterval?

    struct Zoom: Equatable {
        let minimum: Double
        let maximum: Double
        let ratio: Double

        var presets: [Double] { [minimum < 0.98 ? minimum : 1, 1, 2]
            .filter { $0 >= minimum && $0 <= maximum }
            .reduce(into: []) { if !$0.contains($1) { $0.append($1) } } }
    }

    struct Snapshot: Sendable {
        let jpeg: Data
        let capturedAt: Date
    }
    private var input: AVCaptureDeviceInput?
    private var capture: (id: Int64, continuation: CheckedContinuation<Data, Error>)?

    func start(position: AVCaptureDevice.Position = .back) async throws {
        guard Self.device(for: position) != nil else {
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
                    if self.motion.isDeviceMotionAvailable, !self.motion.isDeviceMotionActive {
                        self.motion.deviceMotionUpdateInterval = 0.1
                        self.motion.startDeviceMotionUpdates()
                    }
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
            self.motion.stopDeviceMotionUpdates()
            self.resetFrames()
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
        guard let device = Self.device(for: position) else {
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
        if !session.outputs.contains(videoOutput), session.canAddOutput(videoOutput) {
            videoOutput.videoSettings = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
            ]
            videoOutput.alwaysDiscardsLateVideoFrames = true
            videoOutput.setSampleBufferDelegate(self, queue: queue)
            session.addOutput(videoOutput)
        }
        input = replacement
        if let video = videoOutput.connection(with: .video), video.isVideoRotationAngleSupported(90) {
            video.videoRotationAngle = 90
        }
        if let connection = videoOutput.connection(with: .video), connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = position == .front
        }
        if (try? device.lockForConfiguration()) != nil {
            device.videoZoomFactor = min(max(Self.wideFactor(device), device.minAvailableVideoZoomFactor), device.maxAvailableVideoZoomFactor)
            device.unlockForConfiguration()
        }
        resetFrames()
    }

    private static func device(for position: AVCaptureDevice.Position) -> AVCaptureDevice? {
        let types: [AVCaptureDevice.DeviceType] = position == .back
            ? [.builtInTripleCamera, .builtInDualWideCamera, .builtInWideAngleCamera]
            : [.builtInWideAngleCamera]
        return types.lazy.compactMap { AVCaptureDevice.default($0, for: .video, position: position) }.first
    }

    private static func wideFactor(_ device: AVCaptureDevice) -> CGFloat {
        guard device.constituentDevices.contains(where: { $0.deviceType == .builtInUltraWideCamera }) else { return 1 }
        return CGFloat(device.virtualDeviceSwitchOverVideoZoomFactors.first?.doubleValue ?? 1)
    }

    func zoom(to ratio: Double? = nil) async -> Zoom? {
        await withCheckedContinuation { continuation in
            queue.async {
                guard let device = self.input?.device else {
                    continuation.resume(returning: nil)
                    return
                }
                let base = Self.wideFactor(device)
                let cap = max(base, min(device.maxAvailableVideoZoomFactor, base * 10))
                if let ratio, ratio.isFinite, (try? device.lockForConfiguration()) != nil {
                    device.videoZoomFactor = min(max(ratio * base, device.minAvailableVideoZoomFactor), cap)
                    device.unlockForConfiguration()
                    self.resetFrames()
                }
                continuation.resume(returning: Zoom(
                    minimum: device.minAvailableVideoZoomFactor / base,
                    maximum: cap / base,
                    ratio: device.videoZoomFactor / base
                ))
            }
        }
    }

    func focus(at point: CGPoint) {
        queue.async {
            guard let device = self.input?.device,
                  (try? device.lockForConfiguration()) != nil else { return }
            defer { device.unlockForConfiguration() }
            if device.isFocusPointOfInterestSupported && device.isFocusModeSupported(.autoFocus) {
                device.focusPointOfInterest = point
                device.focusMode = .autoFocus
            }
            if device.isExposurePointOfInterestSupported && device.isExposureModeSupported(.continuousAutoExposure) {
                device.exposurePointOfInterest = point
                device.exposureMode = .continuousAutoExposure
            }
        }
    }

    func stableSnapshot(previewAspectRatio: Double) async -> Snapshot? {
        await withCheckedContinuation { continuation in
            queue.async {
                let now = ProcessInfo.processInfo.systemUptime
                let hasFrame = self.latestFrame != nil && now - self.latestFrameTime < 0.6
                let imageStable = self.stability.isStable(at: now)
                let motionStable = self.motionStableSince.map { now - $0 >= 2 } ?? false
                let canUseMotion = motionStable && self.stability.latestDifference <= 0.13
                guard let frame = self.latestFrame, hasFrame, imageStable || canUseMotion else {
                    #if DEBUG
                    if now - self.diagnosticTime > 3 {
                        self.diagnosticTime = now
                        print("[DearShot AI] waiting frame=\(hasFrame) image=\(imageStable) motion=\(motionStable) difference=\(self.stability.latestDifference)")
                    }
                    #endif
                    continuation.resume(returning: nil)
                    return
                }
                let raw = CIImage(cvPixelBuffer: frame)
                let area = Self.previewCrop(in: raw.extent, aspectRatio: previewAspectRatio)
                let crop = raw.cropped(to: area)
                    .transformed(by: CGAffineTransform(translationX: -area.minX, y: -area.minY))
                let scale = min(1, 1080 / max(area.width, area.height))
                let image = crop.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
                let data = self.imageContext.jpegRepresentation(
                    of: image, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                    options: [:]
                )
                continuation.resume(returning: data.map { Snapshot(jpeg: $0, capturedAt: Date()) })
            }
        }
    }

    private static func previewCrop(in extent: CGRect, aspectRatio: Double) -> CGRect {
        guard aspectRatio.isFinite && (0.25...4).contains(aspectRatio) else { return extent }
        let width = min(extent.width, extent.height * aspectRatio)
        let height = min(extent.height, extent.width / aspectRatio)
        return CGRect(x: extent.midX - width / 2, y: extent.midY - height / 2,
                      width: width, height: height).integral.intersection(extent)
    }

    func resetStability() { queue.async { self.resetFrames() } }

    private func resetFrames() {
        stability = PreviewStability()
        latestFrame = nil
        latestFrameTime = 0
        motionStableSince = nil
    }

    private func updateMotion(at time: TimeInterval) {
        guard let reading = motion.deviceMotion else {
            motionStableSince = nil
            return
        }
        let rotation = reading.rotationRate
        let acceleration = reading.userAcceleration
        let speed = sqrt(rotation.x * rotation.x + rotation.y * rotation.y + rotation.z * rotation.z)
        let movement = sqrt(acceleration.x * acceleration.x + acceleration.y * acceleration.y + acceleration.z * acceleration.z)
        if speed > 0.18 || movement > 0.14 {
            motionStableSince = nil
        } else if motionStableSince == nil {
            motionStableSince = time
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let now = ProcessInfo.processInfo.systemUptime
        guard now - latestFrameTime >= 0.18, let frame = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        latestFrame = frame
        latestFrameTime = now
        stability.ingest(frame, at: now)
        updateMotion(at: now)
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
