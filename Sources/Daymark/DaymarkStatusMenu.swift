import AppKit
import SwiftUI

struct DaymarkTodayStatus {
    let day: Day
    let habitCount: Int
    let answeredHabitCount: Int
    let questionCount: Int
    let answeredQuestionCount: Int
    let hasJournal: Bool

    @MainActor
    init(store: DaybookStore, on day: Day) {
        let activeHabits = store.activeHabits(on: day)
        self.day = day
        habitCount = activeHabits.count
        answeredHabitCount = activeHabits.count { store.answer(for: $0, on: day) != nil }
        questionCount = MoodQuestion.allCases.count
        answeredQuestionCount = MoodQuestion.allCases.count { store.mood(for: $0, on: day) != nil }
        hasJournal = !store.journal(on: day).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var remaining: Int { habitCount - answeredHabitCount + questionCount - answeredQuestionCount }
    var menuTitle: String { remaining == 0 ? "Erfasst" : "\(remaining) offen" }
    var accessibleSummary: String {
        remaining == 0
            ? "Alle Fragen für heute beantwortet"
            : "\(remaining) Fragen für heute offen"
    }

    var habitSummary: String {
        habitCount == 0 ? "Keine eingerichtet" : "\(answeredHabitCount) von \(habitCount) beantwortet"
    }
}

struct DaymarkStatusMenu: View {
    @Environment(\.openWindow) private var openWindow

    let status: DaymarkTodayStatus
    let navigation: WorkspaceNavigation

    var body: some View {
        Button("Daymark öffnen", action: showWindow)

        Section("Heute · \(Design.dateLabel(status.day))") {
            shortcut(.daybook, title: "Gewohnheiten · \(status.habitSummary)", icon: "checklist")
            shortcut(
                .mood,
                title: "Check-in · \(status.answeredQuestionCount) von \(status.questionCount) beantwortet",
                icon: WorkspacePage.mood.icon
            )
            shortcut(
                .journal,
                title: status.hasJournal ? "Tagebuch · Eintrag vorhanden" : "Tagebuch · Noch kein Eintrag",
                icon: WorkspacePage.journal.icon
            )
        }

        Divider()

        Button("Daymark beenden") { NSApplication.shared.terminate(nil) }
    }

    private func shortcut(_ page: WorkspacePage, title: String, icon: String) -> some View {
        Button { open(page) } label: { Label(title, systemImage: icon) }
    }

    private func open(_ page: WorkspacePage) {
        navigation.jumpToToday(page: page)
        showWindow()
    }

    private func showWindow() {
        openWindow(id: WorkspaceNavigation.windowID)
        NSApplication.shared.activate()
    }
}
