import Foundation

struct WebUntisSyncOutcome {
    var summary: WebUntisSyncSummary
    var changes: [WebUntisChange]
    var warnings: [String]
    var lessonsImported: Int
    var skippedDuplicates: Int
}

/// Führt eine vollständige Synchronisation durch: Stundenplan, Vertretungen,
/// Prüfungen und optional Abwesenheiten laden, abbilden und mit dem lokalen
/// Bestand zusammenführen.
///
/// Grundsätze:
/// - Nur Datensätze mit Herkunft `.webUntis` werden ersetzt.
/// - Manuelle Einträge bleiben unangetastet und verhindern doppelte Importe.
/// - Schlägt der Abruf eines optionalen Bereichs fehl, bleiben dessen lokale
///   Daten erhalten; der Fehler wird als Warnung ausgewiesen.
@MainActor
final class WebUntisSyncEngine {
    private let api: any WebUntisAPI
    private let store: SchoolStore

    init(api: any WebUntisAPI, store: SchoolStore) {
        self.api = api
        self.store = store
    }

    func sync(session: WebUntisSession, now: Date = Date()) async throws -> WebUntisSyncOutcome {
        let startedAt = Date()
        var state = store.data.webUntis ?? WebUntisState()
        let options = (
            timetable: state.syncTimetableEnabled,
            substitutions: state.syncSubstitutionsEnabled,
            exams: state.syncExamsEnabled,
            absences: state.syncAbsencesEnabled
        )
        guard options.timetable || options.substitutions || options.exams || options.absences else {
            throw WebUntisError.unsupported("In den Einstellungen ist kein Synchronisationsbereich aktiviert.")
        }

        let element = Self.timetableElement(for: session)
        var warnings: [String] = []
        var permissionNotes: [String] = []
        if options.timetable, element == nil {
            warnings.append("Das WebUntis-Konto ist weder einer Klasse noch einer Person zugeordnet. Der Stundenplan wurde übersprungen.")
        }

        let monday = DateKit.startOfWeek(now, mondayFirst: true)
        let windowStart = DateKit.adding(days: -21, to: monday)
        let windowEnd = DateKit.adding(days: 84, to: monday)
        let examStart = DateKit.adding(days: -45, to: monday)
        let examEnd = DateKit.adding(days: 180, to: monday)
        let absenceStart = DateKit.adding(days: -60, to: now)
        let absenceEnd = DateKit.adding(days: 30, to: now)

        // 1. Stundenplan – nur wenn aktiviert. Ein Fehler in einem Bereich
        //    blockiert die übrigen Bereiche nicht. Netzwerk- und
        //    Sitzungsfehler betreffen jedoch die gesamte Verbindung und werden
        //    weitergereicht, damit der Aufrufer neu anmelden bzw. wiederholen
        //    kann.
        var periods: [WebUntisPeriod] = []
        var timetableSyncSucceeded = false
        if options.timetable, let element {
            WebUntisDiagnostics.log("sync · Stundenplan element=\(element.id) type=\(element.type)")
            do {
                periods = try await api.timetable(
                    elementID: element.id,
                    elementType: element.type,
                    start: windowStart,
                    end: windowEnd
                )
                timetableSyncSucceeded = true
                WebUntisDiagnostics.log("sync ✓ Stundenplan \(periods.count) Einträge")
            } catch let error as WebUntisError {
                WebUntisDiagnostics.log("sync ✕ Stundenplan \(error.diagnosticName)")
                if error.isSessionIssue || error.isNetworkIssue { throw error }
                if error.isPermissionIssue {
                    permissionNotes.append("Der Stundenplan ist für dieses Konto nicht freigegeben." + Self.permissionDetail(error))
                } else {
                    warnings.append("Der Stundenplan konnte nicht geladen werden: \(error.localizedDescription)")
                }
            } catch {
                warnings.append("Der Stundenplan konnte nicht geladen werden: \(error.localizedDescription)")
            }
        }

        // 2. Vertretungsplan – optional. Fehlende Rechte dürfen die übrige
        //    Synchronisation nicht verhindern.
        var substitutions: [WebUntisSubstitution] = []
        var changesSource: WebUntisChangesSource = .notFetched

        if options.substitutions {
            WebUntisDiagnostics.log("sync · Vertretungsplan")
            do {
                substitutions = try await api.substitutions(
                    start: DateKit.adding(days: -3, to: now),
                    end: DateKit.adding(days: 28, to: now)
                )
                changesSource = .substitutionAPI
                WebUntisDiagnostics.log("sync ✓ Vertretungsplan \(substitutions.count) Einträge")
            } catch let error as WebUntisError {
                WebUntisDiagnostics.log("sync ✕ Vertretungsplan \(error.diagnosticName)")
                // Sitzung und Netzwerk betreffen alle Bereiche: neu anmelden
                // bzw. den Lauf scheitern lassen – nicht als fehlende
                // Berechtigung des Vertretungsplans ausweisen.
                if error.isSessionIssue || error.isNetworkIssue { throw error }
                if error.isPermissionIssue {
                    permissionNotes.append("Der offizielle Vertretungsplan ist für dieses Konto nicht freigegeben. Ausfälle und Vertretungstexte werden aus dem Stundenplan übernommen." + Self.permissionDetail(error))
                } else {
                    warnings.append("Der Vertretungsplan konnte nicht geladen werden: \(error.localizedDescription)")
                }
            } catch {
                warnings.append("Vertretungsplan nicht verfügbar: \(error.localizedDescription)")
            }
        }

        if timetableSyncSucceeded, changesSource != .substitutionAPI {
            changesSource = .timetable
        }

        // Der Vertretungsplan kann schulweite Meldungen enthalten. Für die
        // eigene Klasse relevant sind Einträge ohne Klassenangabe sowie alle,
        // die die eigene Klasse nennen.
        if let classID = session.classID {
            substitutions = substitutions.filter { substitution in
                guard let classes = substitution.kl, !classes.isEmpty else { return true }
                return classes.contains { $0.identifier == classID }
            }
        }

        // 3. Prüfungen – nur wenn aktiviert. Der Typ wird pro Abruf mitgeführt,
        //    weil getExams einen Prüfungstyp voraussetzt.
        var examItems: [(exam: WebUntisExam, type: WebUntisExamType?)] = []
        var examSyncSucceeded = false
        var subjectNames: [Int: String] = [:]
        var classNames: [Int: String] = [:]
        for period in periods {
            for classElement in period.kl ?? [] { classNames[classElement.identifier] = classElement.fullName }
            for subjectElement in period.su ?? [] { subjectNames[subjectElement.identifier] = subjectElement.fullName }
        }

        if options.exams {
            WebUntisDiagnostics.log("sync · Prüfungen")
            do {
                let types = try await api.examTypes()
                if types.isEmpty {
                    let exams = try await api.exams(examTypeID: 0, start: examStart, end: examEnd)
                    examItems = exams.map { ($0, nil) }
                } else {
                    var collected: [(exam: WebUntisExam, type: WebUntisExamType?)] = []
                    for type in types {
                        let exams = try await api.exams(examTypeID: type.identifier, start: examStart, end: examEnd)
                        collected.append(contentsOf: exams.map { ($0, type) })
                    }
                    examItems = collected
                }
                examSyncSucceeded = true
                WebUntisDiagnostics.log("sync ✓ Prüfungen \(examItems.count) Einträge, \(types.count) Typen")
            } catch let error as WebUntisError {
                WebUntisDiagnostics.log("sync ✕ Prüfungen \(error.diagnosticName)")
                if error.isSessionIssue || error.isNetworkIssue { throw error }
                if error.isPermissionIssue {
                    permissionNotes.append("Prüfungen sind für dieses Konto nicht freigegeben." + Self.permissionDetail(error))
                } else {
                    warnings.append("Prüfungen konnten nicht synchronisiert werden: \(error.localizedDescription)")
                }
            } catch {
                warnings.append("Prüfungen konnten nicht synchronisiert werden: \(error.localizedDescription)")
            }

            if let masterSubjects = try? await api.subjects() {
                for subject in masterSubjects { subjectNames[subject.identifier] = subject.fullName }
            }
            if let masterClasses = try? await api.classes() {
                for item in masterClasses { classNames[item.identifier] = item.fullName }
            }
        }

        // 4. Abwesenheiten – optional und ausschließlich lesend.
        var absenceRecords: [AttendanceRecord] = []
        var absenceSyncSucceeded = false
        if options.absences {
            WebUntisDiagnostics.log("sync · Abwesenheiten")
            do {
                let absences = try await api.absences(start: absenceStart, end: absenceEnd)
                let map = WebUntisMapper.map(
                    absences: absences,
                    periods: periods,
                    subjects: store.data.subjects,
                    subjectNames: subjectNames,
                    manualAttendance: store.data.attendance.filter { $0.origin == .manual },
                    syncedAt: now
                )
                absenceRecords = map.records
                if map.skippedDuplicates > 0 {
                    warnings.append("\(map.skippedDuplicates) Abwesenheit(en) wurden wegen vorhandener manueller Einträge nicht importiert.")
                }
                absenceSyncSucceeded = true
                WebUntisDiagnostics.log("sync ✓ Abwesenheiten \(absences.count) Einträge")
            } catch let error as WebUntisError {
                WebUntisDiagnostics.log("sync ✕ Abwesenheiten \(error.diagnosticName)")
                if error.isSessionIssue || error.isNetworkIssue { throw error }
                if error.isPermissionIssue {
                    permissionNotes.append("Abwesenheiten sind für dieses Konto nicht freigegeben." + Self.permissionDetail(error))
                } else {
                    warnings.append("Abwesenheiten konnten nicht synchronisiert werden: \(error.localizedDescription)")
                }
            } catch {
                warnings.append("Abwesenheiten konnten nicht synchronisiert werden: \(error.localizedDescription)")
            }
        }

        // 5. Stundenplan abbilden
        let context = WebUntisMapper.Context(
            subjects: store.data.subjects,
            teachers: store.data.teachers,
            manualLessons: store.data.lessons.filter { $0.origin == .manual },
            syncedAt: now
        )
        let mapped: WebUntisMapper.Output? = options.timetable
            ? WebUntisMapper.map(periods: periods, context: context)
            : nil
        if let mapped, mapped.skippedWithoutSubject > 0 {
            warnings.append("\(mapped.skippedWithoutSubject) Stundenplaneinträge ohne Fach wurden übersprungen.")
        }

        let mappedExams = WebUntisMapper.map(
            exams: examItems,
            subjects: store.data.subjects,
            subjectNames: subjectNames,
            classNames: classNames,
            ownClassID: session.classID,
            ownClassName: store.activeClass?.name ?? "",
            manualExams: store.data.exams.filter { $0.origin == .manual },
            syncedAt: now
        )
        if examSyncSucceeded, mappedExams.skippedWithoutSubject > 0 {
            warnings.append("\(mappedExams.skippedWithoutSubject) Prüfung(en) ohne auflösbares Fach wurden übersprungen.")
        }
        if examSyncSucceeded, mappedExams.skippedDuplicates > 0 {
            warnings.append("\(mappedExams.skippedDuplicates) Prüfung(en) wurden wegen vorhandener manueller Einträge nicht importiert.")
        }

        let incomingChanges: [WebUntisChange]
        if changesSource == .substitutionAPI {
            incomingChanges = WebUntisMapper.changes(from: substitutions, now: now)
        } else if changesSource == .timetable {
            incomingChanges = WebUntisMapper.derivedChanges(from: periods, now: now)
        } else {
            incomingChanges = []
        }

        // 6. Zusammenführen
        let previousChanges = state.changes
        let today = DateKit.startOfDay(now)
        let cutoff = DateKit.adding(days: -14, to: today)
        let incomingKeys = Set(incomingChanges.map(\.key))

        var mergedChanges: [WebUntisChange]
        if changesSource == .substitutionAPI {
            // Der offizielle Vertretungsplan ist die Wahrheit: nicht mehr
            // gemeldete, zukünftige Änderungen verschwinden.
            mergedChanges = incomingChanges
            mergedChanges += previousChanges.filter {
                !incomingKeys.contains($0.key) && $0.date < today && $0.date >= cutoff
            }
        } else if changesSource == .timetable {
            // Stundenplan-Fallback: zuletzt bekannte offizielle Meldungen
            // behalten, abgeleitete Änderungen aktualisieren.
            let derivedKeys = Set(incomingChanges.map(\.key))
            mergedChanges = previousChanges.filter { change in
                change.date >= cutoff
                    && (change.source == .substitutionAPI || (change.date >= today && derivedKeys.contains(change.key)))
            }
            let existingKeys = Set(mergedChanges.map(\.key))
            mergedChanges += incomingChanges.filter { !existingKeys.contains($0.key) }
        } else {
            mergedChanges = previousChanges.filter { $0.date >= cutoff }
        }

        mergedChanges.removeAll { $0.date < cutoff }

        // Identität und „neu“-Status aus dem vorherigen Stand übernehmen.
        for index in mergedChanges.indices {
            if let previous = previousChanges.first(where: { $0.key == mergedChanges[index].key }) {
                mergedChanges[index].id = previous.id
                mergedChanges[index].firstSeenAt = previous.firstSeenAt
                mergedChanges[index].isNew = previous.isNew && DateKit.daysBetween(previous.firstSeenAt, now) <= 1
            } else {
                mergedChanges[index].isNew = true
            }
        }

        mergedChanges.sort { lhs, rhs in
            if !DateKit.isSameDay(lhs.date, rhs.date) { return lhs.date < rhs.date }
            if lhs.startMinutes != rhs.startMinutes { return lhs.startMinutes < rhs.startMinutes }
            return lhs.kind.priority < rhs.kind.priority
        }

        let newChangeCount = mergedChanges.filter { $0.isNew && $0.date >= today }.count
        let rangeStart = DateKit.startOfDay(windowStart)
        let rangeEnd = DateKit.startOfDay(windowEnd)
        let examRangeStart = DateKit.startOfDay(examStart)
        let examRangeEnd = DateKit.startOfDay(examEnd)
        let absenceRangeStart = DateKit.startOfDay(absenceStart)
        let absenceRangeEnd = DateKit.startOfDay(absenceEnd)

        // 7. In den Store schreiben (nur WebUntis-Herkunft ersetzen)
        store.update { data in
            var existingSubjectIDs = Set(data.subjects.map(\.id))
            let newSubjects = (mapped?.newSubjects ?? []) + mappedExams.newSubjects
            for subject in newSubjects where !existingSubjectIDs.contains(subject.id) {
                data.subjects.append(subject)
                existingSubjectIDs.insert(subject.id)
            }
            let existingTeacherIDs = Set(data.teachers.map(\.id))
            for teacher in mapped?.newTeachers ?? [] where !existingTeacherIDs.contains(teacher.id) {
                data.teachers.append(teacher)
            }

            if let mapped {
                data.lessons.removeAll { lesson in
                    guard lesson.origin == .webUntis, let date = lesson.date else { return false }
                    return date >= rangeStart && date <= rangeEnd
                }

                var knownExternalIDs = Set(data.lessons.compactMap(\.externalID))
                for lesson in mapped.lessons {
                    guard let externalID = lesson.externalID else {
                        data.lessons.append(lesson)
                        continue
                    }
                    guard !knownExternalIDs.contains(externalID) else { continue }
                    data.lessons.append(lesson)
                    knownExternalIDs.insert(externalID)
                }
            }

            if examSyncSucceeded {
                data.exams.removeAll { exam in
                    guard exam.origin == .webUntis else { return false }
                    return exam.date >= examRangeStart && exam.date <= examRangeEnd
                }
                var knownExamIDs = Set(data.exams.compactMap(\.externalID))
                for exam in mappedExams.exams {
                    guard let externalID = exam.externalID else {
                        data.exams.append(exam)
                        continue
                    }
                    guard !knownExamIDs.contains(externalID) else { continue }
                    data.exams.append(exam)
                    knownExamIDs.insert(externalID)
                }
            }

            if absenceSyncSucceeded {
                data.attendance.removeAll { record in
                    guard record.origin == .webUntis else { return false }
                    return record.date >= absenceRangeStart && record.date <= absenceRangeEnd
                }
                var knownAbsenceIDs = Set(data.attendance.compactMap(\.externalID))
                for record in absenceRecords {
                    guard let externalID = record.externalID else {
                        data.attendance.append(record)
                        continue
                    }
                    guard !knownAbsenceIDs.contains(externalID) else { continue }
                    data.attendance.append(record)
                    knownAbsenceIDs.insert(externalID)
                }
            }

            data.webUntis = state
        }

        // 8. Zustand fortschreiben
        state = store.data.webUntis ?? state
        state.isConnected = true
        state.status = .ready
        state.lastSyncAt = now
        state.lastSuccessfulSyncAt = now
        state.lastError = nil
        state.lastErrorAt = nil
        let effectiveSource: WebUntisChangesSource = changesSource == .notFetched ? state.changesSource : changesSource
        state.changes = mergedChanges
        state.changesSource = effectiveSource
        state.changesFetchedAt = now
        state.permissionNote = permissionNotes.first
        state.permissionNotes = permissionNotes.isEmpty ? nil : permissionNotes
        state.syncWarnings = warnings.isEmpty ? nil : warnings
        state.timetableWindowStart = timetableSyncSucceeded ? rangeStart : state.timetableWindowStart
        state.timetableWindowEnd = timetableSyncSucceeded ? rangeEnd : state.timetableWindowEnd
        if timetableSyncSucceeded { state.timetableUpdatedAt = now }
        if examSyncSucceeded { state.examsUpdatedAt = now }
        if absenceSyncSucceeded { state.absencesUpdatedAt = now }
        if let classID = session.classID { state.classID = classID }
        if session.personID > 0 { state.personID = session.personID }
        if session.personType > 0 { state.personType = session.personType }

        let summary = WebUntisSyncSummary(
            syncedAt: now,
            lessonsImported: mapped?.lessons.count ?? 0,
            lessonsSkippedAsDuplicates: mapped?.skippedDuplicates ?? 0,
            changesFound: mergedChanges.count,
            newChanges: newChangeCount,
            changesSource: effectiveSource,
            durationSeconds: Date().timeIntervalSince(startedAt),
            warnings: permissionNotes + warnings,
            examsImported: examSyncSucceeded ? mappedExams.exams.count : nil,
            absencesImported: absenceSyncSucceeded ? absenceRecords.count : nil
        )
        state.lastSummary = summary

        var logMessage = "\(mapped?.lessons.count ?? 0) Stunden · \(mergedChanges.count) Änderungen"
        if let exams = summary.examsImported { logMessage += " · \(exams) Prüfungen" }
        if let absences = summary.absencesImported, absences > 0 { logMessage += " · \(absences) Abwesenheiten" }
        if newChangeCount > 0 {
            logMessage += " · \(newChangeCount) neu"
        }
        state.syncHistory.insert(
            WebUntisSyncLogEntry(
                date: now,
                isSuccess: true,
                lessons: mapped?.lessons.count ?? 0,
                changes: mergedChanges.count,
                newChanges: newChangeCount,
                message: logMessage
            ),
            at: 0
        )
        if state.syncHistory.count > 30 {
            state.syncHistory.removeLast(state.syncHistory.count - 30)
        }

        var activity: Activity?
        if newChangeCount > 0 {
            activity = Activity(
                text: "WebUntis: \(newChangeCount) neue Vertretung\(newChangeCount == 1 ? "" : "en") erkannt",
                symbol: "exclamationmark.triangle.fill"
            )
        }

        store.update { data in
            data.webUntis = state
            if let activity {
                data.activities.insert(activity, at: 0)
                if data.activities.count > 250 {
                    data.activities.removeLast(data.activities.count - 250)
                }
            }
        }

        return WebUntisSyncOutcome(
            summary: summary,
            changes: mergedChanges,
            warnings: warnings,
            lessonsImported: mapped?.lessons.count ?? 0,
            skippedDuplicates: mapped?.skippedDuplicates ?? 0
        )
    }

    /// Nur echte Berechtigungsfehler liefern einen Meldungstext des Servers
    /// (z. B. „no right for getSubstitutions()“). Sitzungsfehler werden hier
    /// nie angehängt.
    private static func permissionDetail(_ error: WebUntisError) -> String {
        if case .permissionDenied(let detail) = error,
           let detail, !detail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return " (Server: \(detail))"
        }
        return ""
    }

    static func timetableElement(for session: WebUntisSession) -> (id: Int, type: Int)? {
        if let classID = session.classID, classID > 0 {
            return (classID, 1)
        }
        if session.personType == 5, session.personID > 0 {
            return (session.personID, 5)
        }
        if session.personType == 2, session.personID > 0 {
            return (session.personID, 2)
        }
        return nil
    }
}
