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
}
