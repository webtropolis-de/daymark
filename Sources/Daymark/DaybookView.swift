import SwiftUI

struct DaybookView: View {
    @Environment(\.colorScheme) private var colorScheme

    let store: DaybookStore
    let day: Day
    let today: Day
    let onSelectDay: (Day) -> Void
    let onEdit: (HabitFormRequest) -> Void
    let onNavigate: (WorkspacePage) -> Void

    private var palette: Palette { Palette(colorScheme) }
    private var week: [Day] { (0..<7).map { day.monday.adding(days: $0) } }

    var body: some View {
        let habits = store.activeHabits(on: day)
        let due = habits.filter { $0.isScheduled(on: day) && !store.isRestDay(for: $0, on: day) }
        let answered = due.count { store.answer(for: $0, on: day) != nil }
        let moodCount = MoodQuestion.allCases.count { store.mood(for: $0, on: day) != nil }
        let checkInComplete = store.isCheckInComplete(on: day)

        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 13) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Gewohnheiten")
                            .font(Design.section)
                            .foregroundStyle(palette.ink)
                            .accessibilityAddTraits(.isHeader)
                        if !due.isEmpty {
                            HStack(spacing: 8) {
                                Text("\(answered) von \(due.count) beantwortet")
                                    .font(.subheadline)
                                    .foregroundStyle(palette.muted)
                                ProgressView(value: Double(answered), total: Double(due.count))
                                    .frame(width: 50)
                                    .tint(palette.accent)
                                    .accessibilityHidden(true)
                            }
                        } else if !habits.isEmpty {
                            Text("Für diesen Tag ist nichts geplant.")
                                .font(.subheadline)
                                .foregroundStyle(palette.muted)
                        }
                    }
                    Spacer()
                    Button { onEdit(.new) } label: {
                        Label("Hinzufügen", systemImage: "plus")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .help("Neue Gewohnheit")
                }

                if habits.isEmpty {
                    emptyHabits
                } else {
                    habitTable(habits)
                }
            }

            HStack(spacing: 12) {
                shortcutCard(
                    page: .mood,
                    detail: checkInComplete ? "Abgeschlossen"
                        : moodCount == 0 ? "Stimmung und kurze Fragen" : "\(moodCount) von \(MoodQuestion.allCases.count) beantwortet"
                )
                shortcutCard(
                    page: .journal,
                    detail: store.journal(on: day).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? "Eintrag schreiben oder diktieren"
                        : "Eintrag vorhanden"
                )
            }
        }
    }

    private var emptyHabits: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                ForEach(week) { date in
                    weekDay(date, roomy: true)
                }
            }
            .padding(8)
            .background(palette.canvas, in: RoundedRectangle(cornerRadius: 13))
            .padding(14)

            HStack(alignment: .center, spacing: 11) {
                Image(systemName: "checklist")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(palette.accent)
                    .frame(width: 37, height: 37)
                    .background(palette.accentWash, in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(day == today ? "Deine erste Gewohnheit" : "Keine Gewohnheiten für diesen Tag")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(palette.ink)
                    if day == today {
                        Text("Womit möchtest du anfangen? Zum Beispiel Sport, Meditation oder gesund essen.")
                            .font(.system(size: 13))
                            .foregroundStyle(palette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(.horizontal, 17)
            .padding(.bottom, 17)
        }
        .modifier(PanelSurface())
    }

    private func habitTable(_ habits: [Habit]) -> some View {
        Grid(alignment: .leading, horizontalSpacing: 4, verticalSpacing: 0) {
            GridRow {
                Text("\(Design.shortDate(day.monday)) – \(Design.shortDate(day.monday.adding(days: 6)))")
                    .font(Design.metadata)
                    .foregroundStyle(palette.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 7)
                ForEach(week) { date in
                    weekDay(date)
                }
                Text("Erledigt?")
                    .font(Design.metadata)
                    .foregroundStyle(palette.muted)
                    .frame(width: 92)
                Color.clear.frame(width: 26, height: 1)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 10)

            ForEach(habits) { habit in
                Divider()
                    .overlay(palette.line)
                    .gridCellUnsizedAxes(.horizontal)
                    .opacity(habit.id == habits.first?.id ? 0 : 1)
                GridRow {
                    habitSummary(habit)
                    ForEach(week) { date in
                        weekMark(habit, date: date)
                    }
                    responses(habit)
                    habitMenu(habit)
                }
                .padding(.vertical, 12)
            }
        }
        .background(alignment: .top) {
            RoundedRectangle(cornerRadius: 12)
                .fill(palette.canvas)
                .frame(height: 59)
        }
        .padding(10)
        .modifier(PanelSurface())
    }

    private func weekDay(_ date: Day, roomy: Bool = false) -> some View {
        let selected = date == day
        let future = date > today

        return Button {
            onSelectDay(date)
        } label: {
            VStack(spacing: 3) {
                Text(date.date.formatted(.dateTime.weekday(.short).locale(Design.german)))
                    .font(.system(size: 10, weight: .semibold))
                Text(date.date.formatted(.dateTime.day().locale(Design.german)))
                    .font(.system(size: 13, weight: .semibold, design: .rounded).monospacedDigit())
            }
            .foregroundStyle(selected ? palette.onAccent : palette.muted)
            .frame(width: roomy ? nil : 29)
            .frame(maxWidth: roomy ? .infinity : nil, minHeight: 39)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: 8).fill(palette.accent)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(future)
        .accessibilityLabel(Design.dateLabel(date))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(Design.dateLabel(date))
    }

    private func habitSummary(_ habit: Habit) -> some View {
        let schedule = habit.schedule(on: day)
        let stats = store.stats(for: habit, through: day)
        let frequency = switch schedule {
        case .daily, .weekdays: schedule.title
        case .weekly: "\(stats.weekCompleted)/\(stats.weekTarget) diese Woche"
        }

        return VStack(alignment: .leading, spacing: 4) {
            Text(habit.name)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text("\(frequency) · \(stats.streak) \(stats.streakUnit) in Folge")
                .font(.system(size: 12))
                .foregroundStyle(palette.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 7)
        .padding(.trailing, 6)
        .help("Beste Serie: \(stats.bestStreak) \(stats.bestStreakUnit) · \(stats.totalCompleted) Erledigungen insgesamt")
        .accessibilityElement(children: .combine)
    }

    private func weekMark(_ habit: Habit, date: Day) -> some View {
        let answer = store.answer(for: habit, on: date)
        let scheduled = habit.isScheduled(on: date)
        let rest = habit.isActive(on: date) && store.isRestDay(for: habit, on: date)
        let available = answer != nil || rest || (scheduled && date <= today)
        let systemImage = switch answer {
        case .yes: "checkmark"
        case .no: "minus"
        case nil where rest: "moon.zzz"
        case nil where scheduled: date <= today ? "circle" : "circle.dashed"
        case nil: "line.diagonal"
        }
        let label = switch answer {
        case .yes: "Ja"
        case .no: "Nein"
        case nil where rest: "Ruhetag"
        case nil where scheduled: date <= today ? "Offen" : "Geplant"
        case nil: habit.isActive(on: date) ? "Nicht geplant" : "Nicht verfügbar"
        }

        return Image(systemName: systemImage)
            .font(.system(size: answer == nil && !rest ? 8 : 10, weight: .semibold))
            .foregroundStyle(answer == .yes ? palette.accent : palette.muted)
            .frame(width: 24, height: 24)
            .background {
                if answer == .yes || rest || date == day {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(rest ? palette.lilac : answer == .yes ? palette.accentWash : palette.canvas)
                }
            }
            .opacity(available ? 1 : 0.52)
            .frame(width: 29)
            .accessibilityLabel("\(habit.name), \(Design.dateLabel(date)), \(label)")
            .help("\(Design.shortDate(date)) · \(label)")
    }

    @ViewBuilder
    private func responses(_ habit: Habit) -> some View {
        let current = store.answer(for: habit, on: day)
        let rest = store.isRestDay(for: habit, on: day)
        if current == nil && (rest || !habit.isScheduled(on: day)) {
            Text(rest ? "Ruhetag" : "Nicht geplant")
                .font(.caption.weight(.medium))
                .foregroundStyle(palette.muted)
                .frame(width: 92, height: 28)
                .background(rest ? palette.lilac : .clear, in: RoundedRectangle(cornerRadius: 8))
                .accessibilityLabel("\(habit.name): \(rest ? "Ruhetag" : "Nicht geplant")")
        } else {
            HStack(spacing: 4) {
                responseButton("Ja", answer: .yes, habit: habit, current: current)
                responseButton("Nein", answer: .no, habit: habit, current: current)
            }
            .frame(width: 92)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("\(habit.name) erledigt?")
        }
    }

    private func responseButton(_ label: String, answer: HabitAnswer, habit: Habit, current: HabitAnswer?) -> some View {
        let selected = current == answer

        return Button {
            store.setAnswer(selected ? nil : answer, for: habit, on: day)
        } label: {
            Text(label)
                .font(.system(size: 12, weight: .medium))
                .frame(maxWidth: .infinity, minHeight: 28)
        }
        .buttonStyle(AnswerButtonStyle(selected: selected, answer: answer))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityHint(selected ? "Antwort zurücksetzen" : "Antwort eintragen")
        .help(selected ? "Antwort zurücksetzen" : "\(label) eintragen")
    }

    private func habitMenu(_ habit: Habit) -> some View {
        let rest = store.isRestDay(for: habit, on: day)
        return Menu {
            Button("Bearbeiten") { onEdit(.edit(habit)) }
            if rest || (habit.isScheduled(on: day) && store.answer(for: habit, on: day) == nil) {
                Button(rest ? "Ruhetag aufheben" : "Als Ruhetag markieren") {
                    store.setRestDay(!rest, for: habit, on: day)
                }
            }
        } label: {
            Image(systemName: "ellipsis")
                .frame(width: 24, height: 24)
        }
        .menuIndicator(.hidden)
        .menuStyle(.borderlessButton)
        .frame(width: 26)
        .accessibilityLabel("Optionen für \(habit.name)")
        .help("Optionen für \(habit.name)")
        .disabled(habit.archivedOn != nil)
    }

    private func shortcutCard(page: WorkspacePage, detail: String) -> some View {
        Button {
            onNavigate(page)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: page.icon)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(palette.ink)
                    .frame(width: 42, height: 42)
                    .background(palette.surface.opacity(0.73), in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(page.rawValue)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                    Text(detail)
                        .font(.system(size: 13))
                        .foregroundStyle(palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "arrow.right")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(palette.muted)
                    .accessibilityHidden(true)
            }
            .padding(14)
        }
        .buttonStyle(ShortcutButtonStyle(tone: page == .mood ? palette.lilac : palette.peach, palette: palette))
    }
}

private struct ShortcutButtonStyle: ButtonStyle {
    @Environment(\.isFocused) private var isFocused
    @State private var hovering = false

    let tone: Color
    let palette: Palette

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18)

        configuration.label
            .foregroundStyle(palette.ink)
            .background(tone, in: shape)
            .overlay {
                shape.strokeBorder(palette.accent.opacity(isFocused ? 1 : (hovering ? 0.30 : 0)), lineWidth: isFocused ? 2 : 1)
                    .allowsHitTesting(false)
            }
            .contentShape(shape)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .onHover { hovering = $0 }
    }
}

private struct AnswerButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isFocused) private var isFocused
    @State private var hovering = false

    let selected: Bool
    let answer: HabitAnswer

    func makeBody(configuration: Configuration) -> some View {
        let palette = Palette(colorScheme)
        let fill = selected ? (answer == .yes ? palette.accent : palette.hero) : (hovering ? palette.canvas : palette.surface)
        let text = selected && answer == .yes ? palette.onAccent : palette.ink
        let shape = RoundedRectangle(cornerRadius: 8)

        configuration.label
            .foregroundStyle(text)
            .background(fill, in: shape)
            .overlay {
                shape.strokeBorder(isFocused ? text : (selected ? palette.accent : palette.line), lineWidth: isFocused ? 2 : 1)
                    .allowsHitTesting(false)
            }
            .contentShape(shape)
            .opacity(configuration.isPressed ? 0.75 : 1)
            .onHover { hovering = $0 }
    }
}
