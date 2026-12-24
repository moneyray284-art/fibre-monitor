import Foundation

/// Converts between saved local calendar-day keys and canonical local midnight dates.
enum UsageCalendarDay {
    static func startOfDay(for date: Date, calendar: Calendar = .current) -> Date {
        calendar.startOfDay(for: date)
    }

    static func key(for date: Date, calendar: Calendar = .current) -> String {
        let day = startOfDay(for: date, calendar: calendar)
        let parts = calendar.dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func date(from key: String, calendar: Calendar = .current) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }

        var components = DateComponents()
        components.calendar = calendar
        components.timeZone = calendar.timeZone
        components.year = parts[0]
        components.month = parts[1]
        components.day = parts[2]

        guard let date = calendar.date(from: components) else { return nil }
        let localDay = startOfDay(for: date, calendar: calendar)
        return self.key(for: localDay, calendar: calendar) == key ? localDay : nil
    }

    static func dayNumber(for date: Date, calendar: Calendar = .current) -> Int {
        calendar.component(.day, from: startOfDay(for: date, calendar: calendar))
    }

    /// Shares `bytes` between the local days from `start` to `end`, in proportion to the time in each.
    /// The parts always add up to `bytes`, and the last one is for the day of `end`. That day gets everything
    /// when the clock must have been wrong: `end` is before `start`, or more than a year after it.
    static func split(
        _ bytes: UInt64,
        from start: Date,
        to end: Date,
        calendar: Calendar = .current
    ) -> [(key: String, bytes: UInt64)] {
        let duration = end.timeIntervalSince(start)
        var parts: [(key: String, bytes: UInt64)] = []
        var assigned: UInt64 = 0
        var cursor = duration <= 366 * 24 * 60 * 60 ? start : end
        while cursor < end, !calendar.isDate(cursor, inSameDayAs: end),
              let midnight = calendar.dateInterval(of: .day, for: cursor)?.end, midnight > cursor {
            // Rounding the running total instead of each part keeps the sum exact.
            let share = midnight.timeIntervalSince(start) / duration
            let total = share < 1 ? min(UInt64((Double(bytes) * share).rounded()), bytes) : bytes
            parts.append((key(for: cursor, calendar: calendar), total - assigned))
            assigned = total
            cursor = midnight
        }
        parts.append((key(for: end, calendar: calendar), bytes - assigned))
        return parts
    }

    /// Keys of the local days that `split` uses from `start` to `end`.
    static func keys(from start: Date, to end: Date, calendar: Calendar = .current) -> [String] {
        split(0, from: start, to: end, calendar: calendar).map(\.key)
    }
}
