import Foundation
import Observation

@MainActor
@Observable
final class DaybookStore {
    private var snapshot = DaybookSnapshot()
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
    var archiveDays: [Day] {
        snapshot.entries.compactMap { day, entry in entry.hasHistory ? day : nil }.sorted(by: >)
    }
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
        guard answer != self.answer(for: habit, on: day) else { return }
        if answer != nil {
            guard let index = activeIndex(for: habit, on: day),
                  habits[index].isScheduled(on: day),
                  !isRestDay(for: habit, on: day) else { return }
        }
        editEntry(on: day) { $0.answers[habit.id] = answer }
    }

    func isRestDay(for habit: Habit, on day: Day) -> Bool {
        snapshot.entries[day]?.restHabitIDs?.contains(habit.id) == true
    }

    func setRestDay(_ isRestDay: Bool, for habit: Habit, on day: Day) {
        guard isRestDay != self.isRestDay(for: habit, on: day) else { return }
        if isRestDay {
            guard let index = activeIndex(for: habit, on: day),
                  habits[index].isScheduled(on: day),
                  answer(for: habit, on: day) == nil else { return }
        }
        editEntry(on: day, allowsFuture: true) { entry in
            var rests = entry.restHabitIDs ?? []
            if isRestDay {
                rests.insert(habit.id)
            } else {
                rests.remove(habit.id)
            }
            entry.restHabitIDs = rests.isEmpty ? nil : rests
        }
    }

    func mood(for question: MoodQuestion, on day: Day) -> Int? {
        snapshot.entries[day]?.moods[question]
    }

    func setMood(_ rating: Int?, for question: MoodQuestion, on day: Day = .today) {
        guard rating.map({ (1...6).contains($0) }) ?? true, rating != mood(for: question, on: day) else { return }
        editEntry(on: day) { $0.moods[question] = rating }
    }

    func isCheckInComplete(on day: Day) -> Bool {
        snapshot.entries[day]?.checkInComplete == true
    }

    func setCheckInComplete(_ complete: Bool, on day: Day) {
        guard complete != isCheckInComplete(on: day) else { return }
        editEntry(on: day) { $0.checkInComplete = complete }
    }

    func journal(on day: Day) -> String {
        snapshot.entries[day]?.journal ?? ""
    }

    func setJournal(_ text: String, on day: Day = .today) {
        guard text != journal(on: day) else { return }
        editEntry(on: day) { $0.journal = text }
    }

    func weekOutlook(on day: Day) -> String {
        snapshot.weekOutlooks?[day.monday] ?? ""
    }

    func setWeekOutlook(_ text: String, on day: Day) {
        let monday = day.monday
        let outlook = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "" : text
        guard monday <= Day.today.monday, outlook != weekOutlook(on: monday) else { return }
        var outlooks = snapshot.weekOutlooks ?? [:]
        outlooks[monday] = outlook.isEmpty ? nil : outlook
        snapshot.weekOutlooks = outlooks.isEmpty ? nil : outlooks
        saveChanges()
    }

    func stats(for habit: Habit, through requestedDay: Day = .today) -> HabitStats {
        let habit = habits.first(where: { $0.id == habit.id }) ?? habit
        let day = min(requestedDay, habit.archivedOn ?? requestedDay)
        let schedule = habit.schedule(on: day)
        let completed = snapshot.entries.compactMap { (date, entry) in
            date <= day && entry.answers[habit.id] == .yes ? date : nil
        }
        let weeks = Dictionary(grouping: completed, by: \.monday)

        let currentPeriod: Day?
        let gracePeriod: Day?
        let previousPeriod: (Day) -> Day?
        let achieved: [Day]
        switch schedule {
        case .daily, .weekdays:
            previousPeriod = { self.previousDueDay(before: $0, for: habit) }
            let dueToday = schedule.includes(day.weekday)
                && (habit.isActive(on: day) || answer(for: habit, on: day) != nil)
                && !isRestDay(for: habit, on: day)
            currentPeriod = dueToday ? day : previousPeriod(day)
            gracePeriod = dueToday && answer(for: habit, on: day) == nil ? previousPeriod(day) : nil
            achieved = completed.filter { date in
                let schedule = habit.schedule(on: date)
                return !schedule.isWeeklyGoal && schedule.includes(date.weekday)
            }
        case .weekly:
            currentPeriod = day.monday
            previousPeriod = { $0.adding(days: -7) }
            gracePeriod = previousPeriod(day.monday)
            achieved = weeks.compactMap { (monday, dates) in
                guard case .weekly(let target) = habit.schedule(on: monday), dates.count >= target else { return nil }
                return monday
            }
        }

        var latest: Day?
        var streak = 0
        var bestStreak = 0
        for date in achieved.sorted() {
            streak = latest != nil && latest == previousPeriod(date) ? streak + 1 : 1
            bestStreak = max(bestStreak, streak)
            latest = date
        }
        let hasCurrentStreak = latest != nil && (latest == currentPeriod || latest == gracePeriod)

        return HabitStats(
            streak: hasCurrentStreak ? streak : 0,
            bestStreak: bestStreak,
            weekCompleted: weeks[day.monday]?.count ?? 0,
            weekTarget: schedule.target,
            totalCompleted: completed.count,
            isDaily: !schedule.isWeeklyGoal
        )
    }

    func retrySaving() {
        guard canRetrySaving else { return }
        do {
            try write(snapshot)
            hasPendingSave = false
            errorMessage = recoveryMessage
        } catch {
            errorMessage = "Die neuen Einträge konnten nicht gespeichert werden. Versuche es erneut, bevor du Daymark beendest."
        }
    }

    private func activeIndex(for habit: Habit, on day: Day) -> Int? {
        habits.firstIndex { $0.id == habit.id && $0.isActive(on: day) }
    }

    private func previousDueDay(before day: Day, for habit: Habit) -> Day? {
        var candidate = day.adding(days: -1)
        while candidate >= habit.startedOn {
            let schedule = habit.schedule(on: candidate)
            guard !schedule.isWeeklyGoal else { return nil }
            if schedule.includes(candidate.weekday), !isRestDay(for: habit, on: candidate) {
                return candidate
            }
            candidate = candidate.adding(days: -1)
        }
        return nil
    }

    private func editEntry(on day: Day, allowsFuture: Bool = false, _ edit: (inout DaybookEntry) -> Void) {
        guard allowsFuture || day <= .today else { return }
        var entry = snapshot.entries[day] ?? DaybookEntry()
        edit(&entry)
        snapshot.entries[day] = entry.isEmpty ? nil : entry
        saveChanges()
    }

    private func saveChanges() {
        hasPendingSave = true
        retrySaving()
    }

    private func write(_ data: DaybookSnapshot) throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        try data.encoded().write(to: fileURL, options: .atomic)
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

        do {
            snapshot = try DaybookSnapshot.decode(from: data)
            return
        } catch DaybookFileError.unsupportedVersion {
            blockWrites("Deine Einträge stammen aus einer anderen Daymark-Version. Öffne sie mit der passenden Version.")
            return
        } catch {
            // Keep a copy of the damaged file before accepting any new entries.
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

extension DaybookStore {
    func exportBackup() throws -> Data {
        try ensureBackupAccess()
        return try snapshot.encoded()
    }

    func previewBackup(_ data: Data) throws -> BackupPreview {
        try ensureBackupAccess()
        var candidate = snapshot
        return candidate.mergeAddingMissing(from: try DaybookSnapshot.decode(from: data))
    }

    func restoreBackup(_ data: Data) throws {
        try ensureBackupAccess()
        var candidate = snapshot
        let preview = candidate.mergeAddingMissing(from: try DaybookSnapshot.decode(from: data))
        guard preview.hasChanges else { return }
        do {
            try write(candidate)
        } catch {
            throw DaybookFileError.restoreFailed
        }
        snapshot = candidate
        hasPendingSave = false
        errorMessage = recoveryMessage
    }

    private func ensureBackupAccess() throws {
        guard !loadBlocked else {
            throw DaybookFileError.unavailable(errorMessage ?? "Daymark kann deine Einträge gerade nicht öffnen.")
        }
    }
}
