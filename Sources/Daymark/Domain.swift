import Foundation

/// A civil date. Moving between time zones leaves previously recorded dates unchanged.
struct Day: Hashable, Comparable, Codable, Identifiable, CodingKeyRepresentable, Sendable {
    private let key: Int

    private static let utcCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    private static var localCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .autoupdatingCurrent
        return calendar
    }

    init(_ date: Date) {
        self.init(date, calendar: Self.localCalendar)
    }

    private init(_ date: Date, calendar: Calendar) {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        key = parts.year! * 10_000 + parts.month! * 100 + parts.day!
    }

    private init?(key: Int) {
        guard (10101...99991231).contains(key) else { return nil }
        self.key = key
        guard let date = Self.utcCalendar.date(from: components),
              Day(date, calendar: Self.utcCalendar).key == key else { return nil }
    }

    private var components: DateComponents {
        DateComponents(year: key / 10_000, month: key / 100 % 100, day: key % 100)
    }

    var id: Day { self }
    static var today: Day { Day(.now) }
    var date: Date { Self.localCalendar.date(from: components) ?? utcDate }
    private var utcDate: Date { Self.utcCalendar.date(from: components)! }

    var weekday: Weekday {
        let calendarWeekday = Self.utcCalendar.component(.weekday, from: utcDate)
        return Weekday.allCases[(calendarWeekday + 5) % 7]
    }

    var monday: Day { adding(days: 1 - weekday.rawValue) }

    func adding(days: Int) -> Day {
        let date = Self.utcCalendar.date(byAdding: .day, value: days, to: utcDate)!
        return Day(date, calendar: Self.utcCalendar)
    }

    static func < (lhs: Day, rhs: Day) -> Bool { lhs.key < rhs.key }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let day = Day(key: try container.decode(Int.self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid calendar date")
        }
        self = day
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(key)
    }

    var codingKey: any CodingKey { Key(intValue: key) }

    init?<T: CodingKey>(codingKey: T) {
        guard let value = Int(codingKey.stringValue), let day = Day(key: value) else { return nil }
        self = day
    }

    private struct Key: CodingKey {
        let stringValue: String
        var intValue: Int? { Int(stringValue) }

        init(intValue: Int) { stringValue = String(intValue) }
        init(stringValue: String) { self.stringValue = stringValue }
    }
}

enum Weekday: Int, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case monday = 1, tuesday, wednesday, thursday, friday, saturday, sunday

    var id: Self { self }

    var shortTitle: String {
        switch self {
        case .monday: "Mo"
        case .tuesday: "Di"
        case .wednesday: "Mi"
        case .thursday: "Do"
        case .friday: "Fr"
        case .saturday: "Sa"
        case .sunday: "So"
        }
    }

    var title: String {
        switch self {
        case .monday: "Montag"
        case .tuesday: "Dienstag"
        case .wednesday: "Mittwoch"
        case .thursday: "Donnerstag"
        case .friday: "Freitag"
        case .saturday: "Samstag"
        case .sunday: "Sonntag"
        }
    }
}

enum HabitSchedule: Codable, Equatable, Sendable {
    case daily
    case weekly(Int)
    case weekdays(Set<Weekday>)

    var title: String {
        switch self {
        case .daily: "Täglich"
        case .weekly(let count): "\(count)-mal pro Woche"
        case .weekdays(let days):
            Weekday.allCases.filter { days.contains($0) }.map(\.shortTitle).joined(separator: ", ")
        }
    }

    var target: Int {
        switch self {
        case .daily: 7
        case .weekly(let count): count
        case .weekdays(let days): days.count
        }
    }

    var isValid: Bool { (1...7).contains(target) }

    var isWeeklyGoal: Bool {
        if case .weekly = self { return true }
        return false
    }

    func includes(_ weekday: Weekday) -> Bool {
        switch self {
        case .daily, .weekly: true
        case .weekdays(let days): days.contains(weekday)
        }
    }
}

enum HabitAnswer: String, Codable, Sendable {
    case yes, no
}

