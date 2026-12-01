import SwiftUI

struct WeekReviewView: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var displayedMonday: Day?
    @State private var planningDay: Day?

    let store: DaybookStore
    let today: Day
    let avatarSeed: Int
    let onOpenDay: (Day) -> Void

    private var palette: Palette { Palette(colorScheme) }
    private var nextMonday: Day { today.monday.adding(days: 7) }
    private var monday: Day { min(displayedMonday ?? today.monday, nextMonday) }
    private var weekDays: [Day] { (0..<7).map { monday.adding(days: $0) } }
    private var isUpcoming: Bool { monday > today.monday }

    private var weekTitle: String {
        if monday == today.monday { return "Diese Woche" }
        if isUpcoming { return "Nächste Woche" }
        return "Woche vom \(Design.shortDate(monday))"
    }

    var body: some View {
        let week = weekDays
        let days = week.map { ReviewDaySummary(store: store, day: $0) }
        let goals = store.habits.compactMap { WeekHabitGoal(habit: $0, week: week, today: today, store: store) }
        let achieved = goals.count(where: \.achieved)
        let checkIns = days.count(where: \.hasCheckIn)
        let journalEntries = days.count(where: \.hasJournal)

        VStack(alignment: .leading, spacing: 19) {
            VStack(alignment: .leading, spacing: 15) {
                weekHeader
                HStack(spacing: 6) {
                    ForEach(days) { summary in
                        dayLink(summary)
                    }
                }
                if isUpcoming {
                    Text("Wähle einen Tag, um Ruhetage zu planen.")
                        .font(.subheadline)
                        .foregroundStyle(palette.muted)
                } else {
                    HStack(spacing: 8) {
                        metric(achieved, achieved == 1 ? "Ziel erreicht" : "Ziele erreicht", tone: palette.accentWash)
                        metric(checkIns, checkIns == 1 ? "Check-in" : "Check-ins", tone: palette.lilac)
                        metric(journalEntries, journalEntries == 1 ? "Tagebucheintrag" : "Tagebucheinträge", tone: palette.peach)
                    }
                }
            }
            .padding(17)
            .modifier(PanelSurface())

            goalList(goals)
            outlook
        }
        .sheet(item: $planningDay) { day in
            RestDayPlanner(store: store, day: day)
        }
    }

    private var weekHeader: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(weekTitle)
                    .font(Design.section)
                    .foregroundStyle(palette.ink)
                    .accessibilityAddTraits(.isHeader)
                Text("\(Design.shortDate(monday)) – \(Design.dateLabel(monday.adding(days: 6)))")
                    .font(Design.metadata)
                    .foregroundStyle(palette.muted)
            }
            Spacer(minLength: 0)
            HStack(spacing: 5) {
                arrow("chevron.left", label: "Vorherige Woche") {
                    displayedMonday = monday.adding(days: -7)
                }
                Button { displayedMonday = nil } label: {
                    Text("Heute").padding(.horizontal, 10).frame(height: 31)
                }
                .disabled(monday == today.monday)
                .help("Zur aktuellen Woche")
                arrow("chevron.right", label: "Nächste Woche") {
                    let next = monday.adding(days: 7)
                    displayedMonday = next == today.monday ? nil : next
                }
                .disabled(monday == nextMonday)
            }
            .buttonStyle(TileButtonStyle())
        }
    }

    private func arrow(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).frame(width: 31, height: 31)
        }
        .accessibilityLabel(label)
        .help(label)
    }

    private func dayLink(_ summary: ReviewDaySummary) -> some View {
        let day = summary.day
        let actionLabel = day > today ? "Ruhetage planen" : "Tagesblatt öffnen"

        return Button {
            if day > today {
                planningDay = day
            } else {
                onOpenDay(day)
            }
        } label: {
            VStack(spacing: 5) {
                Text(day.weekday.shortTitle)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(palette.muted)
                Text(day.date.formatted(.dateTime.day().locale(Design.german)))
                    .font(.system(size: 17, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(day == today ? palette.onAccent : palette.ink)
                    .frame(width: 27, height: 25)
                    .background(day == today ? palette.accent : .clear, in: RoundedRectangle(cornerRadius: 6))
                Image(systemName: summary.icon(isFuture: day > today))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(summary.hasEntry ? palette.accent : palette.muted)
                    .frame(height: 14)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
        }
        .buttonStyle(TileButtonStyle())
        .accessibilityLabel("\(day.weekday.title), \(Design.dateLabel(day))")
        .accessibilityValue(summary.accessibleState)
        .accessibilityHint(actionLabel)
        .help(actionLabel)
    }

    private func metric(_ value: Int, _ title: String, tone: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(value)")
                .font(.system(size: 23, weight: .semibold, design: .rounded).monospacedDigit())
            Text(title)
                .font(.subheadline)
                .foregroundStyle(palette.muted)
        }
        .foregroundStyle(palette.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(11)
        .background(tone, in: RoundedRectangle(cornerRadius: 11))
        .accessibilityElement(children: .combine)
    }

    private func goalList(_ goals: [WeekHabitGoal]) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            Text(isUpcoming ? "Geplante Gewohnheiten" : "Gewohnheiten")
                .font(Design.section)
                .foregroundStyle(palette.ink)
                .accessibilityAddTraits(.isHeader)

            if goals.isEmpty {
                Text("In dieser Woche sind keine Gewohnheiten eingetragen.")
                    .foregroundStyle(palette.muted)
            } else {
                ForEach(goals) { goal in
                    goalRow(goal)
                    if goal.id != goals.last?.id { Divider() }
                }
            }
        }
        .padding(17)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(PanelSurface())
    }

    private func goalRow(_ goal: WeekHabitGoal) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(goal.name)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(palette.ink)
                Spacer(minLength: 0)
                if goal.target > 0 {
                    Text("\(goal.completed) von \(goal.target)")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(goal.achieved ? palette.accent : palette.ink)
                    if goal.achieved {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(palette.accent)
                            .accessibilityLabel("Ziel erreicht")
                    }
                }
            }

            if goal.target > 0 {
                ProgressView(value: Double(min(goal.completed, goal.target)), total: Double(goal.target))
                    .tint(palette.accent)
                    .accessibilityHidden(true)
            }

            if !goal.details.isEmpty {
                Text(goal.details)
                    .font(.caption)
                    .foregroundStyle(palette.muted)
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var outlook: some View {
        let lastOutlook = store.weekOutlook(on: monday.adding(days: -7))
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if !isUpcoming || !lastOutlook.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                if !lastOutlook.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(isUpcoming ? "Dein Vorsatz für nächste Woche" : "Dein Vorsatz für diese Woche")
                            .font(Design.metadata)
                            .foregroundStyle(palette.accent)
                        Text(lastOutlook)
                            .foregroundStyle(palette.ink)
                            .lineLimit(4)
                            .textSelection(.enabled)
                    }
                    .padding(.bottom, isUpcoming ? 0 : 4)
                }

                if !isUpcoming {
                    HStack(spacing: 9) {
                        if avatarSeed != 0 {
                            DaymarkAvatar(seed: avatarSeed)
                                .frame(width: 28, height: 28)
                                .accessibilityHidden(true)
                        }
                        Text("Ausblick auf nächste Woche")
                            .font(Design.section)
                            .foregroundStyle(palette.ink)
                            .accessibilityAddTraits(.isHeader)
                    }

                    TextField("Was möchtest du nächste Woche beibehalten?", text: outlookBinding, axis: .vertical)
                        .textFieldStyle(.plain)
                        .font(.body)
                        .foregroundStyle(palette.ink)
                        .lineLimit(2...5)
                        .padding(11)
                        .background(palette.surface, in: RoundedRectangle(cornerRadius: 9))
                        .accessibilityLabel("Notiz für nächste Woche")
                        .id(monday)
                }
            }
            .padding(17)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.hero, in: RoundedRectangle(cornerRadius: 20))
        }
    }

    private var outlookBinding: Binding<String> {
        let week = monday
        return Binding {
            store.weekOutlook(on: week)
        } set: { text in
            store.setWeekOutlook(text, on: week)
        }
    }
}

