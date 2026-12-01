import SwiftUI

struct HistoryView: View {
    let store: DaybookStore
    let today: Day
    let onOpenDay: (Day) -> Void
    let onOpenJournal: (Day) -> Void

    @State private var selectedDay: Day?
    @State private var monthAnchor: Day?
    @State private var journalQuery = JournalArchiveQuery()
    @Environment(\.colorScheme) private var colorScheme

    private var palette: Palette { Palette(colorScheme) }
    private var day: Day { min(selectedDay ?? today, today) }

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2
        return calendar
    }

    private var monthStart: Date {
        let date = (monthAnchor ?? today).date
        return calendar.dateInterval(of: .month, for: date)?.start ?? date
    }

    private var isCurrentMonth: Bool {
        calendar.isDate(monthStart, equalTo: today.date, toGranularity: .month)
    }

    var body: some View {
        let recorded = store.archiveDays.filter { $0 <= today }
        let recordedSet = Set(recorded)

        VStack(alignment: .leading, spacing: 24) {
            JournalArchiveTools(
                query: $journalQuery,
                entries: JournalArchiveEntry.entries(in: store, through: today),
                today: today,
                onOpenJournal: onOpenJournal
            )

            if !journalQuery.isActive {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 18) {
                        monthGrid(recorded: recordedSet)
                            .frame(minWidth: 345, idealWidth: 376, maxWidth: 440)
                        daySummary
                            .frame(minWidth: 250, idealWidth: 270, maxWidth: .infinity, alignment: .leading)
                    }

                    VStack(alignment: .leading, spacing: 18) {
                        monthGrid(recorded: recordedSet)
                        daySummary
                    }
                }

                if !recorded.isEmpty {
                    recentDays(recorded.prefix(5))
                }
            }
        }
    }

    private func monthGrid(recorded: Set<Day>) -> some View {
        let columns = Array(repeating: GridItem(.flexible(minimum: 28), spacing: 4), count: 7)
        let weekdays = ["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"]
        let days = calendarDays()

        return VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 6) {
                Text(monthStart.formatted(.dateTime.month(.wide).year().locale(Design.german)))
                    .font(Design.section)
                    .foregroundStyle(palette.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 4)
                Button {
                    selectedDay = nil
                    monthAnchor = nil
                } label: {
                    Text("Heute").padding(.horizontal, 10).frame(height: 29)
                }
                .disabled(isCurrentMonth && today == day)
                .help("Zum heutigen Datum")

                monthButton(-1)
                monthButton(1)
                    .disabled(isCurrentMonth)
            }
            .buttonStyle(TileButtonStyle())

            LazyVGrid(columns: columns, spacing: 5) {
                ForEach(weekdays, id: \.self) { weekday in
                    Text(weekday)
                        .font(Design.metadata)
                        .foregroundStyle(palette.muted)
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, 4)
                        .accessibilityHidden(true)
                }

                ForEach(days, id: \.self) { date in
                    calendarCell(date, recorded: recorded.contains(date))
                }
            }

            if days.contains(where: {
                calendar.isDate($0.date, equalTo: monthStart, toGranularity: .month) && recorded.contains($0)
            }) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(palette.accent)
                        .frame(width: 5, height: 5)
                        .accessibilityHidden(true)
                    Text("Tage mit Einträgen")
                        .font(.caption)
                        .foregroundStyle(palette.muted)
                }
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity)
        .modifier(PanelSurface())
    }

    private func monthButton(_ offset: Int) -> some View {
        let previous = offset < 0
        let label = previous ? "Vorheriger Monat" : "Nächster Monat"
        return Button {
            guard let date = calendar.date(byAdding: .month, value: offset, to: monthStart) else { return }
            let firstDay = Day(date)
            guard firstDay <= today else { return }
            monthAnchor = firstDay
            selectedDay = firstDay
        } label: {
            Image(systemName: previous ? "chevron.left" : "chevron.right")
                .font(.caption.weight(.semibold))
                .frame(width: 29, height: 29)
        }
        .accessibilityLabel(label)
        .help(label)
    }

    private func calendarDays() -> [Day] {
        let first = Day(monthStart)
        let leading = (calendar.component(.weekday, from: monthStart) - calendar.firstWeekday + 7) % 7
        let days = calendar.range(of: .day, in: .month, for: monthStart)?.count ?? 0
        let trailing = (7 - (leading + days) % 7) % 7
        return (-leading..<(days + trailing)).map { first.adding(days: $0) }
    }

    @ViewBuilder
    private func calendarCell(_ date: Day, recorded: Bool) -> some View {
        if calendar.isDate(date.date, equalTo: monthStart, toGranularity: .month) {
            let selected = date == day
            let future = date > today

            Button {
                selectedDay = date
            } label: {
                VStack(spacing: 2) {
                    Text("\(calendar.component(.day, from: date.date))")
                        .font(.system(.body, design: .rounded, weight: selected || date == today ? .semibold : .regular))
                        .monospacedDigit()
                    Circle()
                        .fill(recorded ? (selected ? palette.onAccent : palette.accent) : .clear)
                        .frame(width: 5, height: 5)
                        .accessibilityHidden(true)
                }
                .frame(minWidth: 28, maxWidth: .infinity, minHeight: 37)
            }
            .buttonStyle(DayCellStyle(palette: palette, selected: selected, isToday: date == today, isFuture: future))
            .disabled(future)
            .accessibilityLabel(fullDate(date))
            .accessibilityValue(recorded ? "Einträge vorhanden" : "Keine Einträge")
            .accessibilityAddTraits(selected ? .isSelected : [])
        } else {
            Color.clear
                .frame(height: 37)
                .accessibilityHidden(true)
        }
    }

    private var daySummary: some View {
        let answered = store.answeredHabits(on: day)
        let completed = answered.count { store.answer(for: $0, on: day) == .yes }
        let moodCount = MoodQuestion.allCases.count { store.mood(for: $0, on: day) != nil }
        let checkInComplete = store.isCheckInComplete(on: day)
        let journal = store.journal(on: day).trimmingCharacters(in: .whitespacesAndNewlines)

        return VStack(alignment: .leading, spacing: 16) {
            Text(day == today ? "Heute" : fullDate(day))
                .font(Design.section)
                .foregroundStyle(palette.ink)
                .accessibilityAddTraits(.isHeader)

            if answered.isEmpty && moodCount == 0 && !checkInComplete && journal.isEmpty {
                HStack(spacing: 11) {
                    summaryIcon("calendar", tone: palette.butter)
                    Text("Für diesen Tag gibt es noch keine Einträge.")
                        .font(.subheadline)
                        .foregroundStyle(palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                if !answered.isEmpty {
                    DisclosureGroup {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(answered) { habit in
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text(habit.name)
                                    Spacer(minLength: 0)
                                    Text(store.answer(for: habit, on: day) == .yes ? "Ja" : "Nein")
                                        .foregroundStyle(palette.muted)
                                }
                                .font(.subheadline)
                                .foregroundStyle(palette.ink)
                                .accessibilityElement(children: .combine)
                            }
                        }
                        .padding(.top, 6)
                    } label: {
                        summaryRow("Gewohnheiten", icon: "checkmark.circle", tone: palette.accentWash, detail: "\(completed) erledigt · \(answered.count) beantwortet")
                    }
                }
                if moodCount > 0 || checkInComplete {
                    let completion = checkInComplete ? "Abgeschlossen" : "\(moodCount) von \(MoodQuestion.allCases.count) beantwortet"
                    let feeling = store.mood(for: .feelings, on: day).map { "Stimmung \($0) von 6" }
                    summaryRow("Check-in", icon: "face.smiling", tone: palette.lilac, detail: [feeling, completion].compactMap { $0 }.joined(separator: "\n"))
                }
                if !journal.isEmpty {
                    let excerpt = String(journal.prefix(180)) + (journal.count > 180 ? "…" : "")
                    summaryRow("Tagebuch", icon: "book.closed", tone: palette.peach, detail: excerpt)
                }
            }

            Button {
                onOpenDay(day)
            } label: {
                Label("Tagesblatt öffnen", systemImage: "arrow.right")
                    .frame(minHeight: 35)
                    .padding(.horizontal, 12)
            }
            .buttonStyle(TileButtonStyle())
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(PanelSurface())
    }

    private func summaryRow(_ title: String, icon: String, tone: Color, detail: String) -> some View {
        HStack(alignment: .top, spacing: 11) {
            summaryIcon(icon, tone: tone)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.ink)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(palette.muted)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func summaryIcon(_ icon: String, tone: Color) -> some View {
        Image(systemName: icon)
            .font(.system(.body, weight: .semibold))
            .foregroundStyle(palette.ink)
            .frame(width: 33, height: 33)
            .background(tone, in: RoundedRectangle(cornerRadius: 10))
            .accessibilityHidden(true)
    }

    private func recentDays(_ recorded: ArraySlice<Day>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Letzte Einträge")
                .font(Design.section)
                .foregroundStyle(palette.ink)
                .accessibilityAddTraits(.isHeader)

            ForEach(recorded, id: \.self) { date in
                Button {
                    selectedDay = date
                    monthAnchor = date
                    onOpenDay(date)
                } label: {
                    HStack(spacing: 11) {
                        summaryIcon("calendar.day.timeline.left", tone: palette.accentWash)
                        Text(fullDate(date))
                            .font(.body)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.muted)
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, 13)
                    .frame(minHeight: 48)
                }
                .buttonStyle(TileButtonStyle())
            }
        }
    }

    private func fullDate(_ day: Day) -> String {
        day.date.formatted(.dateTime.weekday(.wide).day().month(.wide).year().locale(Design.german))
    }
}

private struct DayCellStyle: ButtonStyle {
    let palette: Palette
    let selected: Bool
    let isToday: Bool
    let isFuture: Bool

    @Environment(\.isFocused) private var isFocused
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        let highlighted = (hovering && !isFuture) || configuration.isPressed
        let outlined = isFocused || isToday
        let outline = isFocused && selected ? palette.onAccent : palette.accent
        let shape = RoundedRectangle(cornerRadius: 9)

        configuration.label
            .foregroundStyle(selected ? palette.onAccent : palette.ink)
            .background(selected ? palette.accent : highlighted ? palette.accentWash : .clear, in: shape)
            .overlay {
                shape
                    .strokeBorder(outlined ? outline : .clear, lineWidth: isFocused ? 2 : 1)
                    .allowsHitTesting(false)
            }
            .opacity(isFuture ? 0.42 : 1)
            .contentShape(shape)
            .onHover { hovering = $0 }
    }
}
