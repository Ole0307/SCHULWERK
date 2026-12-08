import Foundation

/// Kompakte, priorisierte Übersicht offener Dinge für das Dashboard.
/// Bewusst außerhalb der View, damit Reihenfolge und Filter testbar sind.
enum SmartOverview {
    enum Kind: String, Equatable {
        case overdue
        case dueSoon
        case exam
        case task
        case reminder
    }

    enum Target: Equatable {
        case tasks
        case homework
        case exams
        case calendar
    }

    struct Item: Identifiable, Equatable {
        var id: String
        var kind: Kind
        var title: String
        var subtitle: String
        var date: Date?
        var targetID: UUID?
        var target: Target

        var symbol: String {
            switch kind {
            case .overdue: return "exclamationmark.circle.fill"
            case .dueSoon: return "clock.badge.exclamationmark.fill"
            case .exam: return "doc.text.fill"
            case .task: return "checklist"
            case .reminder: return "bell.fill"
            }
        }
    }

    struct Summary: Equatable {
        var items: [Item]
        var hiddenCount: Int
        var openTaskCount: Int
        var overdueCount: Int
        var upcomingExamCount: Int
        var reminderCount: Int

        var totalOpenCount: Int {
            openTaskCount + upcomingExamCount + reminderCount
        }
    }

    /// `nil`, wenn nichts Offenes oder bald Relevantes existiert – dann
    /// verschwindet die Sektion vollständig.
    static func build(store: SchoolStore, now: Date = Date()) -> Summary? {
        let today = DateKit.startOfDay(now)
        let soon = DateKit.adding(days: 3, to: today)
        let week = DateKit.adding(days: 7, to: today)

        let assignments = store.data.assignments.filter { $0.status != .done }
        let overdue = assignments
            .filter { item in
                guard let due = item.dueDate else { return false }
                return due < today
            }
            .sorted { ($0.dueDate ?? today, $0.priority.sortValue) < ($1.dueDate ?? today, $1.priority.sortValue) }

        let dueSoon = assignments
            .filter { item in
                guard let due = item.dueDate else { return false }
                return due >= today && due <= soon
            }
            .sorted { ($0.dueDate ?? today, $0.priority.sortValue) < ($1.dueDate ?? today, $1.priority.sortValue) }

        let exams = store.data.exams
            .filter { $0.date >= today }
            .sorted { $0.date < $1.date }

        let reminders = store.data.events
            .filter { event in
                event.date >= today && event.date <= week
            }
            .sorted { $0.date < $1.date }

        let prioritizedIDs = Set(overdue.map(\.id))
            .union(dueSoon.map(\.id))
        let otherTasks = assignments
            .filter { !prioritizedIDs.contains($0.id) }
            .sorted { lhs, rhs in
                if lhs.priority.sortValue != rhs.priority.sortValue {
                    return lhs.priority.sortValue < rhs.priority.sortValue
                }
                return (lhs.dueDate ?? .distantFuture) < (rhs.dueDate ?? .distantFuture)
            }

        var items: [Item] = []
        var seenTitles = Set<String>()

        func append(_ item: Item) {
            let key = "\(item.title.lowercased())-\(item.date.map { DateKit.format($0, choice: .iso) } ?? "")"
            guard !seenTitles.contains(key) else { return }
            seenTitles.insert(key)
            items.append(item)
        }

        for task in overdue {
            let subject = store.subjectName(task.subjectID)
            let due = task.dueDate.map { DateKit.relativeShort($0) } ?? "überfällig"
            append(Item(
                id: "overdue-\(task.id.uuidString)",
                kind: .overdue,
                title: task.title,
                subtitle: "\(subject) · seit \(due)",
                date: task.dueDate,
                targetID: task.id,
                target: task.isHomework ? .homework : .tasks
            ))
        }

        for task in dueSoon {
            let subject = store.subjectName(task.subjectID)
            let due = task.dueDate.map { DateKit.relativeShort($0) } ?? ""
            append(Item(
                id: "soon-\(task.id.uuidString)",
                kind: .dueSoon,
                title: task.title,
                subtitle: "\(subject) · \(due)",
                date: task.dueDate,
                targetID: task.id,
                target: task.isHomework ? .homework : .tasks
            ))
        }

        for exam in exams {
            append(Item(
                id: "exam-\(exam.id.uuidString)",
                kind: .exam,
                title: exam.title,
                subtitle: "\(store.subjectName(exam.subjectID)) · \(DateKit.format(exam.date, choice: .ddMMyyyy))",
                date: exam.date,
                targetID: exam.id,
                target: .exams
            ))
        }

        for task in otherTasks {
            let subject = store.subjectName(task.subjectID)
            let due = task.dueDate.map { DateKit.relativeShort($0) } ?? "ohne Termin"
            append(Item(
                id: "task-\(task.id.uuidString)",
                kind: .task,
                title: task.title,
                subtitle: "\(subject) · \(due)",
                date: task.dueDate,
                targetID: task.id,
                target: task.isHomework ? .homework : .tasks
            ))
        }

        for event in reminders {
            append(Item(
                id: "reminder-\(event.id.uuidString)",
                kind: .reminder,
                title: event.title,
                subtitle: "\(store.subjectName(event.subjectID)) · \(DateKit.relativeShort(event.date))",
                date: event.date,
                targetID: event.id,
                target: .calendar
            ))
        }

        guard !items.isEmpty else { return nil }

        return Summary(
            items: Array(items.prefix(3)),
            hiddenCount: max(0, items.count - 3),
            openTaskCount: assignments.count,
            overdueCount: overdue.count,
            upcomingExamCount: exams.count,
            reminderCount: reminders.count
        )
    }
}
