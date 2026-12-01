import Foundation
import Observation

@MainActor
@Observable
final class DaybookStore {
    private struct Entry: Codable {
        var answers: [UUID: HabitAnswer] = [:]
        var moods: [MoodQuestion: Int] = [:]
        var journal = ""

        var isEmpty: Bool { answers.isEmpty && moods.isEmpty && journal.isEmpty }
    }

    private struct Snapshot: Codable {
        var version = 1
        var habits: [Habit] = []
        var entries: [Day: Entry] = [:]

        var isValid: Bool {
            let habitIDs = Set(habits.map(\.id))
            return habitIDs.count == habits.count && habits.allSatisfy(\.isValid) && entries.values.allSatisfy {
                $0.answers.keys.allSatisfy(habitIDs.contains) && $0.moods.values.allSatisfy { (1...6).contains($0) }
            }
        }
    }

    private struct Version: Decodable {
        let version: Int
    }

    private var snapshot = Snapshot()
    private let fileURL: URL
    @ObservationIgnored private var loadBlocked = false
    @ObservationIgnored private var recoveryMessage: String?
    @ObservationIgnored private var hasPendingSave = false
    private(set) var errorMessage: String?

    nonisolated static var defaultFileURL: URL {
        URL.applicationSupportDirectory
            .appending(path: "Daymark", directoryHint: .isDirectory)
            .appending(path: "eintraege.json", directoryHint: .notDirectory)
    }

    init(fileURL: URL = DaybookStore.defaultFileURL) {
        self.fileURL = fileURL
        load()
    }

    var habits: [Habit] { snapshot.habits }
    var archiveDays: [Day] { snapshot.entries.keys.sorted(by: >) }
    var canRetrySaving: Bool { hasPendingSave && !loadBlocked }

    func activeHabits(on day: Day = .today) -> [Habit] {
        habits.filter { $0.isActive(on: day) }
    }

    func answeredHabits(on day: Day) -> [Habit] {
        guard let answers = snapshot.entries[day]?.answers else { return [] }
        return habits.filter { answers[$0.id] != nil }
    }

