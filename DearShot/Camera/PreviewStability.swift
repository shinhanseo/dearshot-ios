import CoreVideo
import Foundation

struct PreviewStability {
    private var previous: [Double] = []
    private var stableSince: TimeInterval?
    private var smoothedDifference = 0.0
    private(set) var latestDifference = 0.0

    mutating func ingest(_ frame: CVPixelBuffer, at time: TimeInterval) {
        CVPixelBufferLockBaseAddress(frame, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(frame, .readOnly) }
        guard CVPixelBufferIsPlanar(frame),
              let address = CVPixelBufferGetBaseAddressOfPlane(frame, 0) else { return }
        let buffer = address.assumingMemoryBound(to: UInt8.self)
        let width = CVPixelBufferGetWidthOfPlane(frame, 0)
        let height = CVPixelBufferGetHeightOfPlane(frame, 0)
        let stride = CVPixelBufferGetBytesPerRowOfPlane(frame, 0)
        guard width >= 64, height >= 64 else { return }

        // Average adjacent areas so small screen refresh bands do not dominate a frame.
        var samples: [Double] = []
        for row in 0..<12 {
            for column in 0..<12 {
                var total = 0
                for dy in [1, 3, 5] {
                    for dx in [1, 3, 5] {
                        let y = (row * 6 + dy) * height / 72
                        let x = (column * 6 + dx) * width / 72
                        total += Int(buffer[y * stride + x])
                    }
                }
                samples.append(Double(total) / 9)
            }
        }

        let mean = samples.reduce(0, +) / Double(samples.count)
        let centered = samples.map { ($0 - mean) / 255 }
        defer { previous = centered }
        guard previous.count == centered.count else {
            stableSince = time
            smoothedDifference = 0
            latestDifference = 0
            return
        }

        latestDifference = zip(centered, previous).reduce(0.0) { $0 + abs($1.0 - $1.1) } / Double(centered.count)
        smoothedDifference = smoothedDifference * 0.65 + latestDifference * 0.35

        if latestDifference > 0.14 || smoothedDifference > 0.065 {
            stableSince = time
        }
    }

    func isStable(at time: TimeInterval) -> Bool {
        stableSince.map { time - $0 >= 2 && latestDifference <= 0.08 } ?? false
    }
}
