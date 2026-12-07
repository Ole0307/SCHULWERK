import Foundation

/// Reine Abbildung von WebUntis-Daten auf SCHULWERK-Modelle. Kein Netzwerk,
/// kein SwiftUI – dadurch vollständig mit Mock-Daten testbar.
enum WebUntisMapper {
    struct Context {
        var subjects: [Subject]
        var teachers: [Teacher]
        var manualLessons: [Lesson]
        var syncedAt: Date
    }

    struct Output {
        var lessons: [Lesson]
        var newSubjects: [Subject]
        var newTeachers: [Teacher]
        var skippedDuplicates: Int
        var skippedWithoutSubject: Int
    }

    // MARK: - Stundenplan

    static func map(periods: [WebUntisPeriod], context: Context) -> Output {
        var subjects = context.subjects
        var teachers = context.teachers
        var newSubjects: [Subject] = []
        var newTeachers: [Teacher] = []

        var subjectIDsByExternal: [String: UUID] = [:]
        for subject in subjects {
            if let externalID = subject.externalID {
                subjectIDsByExternal[externalID] = subject.id
            }
        }
        var teacherIDsByExternal: [String: UUID] = [:]
        for teacher in teachers {
            if let externalID = teacher.externalID {
                teacherIDsByExternal[externalID] = teacher.id
            }
        }

        func subjectID(for element: WebUntisElement) -> UUID {
            let key = String(element.identifier)
            if let existing = subjectIDsByExternal[key] { return existing }

            if let match = subjects.first(where: {
                $0.name.caseInsensitiveCompare(element.fullName) == .orderedSame
                    || (!element.displayName.isEmpty && $0.shortCode.caseInsensitiveCompare(element.displayName) == .orderedSame)
            }) {
                subjectIDsByExternal[key] = match.id
                return match.id
            }

            var subject = Subject(
                name: element.fullName,
                shortCode: element.displayName,
                colorHex: SubjectPalette.next(for: subjects.count)
            )
            subject.externalID = key
            subject.lastSyncedAt = context.syncedAt
            subjects.append(subject)
            newSubjects.append(subject)
            subjectIDsByExternal[key] = subject.id
            return subject.id
        }

        func teacherID(for element: WebUntisElement) -> UUID {
            let key = String(element.identifier)
            if let existing = teacherIDsByExternal[key] { return existing }

            if let match = teachers.first(where: {
                $0.name.caseInsensitiveCompare(element.fullName) == .orderedSame
                    || (!element.displayName.isEmpty && $0.shortCode.caseInsensitiveCompare(element.displayName) == .orderedSame)
            }) {
                teacherIDsByExternal[key] = match.id
                return match.id
            }

            var teacher = Teacher(name: element.fullName, shortCode: element.displayName)
            teacher.externalID = key
            teacher.lastSyncedAt = context.syncedAt
            teachers.append(teacher)
            newTeachers.append(teacher)
            teacherIDsByExternal[key] = teacher.id
            return teacher.id
        }

        func subjectName(for id: UUID) -> String {
            subjects.first(where: { $0.id == id })?.name ?? ""
        }

        func isDuplicateOfManual(_ lesson: Lesson, lessonSubjectName: String) -> Bool {
            context.manualLessons.contains(where: { manual in
                guard manual.startMinutes == lesson.startMinutes,
                      manual.endMinutes == lesson.endMinutes else { return false }
                let sameDay: Bool
                if let manualDate = manual.date {
                    sameDay = lesson.date.map { DateKit.isSameDay($0, manualDate) } ?? false
                } else {
                    sameDay = manual.weekday == lesson.weekday
                }
                guard sameDay else { return false }
                return subjectName(for: manual.subjectID).caseInsensitiveCompare(lessonSubjectName) == .orderedSame
            })
        }

        var lessons: [Lesson] = []
        var seen = Set<String>()
        var skippedDuplicates = 0
        var skippedWithoutSubject = 0

        for (index, period) in periods.enumerated() {
            guard let day = WebUntisDateCodec.date(from: period.date.value) else { continue }
            guard let subjectElement = period.su?.first else {
                skippedWithoutSubject += 1
                continue
            }

            let subjectUUID = subjectID(for: subjectElement)
            let start = WebUntisTimeCodec.minutes(from: period.startTime.value)
            var end = WebUntisTimeCodec.minutes(from: period.endTime.value)
            if end <= start { end = start + 45 }

            let external = [
                period.lsid?.description ?? period.id?.description ?? String(index),
                String(WebUntisDateCodec.code(for: day)),
                String(period.startTime.value),
                String(period.endTime.value),
                String(subjectElement.identifier)
            ].joined(separator: "-")

            guard seen.insert(external).inserted else { continue }

            let teacherUUID = period.te?.first.map { teacherID(for: $0) }
            let room = period.ro?.first?.displayName ?? ""
            let className = (period.kl ?? []).map(\.displayName).joined(separator: ", ")
            let group = period.sg?.value ?? ""
            let kind = lessonKind(for: period)
            let name = subjectName(for: subjectUUID)

            var lesson = Lesson(
                termID: nil,
                weekday: DateKit.weekdayNumber(day),
                startMinutes: start,
                endMinutes: end,
                subjectID: subjectUUID,
                teacherID: teacherUUID,
                room: room,
                kind: kind,
                note: noteText(for: period),
                date: day,
                origin: .webUntis,
                externalID: external,
                studentGroup: group,
                className: className,
                lastSyncedAt: context.syncedAt
            )
            lesson.id = StableIdentifier.uuid(from: "webuntis|\(external)")

            if isDuplicateOfManual(lesson, lessonSubjectName: name) {
                skippedDuplicates += 1
                continue
            }

            lessons.append(lesson)
        }

        return Output(
            lessons: lessons.sorted { ($0.date ?? .distantPast, $0.startMinutes) < ($1.date ?? .distantPast, $1.startMinutes) },
            newSubjects: newSubjects,
            newTeachers: newTeachers,
            skippedDuplicates: skippedDuplicates,
            skippedWithoutSubject: skippedWithoutSubject
        )
    }

