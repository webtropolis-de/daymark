import Foundation

enum ReminderPlan {
    static let identifier = "daymark.daily-check-in"

    struct Request {
        let identifier: String
        let components: DateComponents
        let repeats: Bool
    }

    static func owns(_ identifier: String) -> Bool {
        identifier == Self.identifier || identifier.hasPrefix(Self.identifier + ".")
    }

    static func requests(
        times: [Int],
        now: Date,
        calendar: Calendar,
        checkInComplete: Bool
    ) -> [Request] {
        times.flatMap { time in
            let clock = DateComponents(hour: time / 60, minute: time % 60)
            guard checkInComplete, firesToday(clock, after: now, calendar: calendar) else {
                return [Request(identifier: "\(identifier).\(time)", components: clock, repeats: true)]
            }

            return requestsSkippingToday(clock: clock, minute: time, now: now, calendar: calendar)
        }
    }

    private static func firesToday(_ clock: DateComponents, after now: Date, calendar: Calendar) -> Bool {
        // On clock-transition days a wall-clock time can occur twice or be shifted.
        // Replace all of today's triggers instead of predicting which occurrence macOS uses.
        if let day = calendar.dateInterval(of: .day, for: now), day.duration != 24 * 60 * 60 {
            return true
        }
        var target = clock
        target.second = 0
        guard let next = calendar.nextDate(
            after: now,
            matching: target,
            matchingPolicy: .nextTimePreservingSmallerComponents,
            repeatedTimePolicy: .last
        ) else { return false }
        return calendar.isDate(next, inSameDayAs: now)
    }

    private static func requestsSkippingToday(
        clock: DateComponents,
        minute: Int,
        now: Date,
        calendar: Calendar
    ) -> [Request] {
        let todayWeekday = calendar.component(.weekday, from: now)
        let recurring = (1...7).filter { $0 != todayWeekday }.map { weekday in
            var components = clock
            components.weekday = weekday
            return Request(identifier: "\(identifier).\(minute).weekday.\(weekday)", components: components, repeats: true)
        }

        // A weekly calendar trigger has no start date. Until the app can reinstate
        // the normal daily schedule, also cover the skipped weekday in the coming weeks.
        let dates = (1...4).compactMap { week in
            calendar.date(byAdding: .day, value: 7 * week, to: now)
        }.map { date in
            var components = calendar.dateComponents([.era, .year, .month, .day], from: date)
            components.hour = clock.hour
            components.minute = clock.minute
            let key = "\(components.era ?? 0).\(components.year ?? 0).\(components.month ?? 0).\(components.day ?? 0)"
            return Request(identifier: "\(identifier).\(minute).date.\(key)", components: components, repeats: false)
        }
        return recurring + dates
    }
}
