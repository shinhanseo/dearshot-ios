import SwiftUI

struct CameraScanSweep: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date.now

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { timeline in
            Canvas { context, size in
                let elapsed = max(0, timeline.date.timeIntervalSince(start))
                let cycle = elapsed.truncatingRemainder(dividingBy: 2.8) / 1.4
                let position = reduceMotion ? 0.42 : 0.15 + 0.57 * (cycle <= 1 ? cycle : 2 - cycle)
                let y = size.height * position
                let cellWidth = size.width / 4
                let cellHeight = size.height / 5
                var mesh = Path()
                for row in 0..<5 {
                    for column in 0..<4 {
                        let left = Double(column) * cellWidth
                        let top = Double(row) * cellHeight
                        mesh.move(to: CGPoint(x: left, y: top + cellHeight * 0.5))
                        mesh.addLine(to: CGPoint(x: left + cellWidth * 0.5, y: top))
                        mesh.addLine(to: CGPoint(x: left + cellWidth, y: top + cellHeight))
                    }
                }
                context.stroke(mesh, with: .color(.white.opacity(0.28)), lineWidth: 0.7)

                let blue = Color(red: 0.74, green: 0.91, blue: 1)
                let start = CGPoint(x: 0, y: y)
                let end = CGPoint(x: size.width, y: y)
                let beam = Path { path in path.move(to: start); path.addLine(to: end) }
                let shades = [Color.clear, blue, .white, Brand.accent, .clear]
                let gradient = GraphicsContext.Shading.linearGradient(Gradient(colors: shades),
                                                                       startPoint: start, endPoint: end)
                var glow = context
                glow.opacity = 0.24
                glow.stroke(beam, with: gradient, lineWidth: 8)
                context.stroke(beam, with: gradient, lineWidth: 2)

                for (index, fraction) in [0.28, 0.54, 0.77].enumerated() {
                    let radius: CGFloat = index == 1 ? 4 : 3
                    let center = CGPoint(x: size.width * fraction, y: y)
                    let point = CGRect(x: center.x - radius, y: center.y - radius,
                                       width: 2 * radius, height: 2 * radius)
                    context.fill(Path(ellipseIn: point), with: .color(.white))
                    context.fill(Path(ellipseIn: point.insetBy(dx: 1, dy: 1)),
                                 with: .color(index == 0 ? blue : Brand.accent))
                }
            }
        }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