    static func lessonKind(for period: WebUntisPeriod) -> LessonKind {
        let code = period.code?.value.lowercased() ?? ""
        if code == "cancelled" { return .cancelled }

        let descriptiveText = [period.lstext?.value, period.lstype?.value, period.substText?.value]
            .compactMap { $0?.lowercased() }
            .joined(separator: " ")
        if descriptiveText.contains("block") { return .block }

        if code == "irregular" || !(period.substText?.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) {
            return .substitution
        }
        return .regular
    }

    static func noteText(for period: WebUntisPeriod) -> String {
        var parts: [String] = []
        for candidate in [period.substText?.value, period.info?.value, period.lstext?.value] {
            guard let candidate else { continue }
            let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !parts.contains(trimmed) else { continue }
            parts.append(trimmed)
        }
        if parts.isEmpty, let number = period.lsnumber?.value {
            parts.append("Stunde \(number)")
        }
        return String(parts.joined(separator: " · ").prefix(300))
    }

    // MARK: - Vertretungsplan

    static func changes(from substitutions: [WebUntisSubstitution], now: Date) -> [WebUntisChange] {
        var result: [WebUntisChange] = []
        var seen = Set<String>()

        for substitution in substitutions {
            guard let day = WebUntisDateCodec.date(from: substitution.date.value) else { continue }
            let start = WebUntisTimeCodec.minutes(from: substitution.startTime.value)
            var end = WebUntisTimeCodec.minutes(from: substitution.endTime.value)
            if end <= start { end = start + 45 }

            let kind = changeKind(for: substitution)
            let subject = substitution.su?.first?.fullName ?? ""
            let teacherElement = substitution.te?.first
            let roomElement = substitution.ro?.first
            let className = (substitution.kl ?? []).map(\.displayName).joined(separator: ", ")
            let text = substitution.txt?.value.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

            let rescheduleDay = substitution.reschedule.flatMap { WebUntisDateCodec.date(from: $0.date.value) }
            let rescheduleStart = substitution.reschedule.map { WebUntisTimeCodec.minutes(from: $0.startTime.value) }
            let rescheduleEnd = substitution.reschedule.map { WebUntisTimeCodec.minutes(from: $0.endTime.value) }

            let key = [
                substitution.type.value.lowercased(),
                String(WebUntisDateCodec.code(for: day)),
                String(substitution.startTime.value),
                String(substitution.endTime.value),
                substitution.lsid?.description ?? "0",
                substitution.su?.first.map { String($0.identifier) } ?? "0",
                roomElement.map { String($0.identifier) } ?? "0",
                teacherElement.map { String($0.identifier) } ?? "0",
                rescheduleDay.map { String(WebUntisDateCodec.code(for: $0)) } ?? ""
            ].joined(separator: "|")

            guard seen.insert(key).inserted else { continue }

            var change = WebUntisChange(
                key: key,
                kind: kind,
                date: day,
                startMinutes: start,
                endMinutes: end,
                subject: subject,
                teacher: teacherElement?.displayName ?? "",
                originalTeacher: teacherElement?.orgName ?? "",
                room: roomElement?.displayName ?? "",
                originalRoom: roomElement?.orgName ?? "",
                className: className,
                text: text,
                rescheduleDate: rescheduleDay,
                rescheduleStartMinutes: rescheduleStart,
                rescheduleEndMinutes: rescheduleEnd,
                firstSeenAt: now,
                lastSeenAt: now,
                isNew: true,
                source: .substitutionAPI
            )
            change.id = StableIdentifier.uuid(from: "webuntis-change|\(key)")
            result.append(change)
        }

        return result.sorted(by: changeSort)
    }