private struct ReviewDaySummary: Identifiable {
    let day: Day
    let hasCheckIn: Bool
    let hasJournal: Bool
    let answeredHabits: Int
    let restDays: Int

    var id: Day { day }
    var hasEntry: Bool { hasCheckIn || hasJournal || answeredHabits > 0 }

    @MainActor
    init(store: DaybookStore, day: Day) {
        self.day = day
        hasCheckIn = store.isCheckInComplete(on: day) || MoodQuestion.allCases.contains { store.mood(for: $0, on: day) != nil }
        hasJournal = !store.journal(on: day).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        answeredHabits = store.answeredHabits(on: day).count
        restDays = store.activeHabits(on: day).count { store.isRestDay(for: $0, on: day) }
    }

    var accessibleState: String {
        var summary: [String] = []
        if hasCheckIn { summary.append("Check-in") }
        if hasJournal { summary.append("Tagebucheintrag") }
        if answeredHabits > 0 {
            summary.append(answeredHabits == 1 ? "1 beantwortete Gewohnheit" : "\(answeredHabits) beantwortete Gewohnheiten")
        }
        if restDays > 0 {
            summary.append(restDays == 1 ? "1 Gewohnheit mit Ruhetag" : "\(restDays) Gewohnheiten mit Ruhetag")
        }
        return summary.isEmpty ? "Keine Einträge" : summary.joined(separator: ", ")
    }

