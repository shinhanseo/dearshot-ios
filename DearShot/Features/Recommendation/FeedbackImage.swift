import Foundation
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

struct FeedbackImage: Sendable {
    let jpeg: Data
    let aspectRatio: String

    static func load(_ url: URL) async throws -> FeedbackImage {
        try await Task.detached(priority: .utility) {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                      kCGImageSourceCreateThumbnailFromImageAlways: true,
                      kCGImageSourceCreateThumbnailWithTransform: true,
                      kCGImageSourceThumbnailMaxPixelSize: 1280,
                  ] as CFDictionary) else { throw CameraService.Failure.noImage }
            let data = NSMutableData()
            guard let encoder = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else {
                throw CameraService.Failure.noImage
            }
            CGImageDestinationAddImage(encoder, image, [kCGImageDestinationLossyCompressionQuality: 0.88] as CFDictionary)
            guard CGImageDestinationFinalize(encoder) else { throw CameraService.Failure.noImage }
            let ratio = Double(min(image.width, image.height)) / Double(max(image.width, image.height))
            let aspectRatios = [("1:1", 1.0), ("4:3", 0.75), ("9:16", 0.5625)]
            let aspectRatio = aspectRatios.min { abs($0.1 - ratio) < abs($1.1 - ratio) }?.0 ?? "4:3"
            return FeedbackImage(jpeg: data as Data, aspectRatio: aspectRatio)
        }.value
    }

    static func message(for code: String) -> LocalizedStringKey {
        switch code {
        case "MOVE_SUBJECT_LEFT": "Move the subject a little left in the frame."
        case "MOVE_SUBJECT_RIGHT": "Move the subject a little right in the frame."
        case "MOVE_SUBJECT_UP": "Bring the subject higher in the frame."
        case "MOVE_SUBJECT_DOWN": "Bring the subject lower in the frame."
        case "STEP_CLOSER": "Take a small step closer."
        case "STEP_BACK": "Take a small step back."
        case "STRAIGHTEN_HORIZON": "Tilt the phone slightly to level the horizon."
        case "LOWER_CAMERA": "Lower the camera a little."
        case "RAISE_CAMERA": "Raise the camera a little."
        case "REDUCE_HEADROOM": "Leave less space above the head."
        case "FACE_CAMERA": "Ask the subject to look at the camera."
        case "RELAX_POSE": "Ask the subject to relax their shoulders."
        case "IMPROVE_LIGHTING": "Turn the subject toward the light."
        case "SOFTEN_EXPRESSION": "Ask the subject to relax their expression."
        case "KEEP_CURRENT": "This composition looks good as it is."
        default: "Couldn’t get a tip for this photo."
        }
    }
}