    static func changeKind(for substitution: WebUntisSubstitution) -> WebUntisChangeKind {
        var kind: WebUntisChangeKind
        switch substitution.type.value.lowercased() {
        case "cancel": kind = .cancelled
        case "shift": kind = .shift
        case "rmchg": kind = .roomChange
        case "rmlk": kind = .teacherChange
        case "add": kind = .added
        case "exam": kind = .exam
        case "subst": kind = .substitution
        case "free": kind = .cancelled
        default: kind = .other
        }

        if substitution.reschedule != nil, kind == .cancelled {
            kind = .shift
        }

        if kind == .substitution {
            if let room = substitution.ro?.first,
               let original = room.orgName,
               !original.isEmpty,
               original.caseInsensitiveCompare(room.displayName) != .orderedSame {
                kind = .roomChange
            } else if let teacher = substitution.te?.first,
                      let original = teacher.orgName,
                      !original.isEmpty,
                      original.caseInsensitiveCompare(teacher.displayName) != .orderedSame {
                kind = .teacherChange
            }
        }
        return kind
    }

    /// Fallback, wenn der Vertretungsplan für das Konto nicht freigegeben ist:
    /// Ausfälle und Vertretungstexte stecken bereits im Stundenplan.
    static func derivedChanges(from periods: [WebUntisPeriod], now: Date) -> [WebUntisChange] {
        var result: [WebUntisChange] = []
        var seen = Set<String>()

        for period in periods {
            guard let day = WebUntisDateCodec.date(from: period.date.value) else { continue }
            let code = period.code?.value.lowercased() ?? ""
            let substitutionText = period.substText?.value.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let isCancelled = code == "cancelled"
            let isSubstitution = code == "irregular" || !substitutionText.isEmpty
            guard isCancelled || isSubstitution else { continue }

            let start = WebUntisTimeCodec.minutes(from: period.startTime.value)
            var end = WebUntisTimeCodec.minutes(from: period.endTime.value)
            if end <= start { end = start + 45 }

            let kind: WebUntisChangeKind = isCancelled ? .cancelled : .substitution
            let subject = period.su?.first?.fullName ?? ""
            let key = [
                "timetable",
                kind.rawValue,
                String(WebUntisDateCodec.code(for: day)),
                String(period.startTime.value),
                String(period.endTime.value),
                period.su?.first.map { String($0.identifier) } ?? "0"
            ].joined(separator: "|")
            guard seen.insert(key).inserted else { continue }

            var change = WebUntisChange(
                key: key,
                kind: kind,
                date: day,
                startMinutes: start,
                endMinutes: end,
                subject: subject,
                teacher: period.te?.first?.displayName ?? "",
                room: period.ro?.first?.displayName ?? "",
                className: (period.kl ?? []).map(\.displayName).joined(separator: ", "),
                text: substitutionText,
                firstSeenAt: now,
                lastSeenAt: now,
                isNew: true,
                source: .timetable
            )
            change.id = StableIdentifier.uuid(from: "webuntis-change|\(key)")
            result.append(change)
        }

        return result.sorted(by: changeSort)
    }

    private static func changeSort(_ lhs: WebUntisChange, _ rhs: WebUntisChange) -> Bool {
        if !DateKit.isSameDay(lhs.date, rhs.date) { return lhs.date < rhs.date }
        if lhs.startMinutes != rhs.startMinutes { return lhs.startMinutes < rhs.startMinutes }
        return lhs.kind.priority < rhs.kind.priority
    }
}
