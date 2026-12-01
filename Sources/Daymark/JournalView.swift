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
    private let sheet = RoundedRectangle(cornerRadius: 22)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            toolbar
            if !dictation.transcript.isEmpty || dictation.message != nil {
                dictationPreview
            }
            editor
            saveStatus
        }
        .clipShape(sheet)
        .background {
            sheet.fill(palette.surface)
                .shadow(color: palette.raisedShadow, radius: 11, x: 0, y: 4)
        }
        .overlay {
            sheet.strokeBorder(editorFocused ? palette.accent : palette.line, lineWidth: 1)
                .allowsHitTesting(false)
        }
        .tint(palette.accent)
        .onChange(of: day) { _, _ in dictation.reset() }
        .onDisappear { dictation.reset() }
    }

    private var toolbar: some View {
        HStack(spacing: 12) {
            dictationButton

            if let status = dictation.phase.status {
                if dictation.phase == .recording {
                    Label(status, systemImage: "record.circle.fill")
                        .foregroundStyle(palette.accent)
                } else {
                    Text(status)
                        .foregroundStyle(palette.muted)
                }
            }

            Spacer(minLength: 0)
        }
        .font(.callout)
        .padding(.horizontal, 23)
        .padding(.vertical, 13)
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
        ZStack(alignment: .topLeading) {
            if entry.isEmpty {
                Text("Was möchtest du von diesem Tag festhalten?")
                    .foregroundStyle(palette.muted)
                    .padding(.top, 22)
                    .padding(.leading, 7)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }

            TextEditor(text: Binding(
                get: { store.journal(on: day) },
                set: { store.setJournal($0, on: day) }
            ))
            .scrollContentBackground(.hidden)
            .foregroundStyle(palette.ink)
            .lineSpacing(6)
            .padding(.top, 18)
            .frame(minHeight: 300)
            .focused($editorFocused)
            .accessibilityLabel("Tagebucheintrag")
            .accessibilityHint("Was möchtest du von diesem Tag festhalten?")
        }
        .font(.system(size: editorFontSize, design: .serif))
        .padding(.leading, 37)
        .padding(.trailing, 27)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(palette.accent.opacity(0.27))
                .frame(width: 2)
                .padding(.leading, 23)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private var saveStatus: some View {
        HStack {
            if store.errorMessage == nil {
                if entry.isEmpty {
                    Text("Dein Text wird automatisch gespeichert.")
                } else {
                    Label("Automatisch gespeichert", systemImage: "checkmark.circle")
                }
            }
            Spacer()
        }
        .font(.caption)
        .foregroundStyle(palette.muted)
        .frame(minHeight: 42)
        .padding(.horizontal, 23)
        .background(palette.surface)
    }

    private func appendTranscript() {
        let text = dictation.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }

        var updated = entry
        if !updated.isEmpty, !updated.hasSuffix("\n\n") {
            updated += updated.hasSuffix("\n") ? "\n" : "\n\n"
        }
        updated += text
        store.setJournal(updated, on: day)

        if store.journal(on: day) == updated {
            dictation.reset()
        }
    }
}
