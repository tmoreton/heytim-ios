import SwiftUI

enum Theme {
    static let tealDark = Color(red: 13/255, green: 148/255, blue: 136/255)
    static let tealLight = Color(red: 94/255, green: 234/255, blue: 212/255)
    static let tealGradient = LinearGradient(
        colors: [tealDark, tealLight],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let background = Color(red: 248/255, green: 247/255, blue: 244/255)
    static let surface = Color.white
    static let bubbleUser = Color(red: 232/255, green: 230/255, blue: 225/255)
    static let textPrimary = Color(red: 28/255, green: 28/255, blue: 28/255)
    static let textSecondary = Color(red: 140/255, green: 140/255, blue: 140/255)
    static let inputBackground = Color(red: 242/255, green: 240/255, blue: 235/255)

    static let serifTitle = Font.system(.title, design: .serif).weight(.regular)
    static let serifBody = Font.system(.title3, design: .serif)
    static let serifLarge = Font.system(size: 30, weight: .regular, design: .serif)
}

struct Starburst: View {
    var size: CGFloat = 60
    var rayCount: Int = 12
    var color: Color = Theme.tealDark

    var body: some View {
        Canvas { ctx, canvasSize in
            let center = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
            let inner = size * 0.15
            let outer = size * 0.5
            for i in 0..<rayCount {
                let angle = (Double(i) / Double(rayCount)) * .pi * 2 - .pi / 2
                let p1 = CGPoint(
                    x: center.x + cos(angle) * inner,
                    y: center.y + sin(angle) * inner
                )
                let p2 = CGPoint(
                    x: center.x + cos(angle) * outer,
                    y: center.y + sin(angle) * outer
                )
                var path = Path()
                path.move(to: p1)
                path.addLine(to: p2)
                ctx.stroke(
                    path,
                    with: .color(color),
                    style: StrokeStyle(lineWidth: size * 0.05, lineCap: .round)
                )
            }
        }
        .frame(width: size, height: size)
    }
}

#Preview {
    VStack(spacing: 20) {
        Starburst(size: 80)
        Starburst(size: 40, color: Theme.tealLight)
    }
    .padding()
    .background(Theme.background)
}
