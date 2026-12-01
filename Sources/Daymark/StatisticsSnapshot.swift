import Foundation

enum StatisticsRange: Int, CaseIterable, Identifiable {
    case week = 7
    case month = 30
    case quarter = 90

    var id: Self { self }
    var title: String { "\(rawValue) Tage" }
}

struct StatisticsSnapshot {
    let days: [Day]
    let activeDays: Int
    let checkInDays: Int
    let journalDays: Int
    let habits: [HabitPeriodStatistics]
    let mood: [MoodSample]

    @MainActor
    init(store: DaybookStore, endingOn today: Day, range: StatisticsRange, question: MoodQuestion) {
        let periodDays = (0..<range.rawValue).map { today.adding(days: 1 - range.rawValue + $0) }
        days = periodDays
        let closedMondays = periodDays.filter { $0 == $0.monday && $0.adding(days: 6) < today }
        habits = store.habits.compactMap {
            HabitPeriodStatistics(habit: $0, days: periodDays, today: today, closedMondays: closedMondays, store: store)
        }

        var daysWithEntries = 0
        var checkedIn = 0
        var daysWritten = 0
        var samples: [MoodSample] = []
        var segment = 0

        for (index, day) in periodDays.enumerated() {
            let hasCheckIn = store.isCheckInComplete(on: day)
                || MoodQuestion.allCases.contains { store.mood(for: $0, on: day) != nil }
            let hasJournal = !store.journal(on: day).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            if hasCheckIn { checkedIn += 1 }
            if hasJournal { daysWritten += 1 }
            if hasCheckIn || hasJournal || !store.answeredHabits(on: day).isEmpty { daysWithEntries += 1 }

            if let rating = store.mood(for: question, on: day) {
                if samples.last?.index != index - 1 { segment += 1 }
                samples.append(MoodSample(index: index, day: day, rating: rating, segment: segment))
            }
        }

        activeDays = daysWithEntries
        checkInDays = checkedIn
        journalDays = daysWritten
        mood = samples
    }
}

struct MoodSample: Identifiable {
    let index: Int
    let day: Day
    let rating: Int
    let segment: Int

    var id: Day { day }
}

struct HabitPeriodStatistics: Identifiable {
    struct Answers {
        var yes = 0
        var no = 0
        var open = 0

        var answered: Int { yes + no }
        var total: Int { answered + open }

        mutating func record(_ answer: HabitAnswer?) {
            switch answer {
            case .yes: yes += 1
            case .no: no += 1
            case nil: open += 1
            }
        }
    }

    struct WeekProgress {
        let completed: Int
        let target: Int
    }

    let habit: Habit
    let answers: Answers
    let currentWeek: WeekProgress?
    let attainedWeeks: Int
    let weeksWithAnswers: Int

    var id: UUID { habit.id }

    @MainActor
    init?(habit: Habit, days: [Day], today: Day, closedMondays: [Day], store: DaybookStore) {
        self.habit = habit
        var totals = Answers()
        var answersByWeek: [Day: Answers] = [:]
        for day in days {
            let answer = store.answer(for: habit, on: day)
            // A response saved earlier on the archive date remains part of the history.
            let scheduled = habit.isScheduled(on: day) && !store.isRestDay(for: habit, on: day)
            guard answer != nil || scheduled else { continue }
            totals.record(answer)
            answersByWeek[day.monday, default: Answers()].record(answer)
        }
        guard totals.total > 0 else { return nil }
        answers = totals

        if habit.isActive(on: today), case .weekly(let target) = habit.schedule(on: today) {
            currentWeek = WeekProgress(completed: answersByWeek[today.monday]?.yes ?? 0, target: target)
        } else {
            currentWeek = nil
        }

        var attained = 0
        var recorded = 0
        for monday in closedMondays {
            guard habit.isActive(on: monday), habit.isActive(on: monday.adding(days: 6)),
                  case .weekly(let target) = habit.schedule(on: monday),
                  let week = answersByWeek[monday], week.answered > 0 else { continue }
            recorded += 1
            if week.yes >= target { attained += 1 }
        }
        attainedWeeks = attained
        weeksWithAnswers = recorded
    }
}
