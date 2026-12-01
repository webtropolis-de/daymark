import AppKit
import SwiftUI

struct DaymarkTodayStatus {
    let day: Day
    let habitCount: Int
    let answeredHabitCount: Int
    let questionCount: Int
    let answeredQuestionCount: Int
    let moodRating: Int?
    let checkInComplete: Bool
    let hasJournal: Bool

    @MainActor
    init(store: DaybookStore, on day: Day) {
        let activeHabits = store.activeHabits(on: day).filter {
            $0.isScheduled(on: day) && !store.isRestDay(for: $0, on: day)
        }
        self.day = day
        habitCount = activeHabits.count
        answeredHabitCount = activeHabits.count { store.answer(for: $0, on: day) != nil }
        questionCount = MoodQuestion.allCases.count
        answeredQuestionCount = MoodQuestion.allCases.count { store.mood(for: $0, on: day) != nil }
        moodRating = store.mood(for: .feelings, on: day)
        checkInComplete = store.isCheckInComplete(on: day)
        hasJournal = !store.journal(on: day).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var remaining: Int { habitCount - answeredHabitCount + (checkInComplete ? 0 : 1) }
    var menuTitle: String { remaining == 0 ? "Erfasst" : "\(remaining) offen" }
    var accessibleSummary: String {
        remaining == 0
            ? "Heute alles abgeschlossen"
            : remaining == 1 ? "Noch ein Eintrag für heute offen" : "Noch \(remaining) Einträge für heute offen"
    }

    var habitSummary: String {
        habitCount == 0 ? "Keine eingerichtet" : "\(answeredHabitCount) von \(habitCount) beantwortet"
    }
}

struct DaymarkStatusMenu: View {
    @Environment(\.openWindow) private var openWindow

    let status: DaymarkTodayStatus
    let navigation: WorkspaceNavigation
    let store: DaybookStore

    var body: some View {
        Button("Daymark öffnen", action: showWindow)

        Section("Heute · \(Design.dateLabel(status.day))") {
            shortcut(.daybook, title: "Gewohnheiten · \(status.habitSummary)", icon: "checklist")
            shortcut(
                .journal,
                title: status.hasJournal ? "Tagebuch · Eintrag vorhanden" : "Tagebuch · Noch kein Eintrag",
                icon: WorkspacePage.journal.icon
            )
        }

        Section(status.checkInComplete ? "Check-in abgeschlossen" : "Kurzer Check-in") {
            Menu {
                ForEach(1...6, id: \.self) { rating in
                    Button {
                        store.setMood(rating, for: .feelings, on: status.day)
                    } label: {
                        if rating == status.moodRating {
                            Label(ratingTitle(rating), systemImage: "checkmark")
                        } else {
                            Text(ratingTitle(rating))
                        }
                    }
                }
                if status.moodRating != nil {
                    Divider()
                    Button("Stimmung entfernen") {
                        store.setMood(nil, for: .feelings, on: status.day)
                    }
                }
            } label: {
                Label(moodTitle, systemImage: WorkspacePage.mood.icon)
            }

            Button(status.checkInComplete ? "Check-in wieder öffnen" : "Für heute fertig") {
                store.setCheckInComplete(!status.checkInComplete, on: status.day)
            }

            shortcut(
                .mood,
                title: "Alle Fragen · \(status.answeredQuestionCount) von \(status.questionCount)",
                icon: "list.bullet"
            )
        }

        Divider()

        Button("Daymark beenden") { NSApplication.shared.terminate(nil) }
    }

    private var moodTitle: String {
        status.moodRating.map { "Stimmung · \($0) von 6" } ?? "Stimmung wählen"
    }

    private func ratingTitle(_ rating: Int) -> String {
        switch rating {
        case 1: "1 · \(MoodQuestion.feelings.lowLabel)"
        case 6: "6 · \(MoodQuestion.feelings.highLabel)"
        default: "\(rating) von 6"
        }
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
