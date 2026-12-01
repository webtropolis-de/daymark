import SwiftUI

@MainActor
struct JournalView: View {
    let store: DaybookStore
    let day: Day

    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric(relativeTo: .body) private var editorFontSize = 17.0
    @State private var dictation = JournalDictation()
    @FocusState private var editorFocused: Bool

    private var palette: Palette { Palette(colorScheme) }
    private var entry: String { store.journal(on: day) }
    private var wordCount: Int { entry.split(whereSeparator: \.isWhitespace).count }
    private let sheet = RoundedRectangle(cornerRadius: 22)

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 18) {
                writingSheet
                    .frame(minWidth: 440)
                writingPrompts
                    .frame(width: 223)
            }

            VStack(alignment: .leading, spacing: 18) {
                writingSheet
                writingPrompts
            }
        }
        .tint(palette.accent)
        .onChange(of: day) { _, _ in dictation.reset() }
        .onDisappear { dictation.reset() }
    }

    private var writingSheet: some View {
        VStack(alignment: .leading, spacing: 0) {
            toolbar
            if !dictation.transcript.isEmpty || dictation.message != nil {
                dictationPreview
            }
            editor
            saveStatus
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .clipShape(sheet)
        .background {
            sheet.fill(palette.surface)
                .shadow(color: palette.raisedShadow, radius: 11, x: 0, y: 4)
        }
        .overlay {
            sheet.strokeBorder(editorFocused ? palette.accent : palette.line, lineWidth: 1)
                .allowsHitTesting(false)
        }
    }

    private var toolbar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 11) {
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(palette.ink)
                    .frame(width: 37, height: 37)
                    .background(palette.surface.opacity(0.7), in: RoundedRectangle(cornerRadius: 11))
                    .accessibilityHidden(true)
                Text("Dein Eintrag")
                    .font(Design.section)
                    .foregroundStyle(palette.ink)
                    .accessibilityAddTraits(.isHeader)

                Spacer(minLength: 10)
                dictationButton
            }
            if let status = dictation.phase.status {
                Label(status, systemImage: dictation.phase == .recording ? "record.circle.fill" : "mic.badge.ellipsis")
                    .font(.callout)
                    .foregroundStyle(palette.muted)
            }
        }
        .padding(.horizontal, 23)
        .padding(.vertical, 16)
        .background(palette.peach)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(palette.line)
                .frame(height: 1)
                .allowsHitTesting(false)
        }
    }

    private var dictationButton: some View {
        Button {
            if dictation.phase == .recording {
                dictation.stop()
            } else {
                dictation.start()
            }
        } label: {
            Label(
                dictation.phase == .recording ? "Aufnahme stoppen" : "Diktieren",
                systemImage: dictation.phase == .recording ? "stop.fill" : "mic"
            )
        }
        .buttonStyle(PrimaryButtonStyle())
        .help("Diktiere auf Deutsch. Die Spracherkennung läuft lokal und nimmt bis zu 55 Sekunden pro Abschnitt auf.")
        .disabled(
            dictation.phase == .authorizing || dictation.phase == .finishing ||
                (dictation.phase == .idle && !dictation.transcript.isEmpty)
        )
    }

    private var dictationPreview: some View {
        VStack(alignment: .leading, spacing: 9) {
            if !dictation.transcript.isEmpty {
                Text("Erkannter Text")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.ink)

                ViewThatFits(in: .vertical) {
                    transcribedText
                    ScrollView {
                        transcribedText
                    }
                    .frame(height: 116)
                }
                .frame(maxHeight: 116, alignment: .topLeading)

                if dictation.phase == .idle {
                    HStack(spacing: 8) {
                        Button("Text übernehmen", action: appendTranscript)
                            .buttonStyle(PrimaryButtonStyle())
                        Button {
                            dictation.reset()
                        } label: {
                            Text("Verwerfen")
                                .padding(.horizontal, 12)
                                .frame(minHeight: 34)
                        }
                        .buttonStyle(TileButtonStyle())
                    }
                }
            }

            if let message = dictation.message {
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 22)
        .padding(.vertical, 14)
        .background(palette.canvas)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(palette.line)
                .frame(height: 1)
                .allowsHitTesting(false)
        }
    }

    private var transcribedText: some View {
        Text(dictation.transcript)
            .font(.body)
            .foregroundStyle(palette.ink)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var editor: some View {
        Text(entry + "\n")
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 6)
            .padding(.vertical, 25)
            .hidden()
            .accessibilityHidden(true)
            .frame(minHeight: 365, maxHeight: 650)
            .overlay {
                ZStack(alignment: .topLeading) {
                    if entry.isEmpty {
                        Text("Was möchtest du von diesem Tag festhalten?")
                            .foregroundStyle(palette.muted)
                            .padding(.top, 26)
                            .padding(.leading, 6)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }

                    TextEditor(text: Binding(
                        get: { store.journal(on: day) },
                        set: { store.setJournal($0, on: day) }
                    ))
                    .scrollContentBackground(.hidden)
                    .foregroundStyle(palette.ink)
                    .padding(.vertical, 21)
                    .focused($editorFocused)
                    .accessibilityLabel("Tagebucheintrag")
                    .accessibilityHint("Was möchtest du von diesem Tag festhalten?")
                }
            }
            .font(.system(size: editorFontSize, design: .serif))
            .lineSpacing(6)
            .padding(.leading, 41)
            .padding(.trailing, 24)
            .overlay(alignment: .leading) {
                HStack(spacing: 3) {
                    Rectangle().fill(palette.accent.opacity(0.30)).frame(width: 1)
                    Rectangle().fill(palette.accent.opacity(0.18)).frame(width: 1)
                }
                .padding(.leading, 25)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
    }

    private var writingPrompts: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Schreibimpulse")
                .font(.headline)
                .foregroundStyle(palette.ink)
                .accessibilityAddTraits(.isHeader)
            Text("Füge eine Frage hinzu, wenn dir der Anfang schwerfällt.")
                .font(.callout)
                .foregroundStyle(palette.muted)
                .fixedSize(horizontal: false, vertical: true)

            ForEach(WritingPrompt.allCases) { prompt in
                Button {
                    if insert(prompt.question + "\n") { editorFocused = true }
                } label: {
                    HStack(spacing: 9) {
                        Image(systemName: prompt.icon)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(palette.ink)
                            .frame(width: 28, height: 28)
                            .background(prompt.color(palette), in: RoundedRectangle(cornerRadius: 8))
                            .accessibilityHidden(true)
                        Text(prompt.question)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Image(systemName: "plus")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.accent)
                            .accessibilityHidden(true)
                    }
                    .padding(.vertical, 7)
                    .padding(.horizontal, 9)
                }
                .buttonStyle(TileButtonStyle())
                .accessibilityHint("Fügt die Frage am Ende des Tagebucheintrags ein.")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(PanelSurface())
    }

    private var saveStatus: some View {
        HStack {
            if store.errorMessage != nil {
                Label("Speicherstatus prüfen", systemImage: "exclamationmark.circle")
            } else if entry.isEmpty {
                Text("Dein Text wird automatisch gespeichert.")
            } else {
                Label("Automatisch gespeichert", systemImage: "checkmark.circle")
            }
            Spacer()
            Text(wordCount == 1 ? "1 Wort" : "\(wordCount) Wörter")
                .monospacedDigit()
        }
        .font(.caption)
        .foregroundStyle(palette.muted)
        .frame(minHeight: 42)
        .padding(.horizontal, 23)
        .background(palette.canvas)
        .overlay(alignment: .top) {
            Rectangle().fill(palette.line).frame(height: 1).allowsHitTesting(false)
        }
    }

    private func appendTranscript() {
        let text = dictation.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }

        if insert(text) { dictation.reset() }
    }

    private func insert(_ text: String) -> Bool {
        var updated = entry
        if !updated.isEmpty, !updated.hasSuffix("\n\n") {
            updated += updated.hasSuffix("\n") ? "\n" : "\n\n"
        }
        updated += text
        store.setJournal(updated, on: day)

        return store.journal(on: day) == updated
    }
}

private enum WritingPrompt: CaseIterable, Identifiable {
    case good, reflection, tomorrow

    var id: Self { self }

    var question: String {
        switch self {
        case .good: "Was hat dir heute gutgetan?"
        case .reflection: "Was hat dich beschäftigt?"
        case .tomorrow: "Was nimmst du mit in den nächsten Tag?"
        }
    }

    var icon: String {
        switch self {
        case .good: "heart"
        case .reflection: "bubble.left"
        case .tomorrow: "arrow.forward"
        }
    }

    func color(_ palette: Palette) -> Color {
        switch self {
        case .good: palette.peach
        case .reflection: palette.lilac
        case .tomorrow: palette.accentWash
        }
    }
}
