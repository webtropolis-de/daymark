import SwiftUI
import UniformTypeIdentifiers

struct BackupView: View {
    let store: DaybookStore

    @State private var showsImporter = false
    @State private var showsExporter = false
    @State private var backupDocument: ArchiveDocument?
    @State private var restoreDraft: RestoreDraft?
    @State private var feedback: ArchiveFileFeedback?
    @State private var isReadingBackup = false

    var body: some View {
        Form {
            if let restoreDraft {
                restorePreview(restoreDraft)
            }

            Section("Daymark-Daten") {
                Text("Eine Sicherung enthält deine Gewohnheiten, Check-ins, Wochenausblicke und Tagebucheinträge.")
                    .foregroundStyle(.secondary)
                HStack {
                    Button("Sicherung speichern …", systemImage: "square.and.arrow.up", action: prepareExport)
                    Button("Sicherung öffnen …", systemImage: "arrow.down.doc") {
                        feedback = nil
                        showsImporter = true
                    }
                }
                .disabled(isReadingBackup || restoreDraft != nil)
            }

            if isReadingBackup {
                Section {
                    ProgressView("Sicherung wird gelesen …")
                        .controlSize(.small)
                }
            }

            if let feedback {
                Section {
                    Label(feedback.title, systemImage: feedback.icon)
                }
            }
        }
        .formStyle(.grouped)
        .fileImporter(isPresented: $showsImporter, allowedContentTypes: [.json], onCompletion: prepareRestore)
        .fileExporter(
            isPresented: $showsExporter,
            document: backupDocument,
            contentType: .json,
            defaultFilename: "Daymark-Sicherung.json"
        ) { result in
            backupDocument = nil
            feedback = ArchiveFileFeedback.saved(result: result, title: "Daymark-Sicherung gespeichert.")
        }
    }

    private func restorePreview(_ draft: RestoreDraft) -> some View {
        let preview = draft.preview
        let addedDays = preview.days.count { !$0.alreadyExists }

        return Section("Vorschau der Wiederherstellung") {
            Text(draft.filename).font(.subheadline.weight(.semibold))
            Text("Deine vorhandenen Angaben bleiben erhalten. Daymark ergänzt fehlende Tage und Angaben aus der Sicherung.")
                .foregroundStyle(.secondary)
            if draft.wasUpdated {
                Label("Die Vorschau wurde aktualisiert. Prüfe sie bitte erneut.", systemImage: "arrow.clockwise")
                    .foregroundStyle(.secondary)
            }
            if preview.habitsAdded > 0 {
                LabeledContent("Neue Gewohnheiten", value: "\(preview.habitsAdded)")
            }
            if addedDays > 0 {
                LabeledContent("Neue Tage", value: "\(addedDays)")
            }
            if preview.days.count > addedDays {
                LabeledContent("Ergänzte Tage", value: "\(preview.days.count - addedDays)")
            }
            if preview.weekOutlooksAdded > 0 {
                LabeledContent("Ergänzte Wochenausblicke", value: "\(preview.weekOutlooksAdded)")
            }
            if preview.conflicts > 0 {
                LabeledContent("Abweichende Angaben, die übersprungen werden", value: "\(preview.conflicts)")
            }
            if !preview.days.isEmpty {
                DisclosureGroup("Betroffene Tage") {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 9) {
                            ForEach(preview.days) { change in
                                let action = change.alreadyExists ? "Ergänzung" : "Neuer Tag"
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("\(Design.dateLabel(change.day)) · \(action)")
                                        .font(.subheadline.weight(.semibold))
                                    Text(change.summary)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 7)
                    }
                    .frame(height: 110)
                }
            }
            if !preview.hasChanges {
                Text("Diese Sicherung enthält keine zusätzlichen Angaben für deine aktuellen Daten.")
                    .foregroundStyle(.secondary)
            }
            HStack {
                Button("Abbrechen") { restoreDraft = nil }
                Spacer()
                Button("Ergänzungen übernehmen") { restore(draft) }
                    .buttonStyle(.borderedProminent)
                    .disabled(!preview.hasChanges)
            }
        }
    }

    private func prepareExport() {
        do {
            let data = try store.exportBackup()
            feedback = nil
            backupDocument = ArchiveDocument(data: data)
            showsExporter = true
        } catch {
            feedback = .error(error.localizedDescription)
        }
    }

    private func prepareRestore(_ result: Result<URL, any Error>) {
        switch result {
        case .success(let url):
            isReadingBackup = true
            Task {
                defer { isReadingBackup = false }
                do {
                    let data = try await Task.detached(priority: .userInitiated) {
                        let accessing = url.startAccessingSecurityScopedResource()
                        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                        return try Data(contentsOf: url)
                    }.value
                    restoreDraft = RestoreDraft(data: data, filename: url.lastPathComponent, preview: try store.previewBackup(data))
                } catch {
                    feedback = .error(error.localizedDescription)
                }
            }
        case .failure(let error):
            feedback = ArchiveFileFeedback.saved(result: .failure(error), title: "")
        }
    }

    private func restore(_ draft: RestoreDraft) {
        do {
            let current = try store.previewBackup(draft.data)
            if current != draft.preview {
                restoreDraft = RestoreDraft(data: draft.data, filename: draft.filename, preview: current, wasUpdated: true)
                return
            }
            try store.restoreBackup(draft.data)
            restoreDraft = nil
            feedback = .success("Ergänzungen aus der Sicherung übernommen.")
        } catch {
            feedback = .error(error.localizedDescription)
        }
    }
}

private struct RestoreDraft {
    let data: Data
    let filename: String
    let preview: BackupPreview
    var wasUpdated = false
}

private extension BackupPreview.DayChange {
    var summary: String {
        [
            habitAnswersAdded > 0 ? "\(habitAnswersAdded) Gewohnheiten" : nil,
            moodAnswersAdded > 0 ? "\(moodAnswersAdded) Check-in-Antworten" : nil,
            journalAdded ? "Tagebuch" : nil,
            checkInCompletionAdded ? "Check-in-Abschluss" : nil,
            restDaysAdded > 0 ? "\(restDaysAdded) Ruhetage" : nil
        ]
        .compactMap { $0 }
        .joined(separator: " · ")
    }
}
