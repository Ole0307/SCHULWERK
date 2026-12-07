import Foundation

struct WebUntisSyncOutcome {
    var summary: WebUntisSyncSummary
    var changes: [WebUntisChange]
    var warnings: [String]
    var lessonsImported: Int
    var skippedDuplicates: Int
}

/// Führt eine vollständige Synchronisation durch: Stundenplan laden, optional
/// Vertretungsplan laden, Daten abbilden, mit dem lokalen Bestand zusammenführen.
///
/// Grundsätze:
/// - Nur Datensätze mit Herkunft `.webUntis` werden ersetzt.
/// - Manuelle Einträge bleiben unangetastet und verhindern doppelte Importe.
/// - Schlägt der Abruf fehl, bleibt der lokale Bestand unverändert.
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
        guard let element = Self.timetableElement(for: session) else {
            throw WebUntisError.unsupported("Das Konto ist weder einer Klasse noch einer Person zugeordnet.")
        }

        let monday = DateKit.startOfWeek(now, mondayFirst: true)
        let windowStart = DateKit.adding(days: -21, to: monday)
        let windowEnd = DateKit.adding(days: 84, to: monday)

        // 1. Stundenplan (inkl. Vertretungen, Ausfälle, Blockunterricht)
        let periods = try await api.timetable(
            elementID: element.id,
            elementType: element.type,
            start: windowStart,
            end: windowEnd
        )

        // 2. Vertretungsplan – optional. Fehlende Rechte dürfen die
        //    Stundenplan-Synchronisation nicht verhindern.
        var substitutions: [WebUntisSubstitution] = []
        var changesSource: WebUntisChangesSource = .timetable
        var warnings: [String] = []

        do {
            substitutions = try await api.substitutions(
                start: DateKit.adding(days: -3, to: now),
                end: DateKit.adding(days: 28, to: now)
            )
            changesSource = .substitutionAPI
        } catch let error as WebUntisError {
            if error.isPermissionIssue {
                warnings.append("Der offizielle Vertretungsplan ist für dieses Konto nicht freigegeben. Ausfälle und Vertretungstexte werden aus dem Stundenplan übernommen.")
            } else if error.isNetworkIssue {
                warnings.append("Der Vertretungsplan konnte nicht geladen werden. Der Stundenplan wurde aktualisiert; zuletzt bekannte Vertretungen bleiben erhalten.")
            } else {
                warnings.append("Vertretungsplan nicht verfügbar: \(error.localizedDescription)")
            }
        } catch {
            warnings.append("Vertretungsplan nicht verfügbar: \(error.localizedDescription)")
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

        // 3. Abbilden
        let context = WebUntisMapper.Context(
            subjects: store.data.subjects,
            teachers: store.data.teachers,
            manualLessons: store.data.lessons.filter { $0.origin == .manual },
            syncedAt: now
        )
        let mapped = WebUntisMapper.map(periods: periods, context: context)
        if mapped.skippedWithoutSubject > 0 {
            warnings.append("\(mapped.skippedWithoutSubject) Stundenplaneinträge ohne Fach wurden übersprungen.")
        }
        let incomingChanges = changesSource == .substitutionAPI
            ? WebUntisMapper.changes(from: substitutions, now: now)
            : WebUntisMapper.derivedChanges(from: periods, now: now)

        // 4. Zusammenführen
        var state = store.data.webUntis ?? WebUntisState()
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
        } else {
            // Stundenplan-Fallback: zuletzt bekannte offizielle Meldungen
            // behalten, abgeleitete Änderungen aktualisieren.
            let derivedKeys = Set(incomingChanges.map(\.key))
            mergedChanges = previousChanges.filter { change in
                change.date >= cutoff
                    && (change.source == .substitutionAPI || (change.date >= today && derivedKeys.contains(change.key)))
            }
            let existingKeys = Set(mergedChanges.map(\.key))
            mergedChanges += incomingChanges.filter { !existingKeys.contains($0.key) }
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

        // 5. In den Store schreiben (nur WebUntis-Herkunft ersetzen)
        store.update { data in
            let existingSubjectIDs = Set(data.subjects.map(\.id))
            for subject in mapped.newSubjects where !existingSubjectIDs.contains(subject.id) {
                data.subjects.append(subject)
            }
            let existingTeacherIDs = Set(data.teachers.map(\.id))
            for teacher in mapped.newTeachers where !existingTeacherIDs.contains(teacher.id) {
                data.teachers.append(teacher)
            }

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

            data.webUntis = state
        }

        // 6. Zustand fortschreiben
        state = store.data.webUntis ?? state
        state.isConnected = true
        state.status = .ready
        state.lastSyncAt = now
        state.lastSuccessfulSyncAt = now
        state.lastError = nil
        state.lastErrorAt = nil
        state.changes = mergedChanges
        state.changesSource = changesSource
        state.changesFetchedAt = now
        state.permissionNote = warnings.first
        state.timetableWindowStart = rangeStart
        state.timetableWindowEnd = rangeEnd
        state.timetableUpdatedAt = now
        if let classID = session.classID { state.classID = classID }
        if session.personID > 0 { state.personID = session.personID }
        if session.personType > 0 { state.personType = session.personType }

        let summary = WebUntisSyncSummary(
            syncedAt: now,
            lessonsImported: mapped.lessons.count,
            lessonsSkippedAsDuplicates: mapped.skippedDuplicates,
            changesFound: mergedChanges.count,
            newChanges: newChangeCount,
            changesSource: changesSource,
            durationSeconds: Date().timeIntervalSince(startedAt),
            warnings: warnings
        )
        state.lastSummary = summary

        var logMessage = "\(mapped.lessons.count) Stunden · \(mergedChanges.count) Änderungen"
        if newChangeCount > 0 {
            logMessage += " · \(newChangeCount) neu"
        }
        state.syncHistory.insert(
            WebUntisSyncLogEntry(
                date: now,
                isSuccess: true,
                lessons: mapped.lessons.count,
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
            lessonsImported: mapped.lessons.count,
            skippedDuplicates: mapped.skippedDuplicates
        )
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
