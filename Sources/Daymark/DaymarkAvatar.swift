import SwiftUI

struct DaymarkAvatar: View {
    let seed: Int

    var body: some View {
        Canvas { context, size in
            let factor = min(size.width, size.height) / 100
            var context = context
            context.translateBy(x: (size.width - factor * 100) / 2, y: (size.height - factor * 100) / 2)
            context.scaleBy(x: factor, y: factor)
            drawPortrait(in: context)
        }
        .clipShape(Circle())
    }

    private func drawPortrait(in context: GraphicsContext) {
        let variant = seed.magnitude
        let backdrop = Self.colors([0xDCEBD5, 0xEEE4FF, 0xF9DEC9, 0xF7E5AC, 0xD2E8ED], at: variant)
        let skin = Self.colors([0xEFBE96, 0xDB9F70, 0xA96448, 0x754631, 0xF0CDB5], at: variant / 5)
        let hair = Self.colors([0x352C35, 0x633C31, 0xA45434, 0x524458, 0x2C493E], at: variant / 25)
        let shirt = Self.colors([0x568674, 0x7C6698, 0xAF6267, 0x3D6E91], at: variant / 125)
        let hairstyle = (variant / 500) % 4
        let wearsGlasses = (variant / 2_000) % 3 == 0

        context.fill(Path(CGRect(x: 0, y: 0, width: 100, height: 100)), with: .color(backdrop))
        context.stroke(ellipse(11, 11, 78, 78), with: .color(.white.opacity(0.56)), lineWidth: 1.4)
        context.fill(ellipse(14, 76, 72, 53), with: .color(shirt))

        if hairstyle == 3 {
            context.fill(ellipse(23, 16, 54, 59), with: .color(hair))
        }
        context.fill(ellipse(28, 47, 13, 16), with: .color(skin))
        context.fill(ellipse(59, 47, 13, 16), with: .color(skin))
        context.fill(Path(roundedRect: CGRect(x: 43, y: 68, width: 14, height: 15), cornerRadius: 5), with: .color(skin))
        context.fill(Path(roundedRect: CGRect(x: 33, y: 28, width: 34, height: 47), cornerRadius: 16), with: .color(skin))

        let crown = Path { crown in
            crown.move(to: CGPoint(x: 29, y: 49))
            crown.addCurve(to: CGPoint(x: 70, y: 47), control1: CGPoint(x: 21, y: 12), control2: CGPoint(x: 72, y: 9))
            crown.addQuadCurve(to: CGPoint(x: 59, y: 29), control: CGPoint(x: 63, y: 47))
            crown.addQuadCurve(to: CGPoint(x: 29, y: 49), control: CGPoint(x: 44, y: 43))
            crown.closeSubpath()
        }
        context.fill(crown, with: .color(hair))
        if hairstyle == 1 { context.fill(ellipse(45, 10, 23, 18), with: .color(hair)) }
        if hairstyle == 2 {
            for x in [30.0, 40, 50, 60] {
                context.fill(ellipse(x, 19, 13, 16), with: .color(hair))
            }
        }

        let detail = Color(red: 0.19, green: 0.15, blue: 0.18)
        for x in [40.0, 56.0] {
            context.fill(ellipse(x + 1, 50, 3.2, 4), with: .color(detail))
        }
        if wearsGlasses {
            for x in [36.5, 52.5] {
                context.stroke(ellipse(x, 46, 13, 12), with: .color(detail), lineWidth: 1.65)
            }
            context.stroke(Path { path in
                path.move(to: CGPoint(x: 49.5, y: 51))
                path.addLine(to: CGPoint(x: 52.5, y: 51))
            }, with: .color(detail), lineWidth: 1.65)
        }
        context.stroke(Path { path in
            path.move(to: CGPoint(x: 45, y: 62))
            path.addQuadCurve(to: CGPoint(x: 56, y: 62), control: CGPoint(x: 50.5, y: 70))
        }, with: .color(detail), style: StrokeStyle(lineWidth: 1.65, lineCap: .round))
    }

    private func ellipse(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: x, y: y, width: width, height: height))
    }

    private static func colors(_ colors: [UInt32], at variant: UInt) -> Color {
        let hex = colors[Int(variant % UInt(colors.count))]
        return Color(
            red: Double((hex >> 16) & 255) / 255,
            green: Double((hex >> 8) & 255) / 255,
            blue: Double(hex & 255) / 255
        )
    }
}
