import SwiftUI

/// Renders the `tim.svg` pixel-art logo — teal filled rects plus a darker teal
/// polyline tracing the circuit lines. viewBox is 300x70; we scale to fit.
struct TimLogo: View {
    var height: CGFloat = 70
    var fill: Color = Color(red: 94/255, green: 234/255, blue: 212/255)    // #5eead4
    var stroke: Color = Color(red: 45/255, green: 212/255, blue: 191/255)   // #2dd4bf
    var animated: Bool = false

    private static let viewBoxSize = CGSize(width: 300, height: 70)

    private static let rects: [CGRect] = [
        CGRect(x: 0,   y: 0,  width: 96, height: 14),
        CGRect(x: 36,  y: 14, width: 24, height: 42),
        CGRect(x: 120, y: 0,  width: 24, height: 56),
        CGRect(x: 168, y: 0,  width: 36, height: 14),
        CGRect(x: 252, y: 0,  width: 36, height: 14),
        CGRect(x: 168, y: 14, width: 48, height: 14),
        CGRect(x: 240, y: 14, width: 48, height: 14),
        CGRect(x: 168, y: 28, width: 24, height: 14),
        CGRect(x: 216, y: 28, width: 24, height: 14),
        CGRect(x: 264, y: 28, width: 24, height: 14),
        CGRect(x: 168, y: 42, width: 24, height: 14),
        CGRect(x: 264, y: 42, width: 24, height: 14),
    ]

    private static let polylines: [[CGPoint]] = [
        [CGPoint(x: 6, y: 14),  CGPoint(x: 6, y: 21),  CGPoint(x: 36, y: 21)],
        [CGPoint(x: 96, y: 7),  CGPoint(x: 102, y: 7), CGPoint(x: 102, y: 21), CGPoint(x: 66, y: 21),  CGPoint(x: 66, y: 63),  CGPoint(x: 42, y: 63),  CGPoint(x: 42, y: 56)],
        [CGPoint(x: 144, y: 7), CGPoint(x: 150, y: 7), CGPoint(x: 150, y: 63), CGPoint(x: 126, y: 63), CGPoint(x: 126, y: 56)],
        [CGPoint(x: 204, y: 7), CGPoint(x: 210, y: 7), CGPoint(x: 210, y: 14)],
        [CGPoint(x: 288, y: 7), CGPoint(x: 294, y: 7), CGPoint(x: 294, y: 63), CGPoint(x: 270, y: 63), CGPoint(x: 270, y: 56)],
        [CGPoint(x: 216, y: 21), CGPoint(x: 222, y: 21), CGPoint(x: 222, y: 28)],
        [CGPoint(x: 198, y: 28), CGPoint(x: 198, y: 63), CGPoint(x: 174, y: 63), CGPoint(x: 174, y: 56)],
        [CGPoint(x: 210, y: 28), CGPoint(x: 210, y: 35), CGPoint(x: 216, y: 35)],
        [CGPoint(x: 222, y: 42), CGPoint(x: 222, y: 49), CGPoint(x: 246, y: 49), CGPoint(x: 246, y: 35), CGPoint(x: 258, y: 35), CGPoint(x: 258, y: 28)],
    ]

    var body: some View {
        Group {
            if animated {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                    canvas(time: context.date.timeIntervalSinceReferenceDate)
                }
            } else {
                canvas(time: 0)
            }
        }
        .aspectRatio(Self.viewBoxSize.width / Self.viewBoxSize.height, contentMode: .fit)
        .frame(height: height)
    }

    private func canvas(time: TimeInterval) -> some View {
        Canvas { ctx, size in
            let scale = min(size.width / Self.viewBoxSize.width,
                            size.height / Self.viewBoxSize.height)
            let offsetX = (size.width - Self.viewBoxSize.width * scale) / 2
            let offsetY = (size.height - Self.viewBoxSize.height * scale) / 2

            func s(_ p: CGPoint) -> CGPoint {
                CGPoint(x: offsetX + p.x * scale, y: offsetY + p.y * scale)
            }
            func sr(_ r: CGRect) -> CGRect {
                CGRect(
                    x: offsetX + r.minX * scale,
                    y: offsetY + r.minY * scale,
                    width: r.width * scale,
                    height: r.height * scale
                )
            }

            // Subtle pulsing on the filled letters when animated.
            let pulse = animated ? (0.65 + 0.35 * (sin(time * 2.8) + 1) / 2) : 1.0
            ctx.opacity = pulse
            var fillPath = Path()
            for r in Self.rects { fillPath.addRect(sr(r)) }
            ctx.fill(fillPath, with: .color(fill))

            // Circuit traces. When animated, each polyline draws progressively,
            // offsetting by its index so they "chase" around the logo.
            ctx.opacity = 0.65
            for (idx, poly) in Self.polylines.enumerated() {
                let pts = poly.map(s)
                guard let first = pts.first else { continue }

                let progress: Double
                if animated {
                    let cycle = 2.4
                    let stagger = Double(idx) / Double(Self.polylines.count) * 0.9
                    let t = (time / cycle).truncatingRemainder(dividingBy: 1.0)
                    let local = max(0.0, min(1.0, (t - stagger) / (1.0 - stagger)))
                    progress = local < 0 ? 0 : local
                } else {
                    progress = 1.0
                }

                let partial = partialPath(pts, progress: progress, start: first)
                ctx.stroke(
                    partial,
                    with: .color(stroke),
                    style: StrokeStyle(lineWidth: 2 * scale, lineCap: .square, lineJoin: .miter)
                )
            }
        }
    }

    /// Builds a path that traces `points` up to the given `progress` (0…1) of
    /// total polyline length, starting at `start`.
    private func partialPath(_ points: [CGPoint], progress: Double, start: CGPoint) -> Path {
        var path = Path()
        path.move(to: start)
        guard points.count > 1, progress > 0 else { return path }

        var totalLen: CGFloat = 0
        for i in 1..<points.count {
            totalLen += distance(points[i - 1], points[i])
        }
        let targetLen = totalLen * CGFloat(progress)

        var used: CGFloat = 0
        for i in 1..<points.count {
            let seg = distance(points[i - 1], points[i])
            if used + seg <= targetLen {
                path.addLine(to: points[i])
                used += seg
            } else {
                let remaining = targetLen - used
                let ratio = seg > 0 ? remaining / seg : 0
                let p = CGPoint(
                    x: points[i - 1].x + (points[i].x - points[i - 1].x) * ratio,
                    y: points[i - 1].y + (points[i].y - points[i - 1].y) * ratio
                )
                path.addLine(to: p)
                return path
            }
        }
        return path
    }

    private func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        let dx = a.x - b.x
        let dy = a.y - b.y
        return sqrt(dx * dx + dy * dy)
    }
}

#Preview {
    VStack(spacing: 24) {
        TimLogo(height: 50)
        TimLogo(height: 80)
    }
    .padding()
    .background(Theme.background)
}
