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
                substitution.su?.first.map { String($0.identifier) } ?? "0"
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

    // MARK: - Prüfungen

    struct ExamOutput {
        var exams: [Exam]
        var newSubjects: [Subject]
        var skippedDuplicates: Int
        var skippedWithoutSubject: Int
    }

    static func map(
        exams: [(exam: WebUntisExam, type: WebUntisExamType?)],
        subjects existingSubjects: [Subject],
        subjectNames: [Int: String],
        classNames: [Int: String],
        ownClassID: Int?,
        ownClassName: String,
        manualExams: [Exam],
        syncedAt: Date
    ) -> ExamOutput {
        var subjects = existingSubjects
        var newSubjects: [Subject] = []
        var subjectsByExternal: [String: UUID] = [:]
        for subject in subjects {
            if let external = subject.externalID { subjectsByExternal[external] = subject.id }
        }
        var result: [Exam] = []
        var seen = Set<Int>()
        var skippedDuplicates = 0
        var skippedWithoutSubject = 0

        for item in exams {
            let exam = item.exam
            let identifier = exam.id.value
            guard identifier > 0, seen.insert(identifier).inserted else { continue }
            guard let day = WebUntisDateCodec.date(from: exam.date.value) else { continue }

            guard let subjectRef = exam.subject, subjectRef.id > 0 else {
                skippedWithoutSubject += 1
                continue
            }
            let subjectKey = String(subjectRef.id)
            let resolvedName = [subjectRef.name, subjectRef.longName, subjectNames[subjectRef.id]]
                .compactMap { $0 }
                .first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

            let subjectID: UUID
            if let existing = subjectsByExternal[subjectKey] {
                subjectID = existing
            } else if let match = subjects.first(where: {
                guard let name = resolvedName else { return false }
                return $0.name.caseInsensitiveCompare(name) == .orderedSame
            }) {
                subjectID = match.id
                subjectsByExternal[subjectKey] = match.id
            } else if let name = resolvedName {
                var subject = Subject(
                    name: name,
                    shortCode: subjectRef.name ?? name,
                    colorHex: SubjectPalette.next(for: subjects.count)
                )
                subject.externalID = subjectKey
                subject.lastSyncedAt = syncedAt
                subjects.append(subject)
                newSubjects.append(subject)
                subjectsByExternal[subjectKey] = subject.id
                subjectID = subject.id
            } else {
                // Ohne Fachbezeichnung wird keine Prüfung erfunden.
                skippedWithoutSubject += 1
                continue
            }

            let subjectName = subjects.first(where: { $0.id == subjectID })?.name ?? ""
            let duplicateOfManual = manualExams.contains { manual in
                guard DateKit.isSameDay(manual.date, day), manual.subjectID == subjectID else { return false }
                return true
            }
            if duplicateOfManual {
                skippedDuplicates += 1
                continue
            }

            let type = item.type
            let rawName = [exam.name?.value, exam.text?.value]
                .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .first { !$0.isEmpty }
            let title = rawName ?? [type?.displayName, subjectName]
                .compactMap { $0 }
                .filter { !$0.isEmpty }
                .joined(separator: " · ")

            let start = WebUntisTimeCodec.minutes(from: exam.startTime.value)
            let rawEnd = WebUntisTimeCodec.minutes(from: exam.endTime.value)
            let end: Int? = rawEnd > start ? rawEnd : nil
            let classLabel = (exam.classes ?? [])
                .compactMap { ref -> String? in
                    if let ownClassID, ref.id == ownClassID, !ownClassName.isEmpty { return ownClassName }
                    return [ref.name, ref.longName, classNames[ref.id]].compactMap { $0 }.first { !$0.isEmpty }
                }
                .joined(separator: ", ")

            var mapped = Exam(
                title: title.isEmpty ? "Prüfung" : title,
                subjectID: subjectID,
                date: day,
                kind: examKind(for: type),
                room: exam.rooms?.first?.displayName ?? "",
                className: classLabel,
                startMinutes: start,
                endMinutes: end,
                origin: .webUntis,
                externalID: "exam-\(identifier)",
                lastSyncedAt: syncedAt
            )
            mapped.id = StableIdentifier.uuid(from: "webuntis-exam|\(identifier)")
            result.append(mapped)
        }

        return ExamOutput(
            exams: result.sorted { ($0.date, $0.startMinutes ?? 0) < ($1.date, $1.startMinutes ?? 0) },
            newSubjects: newSubjects,
            skippedDuplicates: skippedDuplicates,
            skippedWithoutSubject: skippedWithoutSubject
        )
    }

    static func examKind(for type: WebUntisExamType?) -> ExamKind {
        let text = [type?.name, type?.longName]
            .compactMap { $0?.lowercased() }
            .joined(separator: " ")
        if text.contains("projekt") { return .project }
        if text.contains("präsent") || text.contains("praesent") || text.contains("referat") { return .presentation }
        if text.contains("prüfung") || text.contains("pruefung") || text.contains("abschluss") { return .exam }
        return .classTest
    }

    // MARK: - Abwesenheiten

    struct AbsenceOutput {
        var records: [AttendanceRecord]
        var skippedDuplicates: Int
    }

    static func map(
        absences: [WebUntisAbsence],
        periods: [WebUntisPeriod],
        subjects: [Subject],
        subjectNames: [Int: String],
        manualAttendance: [AttendanceRecord],
        syncedAt: Date
    ) -> AbsenceOutput {
        var subjectIDsByExternal: [String: UUID] = [:]
        for subject in subjects {
            if let external = subject.externalID { subjectIDsByExternal[external] = subject.id }
        }
        var periodSubjects: [Int: String] = [:]
        for period in periods {
            for element in period.su ?? [] { periodSubjects[element.identifier] = element.fullName }
        }

        var records: [AttendanceRecord] = []
        var seen = Set<String>()
        var skippedDuplicates = 0

        for absence in absences {
            guard let day = WebUntisDateCodec.date(from: absence.date.value) else { continue }
            let start = WebUntisTimeCodec.minutes(from: absence.startTime.value)
            var end = WebUntisTimeCodec.minutes(from: absence.endTime.value)
            if end <= start { end = start }
            let subjectKey = absence.subjectId.map { String($0.value) } ?? "0"
            let studentKey = absence.studentId?.value.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let key = [
                "absence",
                String(WebUntisDateCodec.code(for: day)),
                String(start), String(end), subjectKey, studentKey
            ].joined(separator: "|")
            guard seen.insert(key).inserted else { continue }

            var subjectID: UUID?
            if let subjectIDValue = absence.subjectId?.value, subjectIDValue > 0 {
                subjectID = subjectIDsByExternal[String(subjectIDValue)]
                if subjectID == nil,
                   let name = [periodSubjects[subjectIDValue], subjectNames[subjectIDValue]].compactMap({ $0 }).first(where: { !$0.isEmpty }) {
                    subjectID = subjects.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame })?.id
                }
            }

            let duplicateOfManual = manualAttendance.contains { manual in
                guard DateKit.isSameDay(manual.date, day) else { return false }
                if let subjectID, let manualSubject = manual.subjectID, manualSubject != subjectID { return false }
                if let manualStart = manual.startMinutes, let manualEnd = manual.endMinutes {
                    return start < manualEnd && end > manualStart
                }
                return true
            }
            if duplicateOfManual {
                skippedDuplicates += 1
                continue
            }

            let status = absenceStatus(from: absence)
            var noteParts = ["WebUntis"]
            if let reason = absence.absenceReason?.value.trimmingCharacters(in: .whitespacesAndNewlines), !reason.isEmpty {
                noteParts.append(reason)
            }
            if let rawStatus = absence.excuseStatus?.value.trimmingCharacters(in: .whitespacesAndNewlines), !rawStatus.isEmpty {
                noteParts.append("Status: \(rawStatus)")
            }
            if let absentTime = absence.absentTime?.value, absentTime > 0 {
                noteParts.append("\(absentTime) Min. abwesend")
            }

            var record = AttendanceRecord(
                date: day,
                lessonSlot: "\(DateKit.time(start)) – \(DateKit.time(end))",
                subjectID: subjectID,
                status: status,
                note: noteParts.joined(separator: " · "),
                startMinutes: start,
                endMinutes: end > start ? end : nil,
                origin: .webUntis,
                externalID: key,
                lastSyncedAt: syncedAt
            )
            record.id = StableIdentifier.uuid(from: "webuntis|\(key)")
            records.append(record)
        }

        return AbsenceOutput(
            records: records.sorted { ($0.date, $0.startMinutes ?? 0) < ($1.date, $1.startMinutes ?? 0) },
            skippedDuplicates: skippedDuplicates
        )
    }

    /// WebUntis liefert `excuseStatus` je nach Version als Zahl oder Text.
    /// 1 bzw. „entschuldigt“ gilt als entschuldigt; 0/offen als unentschuldigt.
    static func absenceStatus(from absence: WebUntisAbsence) -> AttendanceStatus {
        let raw = (absence.excuseStatus?.value ?? absence.status?.value ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        if raw == "1" || raw.contains("excused") || raw.contains("entschuldigt") {
            return .excused
        }
        if raw == "2" || raw.contains("partial") || raw.contains("teilweise") {
            return .excused
        }
        return .unexcused
    }

    private static func changeSort(_ lhs: WebUntisChange, _ rhs: WebUntisChange) -> Bool {
        if !DateKit.isSameDay(lhs.date, rhs.date) { return lhs.date < rhs.date }
        if lhs.startMinutes != rhs.startMinutes { return lhs.startMinutes < rhs.startMinutes }
        return lhs.kind.priority < rhs.kind.priority
    }
}
