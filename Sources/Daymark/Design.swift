import SwiftUI

struct Palette {
    let scheme: ColorScheme

    init(_ scheme: ColorScheme) {
        self.scheme = scheme
    }

    var canvas: Color { color(0xF7F8F1, 0x191F1C) }
    var surface: Color { color(0xFFFFFF, 0x28312B) }
    var sidebar: Color { color(0xEDF1E8, 0x212923) }
    var hero: Color { color(0xE1EEDD, 0x354A3D) }
    var ink: Color { color(0x26382F, 0xF1F4EE) }
    var muted: Color { color(0x52635A, 0xC4CCC1) }
    var line: Color { color(0xDFE7DB, 0x4B584E) }
    var accent: Color { color(0x28604B, 0xACD9BC) }
    var accentWash: Color { color(0xDEEFE2, 0x374D40) }
    var onAccent: Color { color(0xFFFFFF, 0x1C3225) }
    var peach: Color { color(0xF8EAE0, 0x493933) }
    var lilac: Color { color(0xECE9F6, 0x3C374B) }
    var butter: Color { color(0xF7EEC9, 0x49432E) }
    var raisedShadow: Color { color(0x26382F, 0x080D0A).opacity(scheme == .dark ? 0.20 : 0.055) }

    private func color(_ light: UInt32, _ dark: UInt32) -> Color {
        let hex = scheme == .dark ? dark : light
        return Color(
            red: Double((hex >> 16) & 255) / 255,
            green: Double((hex >> 8) & 255) / 255,
            blue: Double(hex & 255) / 255
        )
    }
}

enum Design {
    static let title = Font.system(size: 40, weight: .medium, design: .rounded)
    static let section = Font.system(size: 21, weight: .semibold, design: .rounded)
    static let metadata = Font.system(size: 12, weight: .semibold)
    static let german = Locale(identifier: "de_DE")

    static func dateLabel(_ day: Day) -> String {
        day.date.formatted(.dateTime.day().month(.wide).year().locale(german))
    }

    static func shortDate(_ day: Day) -> String {
        day.date.formatted(.dateTime.day().month(.abbreviated).locale(german))
    }
}

struct PanelSurface: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let palette = Palette(colorScheme)
        let shape = RoundedRectangle(cornerRadius: 21)
        content
            .background {
                shape.fill(palette.surface)
                    .shadow(color: palette.raisedShadow, radius: 11, x: 0, y: 4)
            }
            .overlay {
                shape.strokeBorder(palette.line, lineWidth: 1)
                    .allowsHitTesting(false)
            }
    }
}

struct TileButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        let palette = Palette(colorScheme)
        let shape = RoundedRectangle(cornerRadius: 9)

        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(isEnabled ? palette.ink : palette.muted)
            .background(hovering || configuration.isPressed ? palette.accentWash : palette.surface, in: shape)
            .overlay {
                shape.strokeBorder(isFocused ? palette.accent : palette.line, lineWidth: isFocused ? 2 : 1)
                    .allowsHitTesting(false)
            }
            .contentShape(shape)
            .opacity(isEnabled ? 1 : 0.67)
            .onHover { hovering = isEnabled && $0 }
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        let palette = Palette(colorScheme)
        return configuration.label
            .font(.system(size: 13, weight: .semibold))
            .padding(.horizontal, 15)
            .frame(minHeight: 34)
            .foregroundStyle(palette.onAccent)
            .background(palette.accent, in: Capsule())
            .overlay {
                Capsule().strokeBorder(palette.onAccent.opacity(isFocused ? 0.75 : 0), lineWidth: 2)
                    .padding(2)
                    .allowsHitTesting(false)
            }
            .contentShape(Capsule())
            .opacity(isEnabled ? (configuration.isPressed || hovering ? 0.86 : 1) : 0.48)
            .onHover { hovering = isEnabled && $0 }
    }
}

struct PageHeader<Trailing: View>: View {
    @Environment(\.colorScheme) private var colorScheme

    let title: String
    let subtitle: String?
    @ViewBuilder let trailing: Trailing

    var body: some View {
        let palette = Palette(colorScheme)

        HStack(alignment: .bottom, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                if let subtitle {
                    Text(subtitle)
                        .font(Design.metadata)
                        .foregroundStyle(palette.muted)
                }
                Text(title)
                    .font(Design.title)
                    .foregroundStyle(palette.ink)
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 0)
            trailing
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
