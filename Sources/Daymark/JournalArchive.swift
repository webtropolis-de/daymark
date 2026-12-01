import Foundation
import SwiftUI
import UniformTypeIdentifiers

struct ArchiveDocument: FileDocument {
    static let markdownType = UTType(filenameExtension: "md", conformingTo: .plainText) ?? .plainText
    static var readableContentTypes: [UTType] { [.json, markdownType] }

    let data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.data = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

enum ArchiveFileFeedback {
    case success(String)
    case error(String)

    var title: String {
        switch self {
        case .success(let title), .error(let title): title
        }
    }

    var icon: String {
        switch self {
        case .success: "checkmark.circle"
        case .error: "exclamationmark.triangle"
        }
    }

    static func saved(result: Result<URL, any Error>, title: String) -> Self? {
        switch result {
        case .success: .success(title)
        case .failure(let error) where (error as? CocoaError)?.code == .userCancelled: nil
        case .failure(let error): .error(error.localizedDescription)
        }
    }
}

struct JournalArchiveEntry: Identifiable {
    let day: Day
    let text: String

    var id: Day { day }

    var dateTitle: String {
        day.date.formatted(.dateTime.weekday(.wide).day().month(.wide).year().locale(Design.german))
    }

    @MainActor static func entries(in store: DaybookStore, through today: Day) -> [Self] {
        store.archiveDays.compactMap { day in
            guard day <= today else { return nil }
            let text = store.journal(on: day)
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            return Self(day: day, text: text)
        }
    }

    static func markdown(for entries: [Self]) -> Data {
        let sections = entries.sorted { $0.day < $1.day }.map { entry in
            "## \(Design.dateLabel(entry.day))\n\n\(entry.text)"
        }
        return Data((["# Daymark · Tagebuch"] + sections).joined(separator: "\n\n").appending("\n").utf8)
    }

    func excerpt(terms: [Substring]) -> String {
        let passage = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let match = terms.lazy.compactMap { term in
            passage.range(of: term, options: JournalArchiveQuery.textOptions, locale: Design.german)
        }.first
        let start = match.map { passage.index($0.lowerBound, offsetBy: -42, limitedBy: passage.startIndex) ?? passage.startIndex }
            ?? passage.startIndex
        let end = passage.index(start, offsetBy: 157, limitedBy: passage.endIndex) ?? passage.endIndex
        let prefix = start == passage.startIndex ? "" : "…"
        let suffix = end == passage.endIndex ? "" : "…"
        return prefix + passage[start..<end] + suffix
    }
}

struct JournalArchiveQuery {
    fileprivate static let textOptions: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]

    var text = ""
    var dates: ClosedRange<Day>?

    var terms: [Substring] { text.split(whereSeparator: \.isWhitespace) }
    var isActive: Bool { dates != nil || !terms.isEmpty }

    func filter(_ entries: [JournalArchiveEntry]) -> [JournalArchiveEntry] {
        let terms = terms
        return entries.filter { entry in
            if let dates, !dates.contains(entry.day) { return false }
            guard !terms.isEmpty else { return true }

            let date = entry.day.date
            let numeric = date.formatted(.dateTime.day(.twoDigits).month(.twoDigits).year().locale(Design.german))
            let compact = date.formatted(.dateTime.day().month().year().locale(Design.german))
            let iso = date.formatted(Date.ISO8601FormatStyle(timeZone: .autoupdatingCurrent).year().month().day().dateSeparator(.dash))
            let dateText = [entry.dateTitle, Design.shortDate(entry.day), numeric, compact, iso].joined(separator: " ")
            return terms.allSatisfy { term in
                entry.text.range(of: term, options: Self.textOptions, locale: Design.german) != nil
                    || dateText.range(of: term, options: Self.textOptions, locale: Design.german) != nil
            }
        }
    }
}

