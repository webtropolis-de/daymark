import SwiftUI

struct DaymarkSettings: View {
    let store: DaybookStore
    @Binding var appearance: DaymarkAppearance
    @Binding var showMenuBarExtra: Bool
    @Binding var avatarSeed: Int

    var body: some View {
        TabView {
            AppearanceSettings(appearance: $appearance, showMenuBarExtra: $showMenuBarExtra)
                .tabItem { Label("Darstellung", systemImage: "circle.lefthalf.filled") }
            ReminderSettings()
                .tabItem { Label("Erinnerungen", systemImage: "bell") }
            Form {
                Section("Beim Anmelden") {
                    LoginItemSettings()
                }
            }
            .formStyle(.grouped)
            .tabItem { Label("Autostart", systemImage: "power") }
            AvatarSettings(seed: $avatarSeed)
                .tabItem { Label("Avatar", systemImage: "person.crop.circle") }
            BackupView(store: store)
                .tabItem { Label("Daten", systemImage: "externaldrive") }
        }
        .frame(width: 570, height: 458)
    }
}

private struct AppearanceSettings: View {
    @Environment(\.colorScheme) private var colorScheme
    @Binding var appearance: DaymarkAppearance
    @Binding var showMenuBarExtra: Bool

    private var palette: Palette { Palette(colorScheme) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 19) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Erscheinungsbild")
                        .font(Design.section)
                        .foregroundStyle(palette.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text("Mit „Wie macOS“ folgt Daymark der aktuellen Systemeinstellung.")
                        .foregroundStyle(palette.muted)
                }

                HStack(spacing: 10) {
                    ForEach(DaymarkAppearance.allCases) { mode in
                        appearanceOption(mode)
                    }
                }

                Toggle("Daymark in der Menüleiste anzeigen", isOn: $showMenuBarExtra)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .modifier(PanelSurface())
            }
            .padding(23)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(palette.canvas)
    }

    private func appearanceOption(_ mode: DaymarkAppearance) -> some View {
        let selected = appearance == mode
        let shape = RoundedRectangle(cornerRadius: 16)

        return Button {
            appearance = mode
        } label: {
            VStack(spacing: 10) {
                AppearancePreview(mode: mode)
                    .frame(height: 63)
                    .accessibilityHidden(true)
                HStack(spacing: 5) {
                    Text(mode.label)
                        .font(.subheadline.weight(.semibold))
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.subheadline)
                            .foregroundStyle(palette.accent)
                            .accessibilityHidden(true)
                    }
                }
                .frame(minHeight: 20)
            }
            .padding(9)
            .frame(maxWidth: .infinity)
            .background(palette.surface, in: shape)
            .overlay {
                shape.strokeBorder(selected ? palette.accent : palette.line, lineWidth: selected ? 2 : 1)
                    .allowsHitTesting(false)
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .foregroundStyle(palette.ink)
        .accessibilityLabel(mode.label)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct AppearancePreview: View {
    let mode: DaymarkAppearance

    var body: some View {
        Group {
            switch mode {
            case .light:
                preview(Palette(.light))
            case .dark:
                preview(Palette(.dark))
            case .system:
                HStack(spacing: 0) {
                    preview(Palette(.light))
                    preview(Palette(.dark))
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 9))
    }

    private func preview(_ palette: Palette) -> some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Circle().fill(palette.accent).frame(width: 7, height: 7)
                Capsule().fill(palette.line).frame(width: 11, height: 3)
                Capsule().fill(palette.line).frame(width: 8, height: 3)
                Spacer(minLength: 0)
            }
            .padding(5)
            .frame(maxHeight: .infinity)
            .background(palette.sidebar)
            VStack(alignment: .leading, spacing: 5) {
                RoundedRectangle(cornerRadius: 4).fill(palette.hero).frame(height: 17)
                RoundedRectangle(cornerRadius: 4).fill(palette.surface).frame(height: 12)
                Spacer(minLength: 0)
            }
            .padding(5)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(palette.canvas)
        }
    }
}

private struct AvatarSettings: View {
    @Environment(\.colorScheme) private var colorScheme
    @Binding var seed: Int

    private var palette: Palette { Palette(colorScheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Dein Avatar")
                .font(Design.section)
                .foregroundStyle(palette.ink)
                .accessibilityAddTraits(.isHeader)

            HStack(alignment: .center, spacing: 21) {
                Group {
                    if seed == 0 {
                        Image(systemName: "person.crop.circle")
                            .font(.system(size: 38, weight: .light))
                            .foregroundStyle(palette.accent)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(palette.hero, in: Circle())
                    } else {
                        DaymarkAvatar(seed: seed)
                    }
                }
                .frame(width: 92, height: 92)
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 10) {
                    Text(seed == 0 ? "Noch kein Avatar" : "In deiner Seitenleiste sichtbar")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.ink)
                    Text("Daymark kombiniert Farben, Frisuren und Gesichter direkt auf diesem Mac.")
                        .foregroundStyle(palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 12) {
                        Button(seed == 0 ? "Avatar generieren" : "Neu generieren") { generate() }
                            .buttonStyle(PrimaryButtonStyle())
                        if seed != 0 {
                            Button("Entfernen") { seed = 0 }
                                .buttonStyle(.borderless)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(18)
            .modifier(PanelSurface())
            Spacer(minLength: 0)
        }
        .padding(23)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(palette.canvas)
    }

    private func generate() {
        let next = Int.random(in: 1...999_999)
        seed = next == seed ? next + 1 : next
    }
}
