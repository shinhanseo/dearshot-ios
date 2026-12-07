import AVFoundation
import SwiftUI

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    let onFocus: (CGPoint, CGPoint) -> Void

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.layerForPreview.videoGravity = .resizeAspectFill
        view.layerForPreview.session = session
        view.onFocus = onFocus
        view.addGestureRecognizer(UITapGestureRecognizer(target: view, action: #selector(PreviewView.focusTap(_:))))
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) { uiView.onFocus = onFocus }

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var layerForPreview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }

        var onFocus: ((CGPoint, CGPoint) -> Void)?

        @objc func focusTap(_ gesture: UITapGestureRecognizer) {
            let location = gesture.location(in: self)
            let devicePoint = layerForPreview.captureDevicePointConverted(fromLayerPoint: location)
            onFocus?(location, devicePoint)
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            if let connection = layerForPreview.connection,
               connection.isVideoRotationAngleSupported(90) {
                connection.videoRotationAngle = 90
            }
        }
    }
}