    func addHabit(name: String, schedule: HabitSchedule, on day: Day = .today) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, schedule.isValid, day <= .today else { return }
        snapshot.habits.append(Habit(name: name, schedule: schedule, startedOn: day))
        saveChanges()
    }

    func editHabit(_ habit: Habit, name: String, schedule: HabitSchedule, on day: Day = .today) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, schedule.isValid, day <= .today,
              let index = activeIndex(for: habit, on: day) else { return }

        var updated = snapshot.habits[index]
        updated.name = name
        let startsImmediately = scheduleEditStartsOn(for: updated, on: day) == day
        updated.changeSchedule(to: schedule, on: day, startsImmediately: startsImmediately)
        if updated != snapshot.habits[index] {
            snapshot.habits[index] = updated
            saveChanges()
        }
    }

    func scheduleEditStartsOn(for habit: Habit, on day: Day = .today) -> Day {
        let hasAnswers = snapshot.entries.values.contains { $0.answers[habit.id] != nil }
        if day == habit.startedOn && !hasAnswers { return day }
        return day.monday.adding(days: 7)
    }

    func archiveHabit(_ habit: Habit, on day: Day = .today) {
        guard day <= .today, let index = activeIndex(for: habit, on: day) else { return }
        snapshot.habits[index].archivedOn = day
        saveChanges()
    }

    func answer(for habit: Habit, on day: Day) -> HabitAnswer? {
        snapshot.entries[day]?.answers[habit.id]
    }

    func setAnswer(_ answer: HabitAnswer?, for habit: Habit, on day: Day = .today) {
        guard activeIndex(for: habit, on: day) != nil, answer != self.answer(for: habit, on: day) else { return }
        editEntry(on: day) { $0.answers[habit.id] = answer }
    }

    func mood(for question: MoodQuestion, on day: Day) -> Int? {
        snapshot.entries[day]?.moods[question]
    }

    func setMood(_ rating: Int?, for question: MoodQuestion, on day: Day = .today) {
        guard rating.map({ (1...6).contains($0) }) ?? true, rating != mood(for: question, on: day) else { return }
        editEntry(on: day) { $0.moods[question] = rating }
    }

    func journal(on day: Day) -> String {
        snapshot.entries[day]?.journal ?? ""
    }

    func setJournal(_ text: String, on day: Day = .today) {
        guard text != journal(on: day) else { return }
        editEntry(on: day) { $0.journal = text }
    }

    func stats(for habit: Habit, through requestedDay: Day = .today) -> HabitStats {
        let habit = habits.first(where: { $0.id == habit.id }) ?? habit
        let day = min(requestedDay, habit.archivedOn ?? requestedDay)
        let schedule = habit.schedule(on: day)
        let completed = snapshot.entries.compactMap { (date, entry) in
            date <= day && entry.answers[habit.id] == .yes ? date : nil
        }
        let weeks = Dictionary(grouping: completed, by: \.monday)

        let currentPeriod: Day
        let interval: Int
        let achieved: [Day]
        let stillOpen: Bool
        switch schedule {
        case .daily:
            currentPeriod = day
            interval = 1
            achieved = completed.filter { habit.schedule(on: $0) == .daily }
            stillOpen = answer(for: habit, on: day) == nil
        case .weekly:
            currentPeriod = day.monday
            interval = 7
            achieved = weeks.compactMap { (monday, dates) in
                guard case .weekly(let target) = habit.schedule(on: monday), dates.count >= target else { return nil }
                return monday
            }
            stillOpen = true
        }

        var latest: Day?
        var streak = 0
        var bestStreak = 0
        for date in achieved.sorted() {
            streak = latest == date.adding(days: -interval) ? streak + 1 : 1
            bestStreak = max(bestStreak, streak)
            latest = date
        }
        let previousPeriod = currentPeriod.adding(days: -interval)
        let hasCurrentStreak = latest == currentPeriod || (stillOpen && latest == previousPeriod)

        return HabitStats(
            streak: hasCurrentStreak ? streak : 0,
            bestStreak: bestStreak,
            weekCompleted: weeks[day.monday]?.count ?? 0,
            weekTarget: schedule.target,
            totalCompleted: completed.count,
            isDaily: schedule == .daily
        )
    }

    func retrySaving() {
        guard canRetrySaving else { return }
        do {
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            try encoder.encode(snapshot).write(to: fileURL, options: .atomic)
            hasPendingSave = false
            errorMessage = recoveryMessage
        } catch {
            errorMessage = "Die neuen Einträge konnten nicht gespeichert werden. Versuche es erneut, bevor du Daymark beendest."
        }
    }

    private func activeIndex(for habit: Habit, on day: Day) -> Int? {
        habits.firstIndex { $0.id == habit.id && $0.isActive(on: day) }
    }

    private func editEntry(on day: Day, _ edit: (inout Entry) -> Void) {
        guard day <= .today else { return }
        var entry = snapshot.entries[day] ?? Entry()
        edit(&entry)
        snapshot.entries[day] = entry.isEmpty ? nil : entry
        saveChanges()
    }

    private func saveChanges() {
        hasPendingSave = true
        retrySaving()
    }

    private func load() {
        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return
        } catch {
            blockWrites("Daymark kann deine bisherige Datei nicht öffnen. Neue Eingaben werden in dieser Sitzung nicht dauerhaft gespeichert.")
            return
        }

        let decoder = JSONDecoder()
        if let header = try? decoder.decode(Version.self, from: data), header.version != 1 {
            blockWrites("Deine Einträge stammen aus einer anderen Daymark-Version. Öffne sie mit der passenden Version.")
            return
        }
        if let decoded = try? decoder.decode(Snapshot.self, from: data), decoded.isValid {
            snapshot = decoded
            return
        }

        let backupName = "eintraege-wiederherstellung-\(UUID().uuidString.prefix(8)).json"
        let backup = fileURL.deletingLastPathComponent().appending(path: backupName)
        do {
            try FileManager.default.copyItem(at: fileURL, to: backup)
            recoveryMessage = "Die bisherige Datei ist beschädigt. Eine Kopie liegt unter \(backupName)."
            errorMessage = recoveryMessage
        } catch {
            blockWrites("Daymark kann die beschädigte Datei nicht sichern. Neue Eingaben werden in dieser Sitzung nicht dauerhaft gespeichert.")
        }
    }

    private func blockWrites(_ message: String) {
        loadBlocked = true
        errorMessage = message
    }
}
