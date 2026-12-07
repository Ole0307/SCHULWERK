import Foundation

/// Zentrale Datums- und Kalenderlogik – lokal, deterministisch testbar.
enum DateKit {
    static let locale = Locale(identifier: "de_DE")

    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        calendar.firstWeekday = 2
        calendar.timeZone = .current
        return calendar
    }

    // MARK: - Basis

    static func startOfDay(_ date: Date) -> Date { calendar.startOfDay(for: date) }

    static func startOfWeek(_ date: Date, mondayFirst: Bool = true) -> Date {
        var calendar = calendar
        calendar.firstWeekday = mondayFirst ? 2 : 1
        let components = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        return calendar.date(from: components) ?? startOfDay(date)
    }

    static func startOfMonth(_ date: Date) -> Date {
        let components = calendar.dateComponents([.year, .month], from: date)
        return calendar.date(from: components) ?? startOfDay(date)
    }

    static func endOfMonth(_ date: Date) -> Date {
        let calendar = calendar
        guard let range = calendar.range(of: .day, in: .month, for: date) else { return date }
        var components = calendar.dateComponents([.year, .month], from: date)
        components.day = range.count
        return calendar.date(from: components) ?? date
    }

    /// 1 = Montag … 7 = Sonntag
    static func weekdayNumber(_ date: Date) -> Int {
        (calendar.component(.weekday, from: date) + 5) % 7 + 1
    }

    static func weekdayName(_ weekday: Int) -> String {
        let names = ["", "Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag", "Sonntag"]
        return names.indices.contains(weekday) ? names[weekday] : "–"
    }

    static func weekdayShort(_ weekday: Int) -> String {
        let names = ["", "Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"]
        return names.indices.contains(weekday) ? names[weekday] : "–"
    }

    static func isoWeek(_ date: Date) -> Int { calendar.component(.weekOfYear, from: date) }

    static func daysBetween(_ from: Date, _ to: Date) -> Int {
        calendar.dateComponents([.day], from: startOfDay(from), to: startOfDay(to)).day ?? 0
    }

    static func adding(days: Int, to date: Date) -> Date {
        calendar.date(byAdding: .day, value: days, to: date) ?? date
    }

    static func adding(months: Int, to date: Date) -> Date {
        calendar.date(byAdding: .month, value: months, to: date) ?? date
    }

    static func isSameDay(_ lhs: Date, _ rhs: Date) -> Bool {
        calendar.isDate(lhs, inSameDayAs: rhs)
    }

    static func isToday(_ date: Date) -> Bool { calendar.isDateInToday(date) }

    static func minutesOfDay(_ date: Date) -> Int {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        return (components.hour ?? 0) * 60 + (components.minute ?? 0)
    }

    static func date(on day: Date, minutes: Int) -> Date {
        calendar.date(byAdding: .minute, value: minutes, to: startOfDay(day)) ?? day
    }

    static func combine(day: Date, time: Date) -> Date {
        let components = calendar.dateComponents([.hour, .minute], from: time)
        return calendar.date(
            bySettingHour: components.hour ?? 8,
            minute: components.minute ?? 0,
            second: 0,
            of: startOfDay(day)
        ) ?? day
    }

    // MARK: - Formatierung

    private static let formatterLock = NSLock()
    private nonisolated(unsafe) static var formatters: [String: DateFormatter] = [:]

    private static func formatter(for pattern: String) -> DateFormatter {
        formatterLock.lock()
        defer { formatterLock.unlock() }
        if let existing = formatters[pattern] { return existing }
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.dateFormat = pattern
        formatters[pattern] = formatter
        return formatter
    }

    static func format(_ date: Date, choice: DateFormatChoice = .ddMMyyyy, withTime: Bool = false, use24h: Bool = true) -> String {
        var pattern = choice.pattern
        if withTime { pattern += use24h ? " HH:mm" : " h:mm a" }
        return formatter(for: pattern).string(from: date)
    }

    static func time(_ minutes: Int, use24h: Bool = true) -> String {
        let normalized = ((minutes % 1440) + 1440) % 1440
        let hour = normalized / 60
        let minute = normalized % 60
        if use24h { return String(format: "%02d:%02d", hour, minute) }
        let suffix = hour < 12 ? "AM" : "PM"
        let displayHour = hour % 12 == 0 ? 12 : hour % 12
        return String(format: "%d:%02d %@", displayHour, minute, suffix)
    }

    static func parseTime(_ text: String) -> Int? {
        let parts = text.trimmingCharacters(in: .whitespaces).split(separator: ":")
        guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]),
              (0...23).contains(hour), (0...59).contains(minute) else { return nil }
        return hour * 60 + minute
    }

    static func relativeLabel(_ date: Date, choice: DateFormatChoice = .ddMMyyyy) -> String {
        switch daysBetween(Date(), date) {
        case 0: return "Heute"
        case 1: return "Morgen"
        case 2: return "Übermorgen"
        case -1: return "Gestern"
        default: return format(date, choice: choice)
        }
    }

    static func relativeShort(_ date: Date) -> String {
        let days = daysBetween(Date(), date)
        switch days {
        case 0: return "Heute"
        case 1: return "Morgen"
        case -1: return "Gestern"
        case 2...6: return "in \(days) Tagen"
        case -6...(-2): return "vor \(-days) Tagen"
        default: return format(date, choice: .ddMMyyyy)
        }
    }

    static func monthName(_ date: Date) -> String { formatter(for: "MMMM yyyy").string(from: date) }
    static func monthNameShort(_ date: Date) -> String { formatter(for: "MMM").string(from: date) }

    /// Kalenderraster mit führenden Leerzellen, immer volle Wochen.
    static func monthGrid(for date: Date, mondayFirst: Bool = true) -> [Date?] {
        let first = startOfMonth(date)
        var calendar = calendar
        calendar.firstWeekday = mondayFirst ? 2 : 1
        let weekday = calendar.component(.weekday, from: first)
        let leading = mondayFirst ? (weekday + 5) % 7 : weekday - 1
        var days: [Date?] = Array(repeating: nil, count: leading)
        if let range = calendar.range(of: .day, in: .month, for: first) {
            for offset in 0..<range.count {
                days.append(calendar.date(byAdding: .day, value: offset, to: first))
            }
        }
        while days.count % 7 != 0 { days.append(nil) }
        return days
    }

    // MARK: - Schulalltag

    static func activeHoliday(on date: Date, holidays: [SchoolHoliday]) -> SchoolHoliday? {
        holidays.first { $0.contains(date) }
    }

    static func isSchoolDay(_ date: Date, weekdays: [Int], holidays: [SchoolHoliday]) -> Bool {
        guard weekdays.contains(weekdayNumber(date)) else { return false }
        return activeHoliday(on: date, holidays: holidays) == nil
    }

    static func nextSchoolDay(after date: Date = Date(), weekdays: [Int], holidays: [SchoolHoliday], includeToday: Bool = true) -> Date? {
        guard !weekdays.isEmpty else { return nil }
        var probe = startOfDay(date)
        if !includeToday { probe = adding(days: 1, to: probe) }
        for _ in 0..<400 {
            if isSchoolDay(probe, weekdays: weekdays, holidays: holidays) { return probe }
            probe = adding(days: 1, to: probe)
        }
        return nil
    }

    static func previousSchoolDay(before date: Date = Date(), weekdays: [Int], holidays: [SchoolHoliday]) -> Date? {
        guard !weekdays.isEmpty else { return nil }
        var probe = adding(days: -1, to: startOfDay(date))
        for _ in 0..<400 {
            if isSchoolDay(probe, weekdays: weekdays, holidays: holidays) { return probe }
            probe = adding(days: -1, to: probe)
        }
        return nil
    }

    static func countSchoolDays(from: Date, to: Date, weekdays: [Int], holidays: [SchoolHoliday]) -> Int {
        guard weekdays.contains(where: { (1...7).contains($0) }) else { return 0 }
        let start = startOfDay(min(from, to))
        let end = startOfDay(max(from, to))
        var count = 0
        var probe = start
        var safety = 0
        while probe <= end && safety < 3000 {
            if isSchoolDay(probe, weekdays: weekdays, holidays: holidays) { count += 1 }
            probe = adding(days: 1, to: probe)
            safety += 1
        }
        return count
    }

    static func schoolDays(inMonthOf date: Date, weekdays: [Int], holidays: [SchoolHoliday]) -> [Date] {
        var result: [Date] = []
        var probe = startOfMonth(date)
        let end = endOfMonth(date)
        while probe <= end {
            if isSchoolDay(probe, weekdays: weekdays, holidays: holidays) { result.append(probe) }
            probe = adding(days: 1, to: probe)
        }
        return result
    }

    static func weekDays(startingAt monday: Date) -> [Date] {
        (0..<7).map { adding(days: $0, to: startOfDay(monday)) }
    }
}