    func icon(isFuture: Bool) -> String {
        if hasEntry { return "circle.fill" }
        if restDays > 0 { return "moon.zzz" }
        return isFuture ? "calendar.badge.plus" : "circle"
    }
}

private struct WeekHabitGoal: Identifiable {
    let id: UUID
    let name: String
    let completed: Int
    let target: Int
    let details: String

    var achieved: Bool { target > 0 && completed >= target }

    @MainActor
    init?(habit: Habit, week: [Day], today: Day, store: DaybookStore) {
        guard let monday = week.first else { return nil }
        var expectedDays = 0
        var completed = 0
        var declined = 0
        var open = 0
        var upcoming = 0
        var rest = 0

        for day in week {
            let answer = store.answer(for: habit, on: day)
            if habit.isActive(on: day), store.isRestDay(for: habit, on: day), answer == nil {
                rest += 1
                continue
            }
            guard answer != nil || habit.isScheduled(on: day) else { continue }
            expectedDays += 1
            switch answer {
            case .yes: completed += 1
            case .no: declined += 1
            case nil where day > today: upcoming += 1
            case nil: open += 1
            }
        }

        guard expectedDays > 0 || rest > 0 else { return nil }
        let schedule = habit.schedule(on: monday)
        id = habit.id
        name = habit.name
        self.completed = completed
        target = schedule.isWeeklyGoal ? schedule.target : expectedDays

        var context: [String] = []
        if declined > 0 { context.append("\(declined)× Nein") }
        if open > 0 { context.append("\(open) offen") }
        if upcoming > 0 {
            let label = upcoming == 1 ? "1 möglicher Tag" : "\(upcoming) mögliche Tage"
            context.append(schedule.isWeeklyGoal ? label : "\(upcoming) geplant")
        }
        if rest > 0 { context.append(rest == 1 ? "1 Ruhetag" : "\(rest) Ruhetage") }
        details = context.joined(separator: " · ")
    }
}

private struct RestDayPlanner: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    let store: DaybookStore
    let day: Day

    var body: some View {
        let palette = Palette(colorScheme)
        let habits = store.activeHabits(on: day).filter {
            $0.isScheduled(on: day) || store.isRestDay(for: $0, on: day)
        }

        VStack(alignment: .leading, spacing: 12) {
            Text("Ruhetage planen")
                .font(Design.section)
                .foregroundStyle(palette.ink)
                .accessibilityAddTraits(.isHeader)
            Text("\(day.weekday.title), \(Design.dateLabel(day))")
                .font(Design.metadata)
                .foregroundStyle(palette.muted)
            if habits.isEmpty {
                Text("An diesem Tag sind keine Gewohnheiten geplant.")
                    .foregroundStyle(palette.muted)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(habits) { habit in
                            Toggle(habit.name, isOn: Binding {
                                store.isRestDay(for: habit, on: day)
                            } set: { isRest in
                                store.setRestDay(isRest, for: habit, on: day)
                            })
                            .accessibilityLabel("Ruhetag für \(habit.name)")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(minHeight: 43, idealHeight: min(250, CGFloat(habits.count * 30 + 13)), maxHeight: 250)
            }
            HStack {
                Spacer()
                Button("Fertig") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 420)
    }
}