struct JournalArchiveTools: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var showsDates = false
    @State private var showsExporter = false
    @State private var document: ArchiveDocument?
    @State private var feedback: ArchiveFileFeedback?

    @Binding var query: JournalArchiveQuery
    let entries: [JournalArchiveEntry]
    let today: Day
    let onOpenJournal: (Day) -> Void

    private var palette: Palette { Palette(colorScheme) }

    var body: some View {
        let results = query.isActive ? query.filter(entries) : []

        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 10) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        searchField.frame(minWidth: 165)
                        controls(results: results)
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        searchField
                        controls(results: results)
                    }
                }

                if let dates = query.dates {
                    HStack {
                        Label("\(Design.dateLabel(dates.lowerBound)) – \(Design.dateLabel(dates.upperBound))", systemImage: "calendar")
                        Button("Zeitraum zurücksetzen", systemImage: "xmark.circle") { query.dates = nil }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.borderless)
                            .help("Zeitraum zurücksetzen")
                    }
                    .font(.subheadline)
                    .foregroundStyle(palette.muted)
                }

                if let feedback {
                    Label(feedback.title, systemImage: feedback.icon)
                        .font(.subheadline)
                        .foregroundStyle(palette.ink)
                }
            }
            .padding(16)
            .modifier(PanelSurface())

            if query.isActive {
                searchResults(results)
            }
        }
        .fileExporter(
            isPresented: $showsExporter,
            document: document,
            contentType: ArchiveDocument.markdownType,
            defaultFilename: "Daymark-Tagebuch.md"
        ) { result in
            document = nil
            feedback = ArchiveFileFeedback.saved(result: result, title: "Tagebuch als Markdown exportiert.")
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(palette.muted)
                .accessibilityHidden(true)
            TextField("Tagebuch nach Text oder Datum durchsuchen", text: $query.text)
                .textFieldStyle(.plain)
                .accessibilityLabel("Tagebuchsuche")
            if !query.text.isEmpty {
                Button("Suchtext löschen", systemImage: "xmark.circle.fill") { query.text = "" }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .foregroundStyle(palette.muted)
                    .help("Suchtext löschen")
            }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 34)
        .background(palette.canvas, in: RoundedRectangle(cornerRadius: 9))
        .overlay {
            RoundedRectangle(cornerRadius: 9).strokeBorder(palette.line)
                .allowsHitTesting(false)
        }
    }

    private func controls(results: [JournalArchiveEntry]) -> some View {
        HStack(spacing: 8) {
            Button { showsDates = true } label: {
                Label("Zeitraum", systemImage: query.dates != nil ? "calendar.badge.checkmark" : "calendar")
                    .padding(.horizontal, 11)
                    .frame(minHeight: 34)
            }
            .buttonStyle(TileButtonStyle())
            .disabled(entries.isEmpty)
            .accessibilityValue(query.dates != nil ? "Aktiv" : "Alle Tage")
            .popover(isPresented: $showsDates) {
                let earliest = entries.last?.day ?? today
                JournalArchiveDateFilter(selection: query.dates, limits: earliest...today) { dates in
                    query.dates = dates
                    showsDates = false
                }
            }

            Menu("Markdown exportieren", systemImage: "square.and.arrow.up") {
                Button("Gesamtes Tagebuch") { export(entries) }
                if query.isActive {
                    Button("Nur Treffer (\(results.count))") { export(results) }
                        .disabled(results.isEmpty)
                }
            }
            .disabled(entries.isEmpty)
            .fixedSize()
        }
    }

    private func searchResults(_ entries: [JournalArchiveEntry]) -> some View {
        let terms = query.terms
        return LazyVStack(alignment: .leading, spacing: 8) {
            Text(entries.count == 1 ? "1 Treffer" : "\(entries.count) Treffer")
                .font(Design.section)
                .foregroundStyle(palette.ink)
                .accessibilityAddTraits(.isHeader)
            if entries.isEmpty {
                Text("Für diese Suche gibt es keine Tagebucheinträge.")
                    .foregroundStyle(palette.muted)
                    .padding(17)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .modifier(PanelSurface())
            }
            ForEach(entries) { entry in
                Button { onOpenJournal(entry.day) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "book.closed")
                            .frame(width: 35, height: 35)
                            .background(palette.peach, in: RoundedRectangle(cornerRadius: 9))
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(entry.dateTitle)
                                .font(.body.weight(.semibold))
                            Text(entry.excerpt(terms: terms))
                                .foregroundStyle(palette.muted)
                                .lineLimit(2)
                        }
                        Spacer(minLength: 10)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .accessibilityHidden(true)
                    }
                    .padding(12)
                }
                .buttonStyle(TileButtonStyle())
                .accessibilityHint("Öffnet den Tagebucheintrag.")
            }
        }
    }

    private func export(_ entries: [JournalArchiveEntry]) {
        feedback = nil
        document = ArchiveDocument(data: JournalArchiveEntry.markdown(for: entries))
        showsExporter = true
    }
}

private struct JournalArchiveDateFilter: View {
    @State private var start: Date
    @State private var end: Date

    private let limits: ClosedRange<Day>
    private let onApply: (ClosedRange<Day>?) -> Void

    init(selection: ClosedRange<Day>?, limits: ClosedRange<Day>, onApply: @escaping (ClosedRange<Day>?) -> Void) {
        self.limits = limits
        self.onApply = onApply
        let start = min(max(selection?.lowerBound ?? limits.lowerBound, limits.lowerBound), limits.upperBound)
        let end = min(max(selection?.upperBound ?? limits.upperBound, limits.lowerBound), limits.upperBound)
        _start = State(initialValue: start.date)
        _end = State(initialValue: end.date)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DatePicker("Von", selection: $start, in: limits.lowerBound.date...end, displayedComponents: .date)
            DatePicker("Bis", selection: $end, in: start...limits.upperBound.date, displayedComponents: .date)
            HStack {
                Button("Alle Tage") { onApply(nil) }
                Spacer()
                Button("Übernehmen") { onApply(Day(start)...Day(end)) }
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(16)
        .frame(width: 295)
    }
}
