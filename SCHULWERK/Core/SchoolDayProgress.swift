import Foundation

/// Fortschritt des aktuellen Schultags: vom Beginn der ersten bis zum Ende
/// der letzten tatsächlich stattfindenden Unterrichtsstunde. Pausen und
/// Freistunden zwischen den Stunden sind Teil der Zeitspanne.
struct SchoolDayProgress: Equatable {
    enum Phase: Equatable {
        case noSchool
        case before
        case during
        case after
    }

    let start: Date?
    let end: Date?
    let lessonCount: Int
    let holidayName: String?
    let calendar: Calendar

    var hasLessons: Bool { start != nil && end != nil }
    var isSchoolFree: Bool { holidayName != nil }

    /// Erzeugt den Fortschritt aus dem effektiven Tagesplan. Ausfälle zählen
    /// nicht; eine erste oder letzte ausgefallene Stunde verschiebt den
    /// Zeitraum daher korrekt nach innen.
    static func make(
        lessons: [Lesson],
        on day: Date,
        calendar: Calendar = .current,
        holidayName: String? = nil
    ) -> SchoolDayProgress {
        let holiday = holidayName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveHoliday = (holiday?.isEmpty == false) ? holiday : nil
        let dayStart = calendar.startOfDay(for: day)
        let valid = lessons.filter { $0.kind != .cancelled && $0.endMinutes > $0.startMinutes }

        guard effectiveHoliday == nil,
              let first = valid.min(by: { $0.startMinutes < $1.startMinutes }),
              let last = valid.max(by: { $0.endMinutes < $1.endMinutes }),
              let start = calendar.date(byAdding: .minute, value: first.startMinutes, to: dayStart),
              let end = calendar.date(byAdding: .minute, value: last.endMinutes, to: dayStart),
              end > start
        else {
            return SchoolDayProgress(
                start: nil,
                end: nil,
                lessonCount: 0,
                holidayName: effectiveHoliday,
                calendar: calendar
            )
        }

        return SchoolDayProgress(
            start: start,
            end: end,
            lessonCount: valid.count,
            holidayName: nil,
            calendar: calendar
        )
    }

    func phase(at now: Date) -> Phase {
        guard let start, let end, end > start else { return .noSchool }
        if now < start { return .before }
        if now >= end { return .after }
        return .during
    }

    /// 0 vor der ersten Stunde, 1 ab dem Ende der letzten Stunde. Bei freien
    /// Tagen gibt es keinen falschen Fortschritt, sondern 0.
    func fraction(at now: Date) -> Double {
        guard let start, let end, end > start else { return 0 }
        return min(1, max(0, now.timeIntervalSince(start) / end.timeIntervalSince(start)))
    }

    /// `nil` bedeutet: kein Schultag bzw. kein Unterricht.
    func percent(at now: Date) -> Int? {
        guard hasLessons else { return nil }
        return Int((fraction(at: now) * 100).rounded())
    }

    /// Kompakte Beschriftung im Ring. Freie Tage zeigen bewusst „frei“.
    func shortText(at now: Date) -> String {
        guard let percent = percent(at: now) else { return "frei" }
        return "\(percent)"
    }

    /// Kompakter Zeitrahmen für die Kopfzeile, z. B. „09:50–15:00“.
    var timeRangeText: String {
        guard let start, let end, hasLessons else { return "Heute frei" }
        return "\(timeLabel(start))–\(timeLabel(end))"
    }

    func label(at now: Date) -> String {
        if let holidayName {
            return "Schulfrei – \(holidayName)"
        }
        guard let start, let end else {
            return "Kein Unterricht heute"
        }
        let range = "\(timeLabel(start))–\(timeLabel(end))"
        switch phase(at: now) {
        case .noSchool:
            return "Kein Unterricht heute"
        case .before:
            return "Schultag: 0 % – Unterricht von \(range)"
        case .during:
            return "Schultag: \(percent(at: now) ?? 0) % – \(range)"
        case .after:
            return "Schultag: 100 % – Unterricht beendet (\(range))"
        }
    }

    private func timeLabel(_ date: Date) -> String {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", components.hour ?? 0, components.minute ?? 0)
    }
}
