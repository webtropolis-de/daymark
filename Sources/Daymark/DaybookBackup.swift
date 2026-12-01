import Foundation

struct BackupPreview: Equatable {
    struct DayChange: Identifiable, Equatable {
        let day: Day
        let alreadyExists: Bool
        let habitAnswersAdded: Int
        let moodAnswersAdded: Int
        let journalAdded: Bool
        let checkInCompletionAdded: Bool
        let restDaysAdded: Int

        var id: Day { day }
    }

    let habitsAdded: Int
    let weekOutlooksAdded: Int
    let conflicts: Int
    let days: [DayChange]

    var hasChanges: Bool {
        habitsAdded > 0 || weekOutlooksAdded > 0 || !days.isEmpty
    }
}

enum DaybookFileError: LocalizedError {
    case invalid
    case unsupportedVersion
    case unavailable(String)
    case restoreFailed

    var errorDescription: String? {
        switch self {
        case .invalid:
            "Die Datei ist keine gültige Daymark-Sicherung oder ist beschädigt."
        case .unsupportedVersion:
            "Die Datei benötigt eine andere Daymark-Version."
        case let .unavailable(message):
            message
        case .restoreFailed:
            "Die Sicherung konnte nicht gespeichert werden. Deine bisherigen Einträge sind erhalten."
        }
    }
}

struct DaybookEntry: Codable, Equatable {
    var answers: [UUID: HabitAnswer] = [:]
    var moods: [MoodQuestion: Int] = [:]
    var journal = ""
    var checkInComplete: Bool?
    var restHabitIDs: Set<UUID>?

    var hasHistory: Bool {
        !answers.isEmpty || !moods.isEmpty || !journal.isEmpty || checkInComplete == true
    }

    var isEmpty: Bool {
        !hasHistory && checkInComplete == nil && restHabitIDs?.isEmpty != false
    }

    mutating func addMissingValues(from incoming: Self) -> Int {
        var conflicts = 0
        var rests = restHabitIDs ?? []

        for (habitID, answer) in incoming.answers {
            if rests.contains(habitID) {
                conflicts += 1
            } else if let local = answers[habitID] {
                if local != answer { conflicts += 1 }
            } else {
                answers[habitID] = answer
            }
        }

        for habitID in incoming.restHabitIDs ?? [] {
            if answers[habitID] != nil {
                conflicts += 1
            } else {
                rests.insert(habitID)
            }
        }
        restHabitIDs = rests.isEmpty ? nil : rests

        for (question, rating) in incoming.moods {
            if let local = moods[question] {
                if local != rating { conflicts += 1 }
            } else {
                moods[question] = rating
            }
        }

        if !incoming.journal.isEmpty {
            if journal.isEmpty {
                journal = incoming.journal
            } else if journal != incoming.journal {
                conflicts += 1
            }
        }

        if let completed = incoming.checkInComplete {
            if let local = checkInComplete {
                if local != completed { conflicts += 1 }
            } else {
                checkInComplete = completed
            }
        }

        return conflicts
    }
}

struct DaybookSnapshot: Codable {
    private struct Version: Decodable {
        let version: Int
    }

    private static let currentVersion = 2
    private var version = currentVersion
    var habits: [Habit] = []
    var entries: [Day: DaybookEntry] = [:]
    var weekOutlooks: [Day: String]?

    static func decode(from data: Data) throws -> Self {
        let decoder = JSONDecoder()
        guard let header = try? decoder.decode(Version.self, from: data) else {
            throw DaybookFileError.invalid
        }
        guard (1...currentVersion).contains(header.version) else {
            throw DaybookFileError.unsupportedVersion
        }
        guard var snapshot = try? decoder.decode(Self.self, from: data), snapshot.isValid else {
            throw DaybookFileError.invalid
        }
        if header.version == 1 {
            for (day, entry) in snapshot.entries where entry.moods.count == MoodQuestion.allCases.count {
                snapshot.entries[day]?.checkInComplete = true
            }
        }
        snapshot.version = currentVersion
        return snapshot
    }

    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(self)
    }

    private var isValid: Bool {
        let habitIDs = Set(habits.map(\.id))
        guard habitIDs.count == habits.count, habits.allSatisfy(\.isValid),
              weekOutlooks?.keys.allSatisfy({ $0 == $0.monday }) ?? true else { return false }
        return entries.values.allSatisfy {
            let rests = $0.restHabitIDs ?? []
            return $0.answers.keys.allSatisfy(habitIDs.contains)
                && rests.isSubset(of: habitIDs)
                && rests.isDisjoint(with: $0.answers.keys)
                && $0.moods.values.allSatisfy { (1...6).contains($0) }
        }
    }

    mutating func mergeAddingMissing(from incoming: Self) -> BackupPreview {
        let existingHabits = Dictionary(uniqueKeysWithValues: habits.map { ($0.id, $0) })
        let habitCount = habits.count
        var conflicts = 0
        for habit in incoming.habits {
            if let local = existingHabits[habit.id] {
                if local != habit { conflicts += 1 }
            } else {
                habits.append(habit)
            }
        }

        var changes: [BackupPreview.DayChange] = []
        for (day, addition) in incoming.entries {
            let local = entries[day]
            let original = local ?? DaybookEntry()
            var combined = original
            conflicts += combined.addMissingValues(from: addition)
            guard combined != original else { continue }
            entries[day] = combined
            changes.append(
                BackupPreview.DayChange(
                    day: day,
                    alreadyExists: local != nil,
                    habitAnswersAdded: combined.answers.count - original.answers.count,
                    moodAnswersAdded: combined.moods.count - original.moods.count,
                    journalAdded: combined.journal != original.journal,
                    checkInCompletionAdded: combined.checkInComplete != original.checkInComplete,
                    restDaysAdded: (combined.restHabitIDs?.count ?? 0) - (original.restHabitIDs?.count ?? 0)
                )
            )
        }

        var outlooks = weekOutlooks ?? [:]
        let outlookCount = outlooks.count
        for (week, outlook) in incoming.weekOutlooks ?? [:] where !outlook.isEmpty {
            if let local = outlooks[week] {
                if local != outlook { conflicts += 1 }
            } else {
                outlooks[week] = outlook
            }
        }
        weekOutlooks = outlooks.isEmpty ? nil : outlooks

        return BackupPreview(
            habitsAdded: habits.count - habitCount,
            weekOutlooksAdded: outlooks.count - outlookCount,
            conflicts: conflicts,
            days: changes.sorted { $0.day > $1.day }
        )
    }
}
