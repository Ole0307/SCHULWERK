import Foundation

/// Zustand der Dashboard-Karte „Dein Schultag“. Die laufende bzw. nächste
/// Stunde und die Tagesphase kommen aus `MenuBarTimeline`, damit Dashboard und
/// Menüleiste dieselben Regeln für Unterricht, Pausen und Ausfälle verwenden.
enum SchoolDayDashboardPhase: Equatable {
    case noLessons
    case before
    case current
    case pause
    case finished
}

enum SchoolDayDashboardItem: Equatable {
    case lesson(MenuBarLesson)
    case pause(minutes: Int)

    var lesson: MenuBarLesson? {
        if case .lesson(let lesson) = self { return lesson }
        return nil
    }
}

struct SchoolDayDashboardModel: Equatable {
    var now: Date
    var phase: SchoolDayDashboardPhase
    var current: MenuBarLesson?
    var focus: MenuBarLesson?
    var lessons: [MenuBarLesson]
    var items: [SchoolDayDashboardItem]

    static func build(store: SchoolStore, now: Date = Date()) -> SchoolDayDashboardModel {
        let status = MenuBarTimeline.build(store: store, now: now)
        let lessons = status.todayLessons
            .filter { !$0.isCancelled }
            .sorted {
                if $0.start != $1.start { return $0.start < $1.start }
                return $0.end < $1.end
            }

        guard !lessons.isEmpty else {
            return SchoolDayDashboardModel(
                now: now,
                phase: .noLessons,
                current: nil,
                focus: nil,
                lessons: [],
                items: []
            )
        }

        let current = status.phase.currentLesson
        let focus: MenuBarLesson?
        let phase: SchoolDayDashboardPhase
        switch status.phase {
        case .inLesson(let active, _):
            phase = .current
            focus = active
        case .breakUntil(_, let next):
            phase = .pause
            focus = next
        case .beforeSchool(let next):
            phase = .before
            focus = next
        case .finished:
            phase = .finished
            focus = nil
        case .noLessonsToday, .noSchool:
            phase = .noLessons
            focus = nil
        }

        let following: [MenuBarLesson]
        if let focus,
           let index = lessons.firstIndex(where: { $0.id == focus.id }) {
            following = Array(lessons.dropFirst(index + 1))
        } else {
            following = []
        }

        var items: [SchoolDayDashboardItem] = []
        if let focus {
            var previous = focus
            for lesson in following {
                let gap = Int(lesson.start.timeIntervalSince(previous.end) / 60)
                if gap > 0 {
                    items.append(.pause(minutes: gap))
                }
                items.append(.lesson(lesson))
                previous = lesson
            }
        }

        return SchoolDayDashboardModel(
            now: now,
            phase: phase,
            current: current,
            focus: focus,
            lessons: lessons,
            items: items
        )
    }

    var followingLessonCount: Int {
        items.compactMap(\.lesson).count
    }

    func progress(at date: Date) -> Double {
        guard let focus else { return 0 }
        let duration = focus.end.timeIntervalSince(focus.start)
        guard duration > 0 else { return 1 }
        return min(1, max(0, date.timeIntervalSince(focus.start) / duration))
    }

    func remainingMinutes(at date: Date) -> Int {
        guard let focus else { return 0 }
        return max(0, Int(ceil(focus.end.timeIntervalSince(date) / 60)))
    }

    func minutesUntilFocus(at date: Date) -> Int {
        guard let focus else { return 0 }
        return max(0, Int(ceil(focus.start.timeIntervalSince(date) / 60)))
    }
}