struct Habit: Codable, Identifiable, Equatable, Sendable {
    let id: UUID
    var name: String
    let startedOn: Day
    var archivedOn: Day?
    private var schedules: [ScheduleChange]

    private struct ScheduleChange: Codable, Equatable, Sendable {
        let startsOn: Day
        let schedule: HabitSchedule
    }

    init(name: String, schedule: HabitSchedule, startedOn: Day) {
        id = UUID()
        self.name = name
        self.startedOn = startedOn
        schedules = [ScheduleChange(startsOn: startedOn, schedule: schedule)]
    }

    var schedule: HabitSchedule { schedule(on: .today) }

    var plannedSchedule: HabitSchedule? {
        schedules.last(where: { $0.startsOn > .today })?.schedule
    }

    var plannedScheduleStart: Day? {
        schedules.last(where: { $0.startsOn > .today })?.startsOn
    }

    func schedule(on day: Day) -> HabitSchedule {
        schedules.last(where: { $0.startsOn <= day })?.schedule ?? schedules[0].schedule
    }

    func isActive(on day: Day) -> Bool {
        startedOn <= day && (archivedOn.map { day < $0 } ?? true)
    }

    func isScheduled(on day: Day) -> Bool {
        isActive(on: day) && schedule(on: day).includes(day.weekday)
    }

    mutating func changeSchedule(to newSchedule: HabitSchedule, on day: Day, startsImmediately: Bool) {
        if startsImmediately {
            schedules = [ScheduleChange(startsOn: startedOn, schedule: newSchedule)]
            return
        }

        let nextMonday = day.monday.adding(days: 7)
        let current = schedule(on: day)
        schedules.removeAll { $0.startsOn >= nextMonday }
        if newSchedule != current {
            schedules.append(ScheduleChange(startsOn: nextMonday, schedule: newSchedule))
        }
    }

    var isValid: Bool {
        guard schedules.first?.startsOn == startedOn,
              schedules.allSatisfy({ $0.schedule.isValid }),
              !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              archivedOn.map({ $0 >= startedOn }) ?? true else { return false }
        return zip(schedules, schedules.dropFirst()).allSatisfy { $0.startsOn < $1.startsOn }
    }
}

struct HabitStats: Equatable {
    let streak: Int
    let bestStreak: Int
    let weekCompleted: Int
    let weekTarget: Int
    let totalCompleted: Int
    let isDaily: Bool

    var streakUnit: String { unit(for: streak) }
    var bestStreakUnit: String { unit(for: bestStreak) }

    private func unit(for count: Int) -> String {
        if isDaily { return count == 1 ? "Tag" : "Tage" }
        return count == 1 ? "Woche" : "Wochen"
    }
}

enum MoodQuestion: String, CaseIterable, Codable, Identifiable, CodingKeyRepresentable, Sendable {
    case feelings, energy, calm, clarity, connection

    var id: Self { self }

    var title: String {
        switch self {
        case .feelings: "Wie war deine Stimmung heute?"
        case .energy: "Wie viel Energie hattest du heute?"
        case .calm: "Wie ruhig hast du dich heute gefühlt?"
        case .clarity: "Wie gut konntest du heute abschalten?"
        case .connection: "Wie verbunden hast du dich mit anderen gefühlt?"
        }
    }

    var lowLabel: String {
        switch self {
        case .feelings: "Sehr gedrückt"
        case .energy: "Sehr wenig"
        case .calm: "Sehr angespannt"
        case .clarity: "Sehr schwer"
        case .connection: "Sehr allein"
        }
    }

    var highLabel: String {
        switch self {
        case .feelings: "Sehr gut"
        case .energy: "Sehr viel"
        case .calm: "Sehr ruhig"
        case .clarity: "Sehr leicht"
        case .connection: "Sehr verbunden"
        }
    }

    var icon: String {
        switch self {
        case .feelings: "sun.horizon"
        case .energy: "bolt"
        case .calm: "water.waves"
        case .clarity: "cloud.sun"
        case .connection: "person.2"
        }
    }
}
