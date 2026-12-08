import Foundation

/// Ein aufbereiteter Stunden-Eintrag für die Menüleiste. Bewusst unabhängig
/// von SwiftUI, damit die Zeitlogik vollständig testbar bleibt.
struct MenuBarLesson: Identifiable, Equatable {
    var id: UUID
    var subject: String
    var room: String
    var teacher: String
    var start: Date
    var end: Date
    var isCancelled: Bool

    var startMinutes: Int { DateKit.minutesOfDay(start) }
    var endMinutes: Int { DateKit.minutesOfDay(end) }
    var timeRange: String { "\(DateKit.time(startMinutes)) – \(DateKit.time(endMinutes))" }

    init(lesson: Lesson, date: Date, subject: String, teacher: String) {
        id = lesson.id
        self.subject = subject
        room = lesson.room
        self.teacher = teacher
        start = DateKit.date(on: date, minutes: lesson.startMinutes)
        end = DateKit.date(on: date, minutes: lesson.endMinutes)
        isCancelled = lesson.kind == .cancelled
    }
}

enum MenuBarPhase: Equatable {
    case inLesson(current: MenuBarLesson, next: MenuBarLesson?)
    case breakUntil(Date, next: MenuBarLesson?)
    case beforeSchool(next: MenuBarLesson)
    case finished(nextDay: Date?, nextLesson: MenuBarLesson?)
    case noLessonsToday(nextDay: Date?, nextLesson: MenuBarLesson?)
    case noSchool(nextDay: Date?, nextLesson: MenuBarLesson?)

    var currentLesson: MenuBarLesson? {
        if case .inLesson(let current, _) = self { return current }
        return nil
    }

    var nextLesson: MenuBarLesson? {
        switch self {
        case .inLesson(_, let next): return next
        case .breakUntil(_, let next): return next
        case .beforeSchool(let next): return next
        case .finished(_, let next): return next
        case .noLessonsToday(_, let next): return next
        case .noSchool(_, let next): return next
        }
    }
}

struct MenuBarStatus: Equatable {
    var phase: MenuBarPhase
    var isSchoolDay: Bool
    var todayLessonCount: Int
    var changes: [WebUntisChange]

    var hasChanges: Bool { !changes.isEmpty }
}

enum MenuBarTimeline {
    static func status(
        now: Date,
        today: [MenuBarLesson],
        nextDay: (date: Date, lessons: [MenuBarLesson])?,
        changes: [WebUntisChange] = [],
        isSchoolDay: Bool = true
    ) -> MenuBarStatus {
        let active = today
            .filter { !$0.isCancelled && $0.start <= now && now < $0.end }
            .sorted { $0.start < $1.start }
            .first
        let upcoming = today
            .filter { !$0.isCancelled && $0.start > now }
            .sorted { $0.start < $1.start }
            .first
        let earlierEnded = today.contains { !$0.isCancelled && $0.end <= now }
        // Auch ein ausgefallener Slot beendet den Schulvormittag: Danach ist
        // Pause, nicht „Unterricht beginnt gleich“.
        let anySlotEnded = today.contains { $0.end <= now }
        let next = nextDay.flatMap { day in
            day.lessons.first(where: { !$0.isCancelled }).map { (day.date, $0) }
        }

        if let active {
            return MenuBarStatus(
                phase: .inLesson(current: active, next: upcoming),
                isSchoolDay: isSchoolDay,
                todayLessonCount: today.filter { !$0.isCancelled }.count,
                changes: changes
            )
        }

        if let upcoming {
            if anySlotEnded {
                return MenuBarStatus(
                    phase: .breakUntil(upcoming.start, next: upcoming),
                    isSchoolDay: isSchoolDay,
                    todayLessonCount: today.filter { !$0.isCancelled }.count,
                    changes: changes
                )
            }
            return MenuBarStatus(
                phase: .beforeSchool(next: upcoming),
                isSchoolDay: isSchoolDay,
                todayLessonCount: today.filter { !$0.isCancelled }.count,
                changes: changes
            )
        }

        if !isSchoolDay {
            return MenuBarStatus(
                phase: .noSchool(nextDay: next?.0, nextLesson: next?.1),
                isSchoolDay: false,
                todayLessonCount: 0,
                changes: changes
            )
        }
        if earlierEnded {
            return MenuBarStatus(
                phase: .finished(nextDay: next?.0, nextLesson: next?.1),
                isSchoolDay: true,
                todayLessonCount: today.filter { !$0.isCancelled }.count,
                changes: changes
            )
        }
        return MenuBarStatus(
            phase: .noLessonsToday(nextDay: next?.0, nextLesson: next?.1),
            isSchoolDay: true,
            todayLessonCount: 0,
            changes: changes
        )
    }

    static func build(store: SchoolStore, now: Date = Date()) -> MenuBarStatus {
        let todayLessons = store.lessons(on: now)
        let today = todayLessons.map {
            MenuBarLesson(
                lesson: $0,
                date: now,
                subject: store.subjectName($0.subjectID),
                teacher: store.teacherName($0.teacherID)
            )
        }
        let nextInstruction = store.nextInstructionDay(after: now)
        let nextDay = nextInstruction.map { day in
            (
                day.date,
                day.lessons.map {
                    MenuBarLesson(
                        lesson: $0,
                        date: day.date,
                        subject: store.subjectName($0.subjectID),
                        teacher: store.teacherName($0.teacherID)
                    )
                }
            )
        }
        return status(
            now: now,
            today: today,
            nextDay: nextDay,
            changes: store.webUntisChanges(on: now),
            isSchoolDay: store.isSchoolDay(now)
        )
    }
}
