import Foundation

// MARK: - Zustand & Einstellungen

enum WebUntisConnectionStatus: String, Codable, Hashable {
    case notConfigured
    case ready
    case syncing
    case failed

    var title: String {
        switch self {
        case .notConfigured: return "Nicht verbunden"
        case .ready: return "Verbunden"
        case .syncing: return "Synchronisiert …"
        case .failed: return "Fehler"
        }
    }
}

enum WebUntisChangesSource: String, Codable, Hashable {
    case notFetched
    case substitutionAPI
    case timetable

    var title: String {
        switch self {
        case .notFetched: return "Noch nicht geladen"
        case .substitutionAPI: return "Vertretungsplan"
        case .timetable: return "Stundenplan"
        }
    }
}

struct WebUntisSyncSummary: Codable, Hashable {
    var syncedAt: Date
    var lessonsImported: Int
    var lessonsSkippedAsDuplicates: Int
    var changesFound: Int
    var newChanges: Int
    var changesSource: WebUntisChangesSource
    var durationSeconds: Double
    var warnings: [String] = []
    /// Optional, damit ältere gespeicherte Zusammenfassungen weiter laden.
    var examsImported: Int?
    var absencesImported: Int?

    var headline: String {
        var parts = ["\(lessonsImported) \(lessonsImported == 1 ? "Stunde" : "Stunden")"]
        parts.append("\(changesFound) \(changesFound == 1 ? "Änderung" : "Änderungen")")
        return parts.joined(separator: " · ")
    }
}

struct WebUntisSyncLogEntry: Codable, Hashable, Identifiable {
    var id = UUID()
    var date: Date
    var isSuccess: Bool
    var lessons: Int
    var changes: Int
    var newChanges: Int
    var message: String
}

struct WebUntisState: Codable, Hashable {
    // Zugang (ohne Passwort – das liegt ausschließlich im Schlüsselbund)
    var server = ""
    var school = ""
    var username = ""
    var schoolDisplayName = ""
    var personType: Int?
    var personID: Int?
    var classID: Int?
    var isConnected = false
    /// Schlüssel des im Schlüsselbund hinterlegten Passworts. Enthält kein
    /// Passwort, nur Server/Schule/Benutzer zur sicheren Zuordnung.
    var credentialKey: String?

    // Synchronisation
    var syncOnLaunch = true
    var autoSyncEnabled = true
    var syncIntervalMinutes = 15

    // Optionale Synchronisationsbereiche. Optionale Speicherfelder halten
    // bestehende Daten aus früheren Versionen kompatibel.
    var timetableSyncSetting: Bool?
    var substitutionsSyncSetting: Bool?
    var examsSyncSetting: Bool?
    var absencesSyncSetting: Bool?

    var syncTimetableEnabled: Bool { timetableSyncSetting ?? true }
    var syncSubstitutionsEnabled: Bool { substitutionsSyncSetting ?? true }
    var syncExamsEnabled: Bool { examsSyncSetting ?? true }
    var syncAbsencesEnabled: Bool { absencesSyncSetting ?? false }
    var status: WebUntisConnectionStatus = .notConfigured
    var lastSyncAt: Date?
    var lastSuccessfulSyncAt: Date?
    /// Zeitpunkt der letzten erfolgreichen Anmeldung. Belegt, dass die
    /// Zugangsdaten vom Server akzeptiert wurden – unabhängig davon, ob eine
    /// spätere Synchronisation oder ein einzelner Bereich scheitert.
    var authenticatedAt: Date?
    var lastError: String?
    var lastErrorAt: Date?

    // Vertretungen
    var changes: [WebUntisChange] = []
    var changesSource: WebUntisChangesSource = .notFetched
    var changesFetchedAt: Date?
    /// Nur echte Berechtigungsfehler einzelner Bereiche (z. B. gesperrter
    /// Vertretungsplan) – niemals abgelaufene Sitzungen.
    var permissionNote: String?
    /// Alle Berechtigungshinweise, falls mehrere Bereiche gesperrt sind.
    var permissionNotes: [String]?
    /// Nicht berechtigungsbedingte Warnungen des letzten Laufs (Netzwerk,
    /// fehlgeschlagene optionale Bereiche).
    var syncWarnings: [String]?

    var lastSummary: WebUntisSyncSummary?
    var syncHistory: [WebUntisSyncLogEntry] = []
    var timetableWindowStart: Date?
    var timetableWindowEnd: Date?
    var timetableUpdatedAt: Date?
    var examsUpdatedAt: Date?
    var absencesUpdatedAt: Date?

    var isConfigured: Bool {
        !school.trimmingCharacters(in: .whitespaces).isEmpty
            && !server.trimmingCharacters(in: .whitespaces).isEmpty
            && !username.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var serverHost: String {
        WebUntisServer.host(from: server) ?? server
    }

    var personRoleLabel: String {
        switch personType {
        case 5: return "Schüler:in"
        case 2: return "Lehrkraft"
        case 1: return "Verwaltung"
        default: return "WebUntis-Konto"
        }
    }

    var nextSyncAt: Date? {
        guard isConfigured, autoSyncEnabled else { return nil }
        guard let base = lastSuccessfulSyncAt ?? lastSyncAt else { return nil }
        let interval = TimeInterval(max(5, syncIntervalMinutes) * 60)
        return base.addingTimeInterval(interval)
    }

}

/// Anzeigezustand der Verbindung. Bewusst getrennt von `isConnected`, damit
/// eine fehlgeschlagene Synchronisation nicht weiter als „Verbunden“ gilt.
enum WebUntisConnectionBadge: Equatable {
    case syncing
    case failed
    case connected
    case disconnected

    var title: String {
        switch self {
        case .syncing: return "Synchronisiert …"
        case .failed: return "Fehler"
        case .connected: return "Verbunden"
        case .disconnected: return "Nicht verbunden"
        }
    }
}

extension WebUntisState {
    /// „Verbunden“ erscheint nur, wenn der letzte Lauf tatsächlich
    /// funktioniert hat. Ein Fehler oder eine abgelaufene Sitzung hat Vorrang.
    func badge(isSyncing: Bool) -> WebUntisConnectionBadge {
        if isSyncing { return .syncing }
        if status == .failed || lastError != nil { return .failed }
        return isConnected ? .connected : .disconnected
    }

    var hasStoredCredentials: Bool { isConfigured && credentialKey != nil }
}

// MARK: - Vertretungen

enum WebUntisChangeKind: String, Codable, CaseIterable, Identifiable, Hashable {
    case cancelled
    case substitution
    case roomChange
    case teacherChange
    case shift
    case added
    case exam
    case other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cancelled: return "Unterrichtsausfall"
        case .substitution: return "Vertretung"
        case .roomChange: return "Raumänderung"
        case .teacherChange: return "Lehrkraftwechsel"
        case .shift: return "Stundenverschiebung"
        case .added: return "Zusätzliche Stunde"
        case .exam: return "Prüfung"
        case .other: return "Änderung"
        }
    }

    var shortTitle: String {
        switch self {
        case .cancelled: return "Ausfall"
        case .substitution: return "Vertretung"
        case .roomChange: return "Raum"
        case .teacherChange: return "Lehrkraft"
        case .shift: return "Verschoben"
        case .added: return "Zusätzlich"
        case .exam: return "Prüfung"
        case .other: return "Info"
        }
    }

    var symbol: String {
        switch self {
        case .cancelled: return "xmark.octagon.fill"
        case .substitution: return "arrow.triangle.swap"
        case .roomChange: return "door.left.hand.open"
        case .teacherChange: return "person.crop.circle.badge.exclamationmark"
        case .shift: return "clock.badge.exclamationmark"
        case .added: return "plus.circle.fill"
        case .exam: return "doc.text.fill"
        case .other: return "info.circle.fill"
        }
    }

    /// Rang für die Sortierung: Ausfälle zuerst.
    var priority: Int {
        switch self {
        case .cancelled: return 0
        case .shift: return 1
        case .roomChange: return 2
        case .teacherChange: return 3
        case .added: return 4
        case .exam: return 5
        case .substitution: return 6
        case .other: return 7
        }
    }
}

struct WebUntisChange: Codable, Hashable, Identifiable {
    var id = UUID()
    var key: String
    var kind: WebUntisChangeKind
    var date: Date
    var startMinutes: Int
    var endMinutes: Int
    var subject: String = ""
    var teacher: String = ""
    var originalTeacher: String = ""
    var room: String = ""
    var originalRoom: String = ""
    var className: String = ""
    var text: String = ""
    var rescheduleDate: Date?
    var rescheduleStartMinutes: Int?
    var rescheduleEndMinutes: Int?
    var firstSeenAt: Date
    var lastSeenAt: Date
    var isNew = false
    var source: WebUntisChangesSource = .substitutionAPI

    var timeRange: String {
        "\(DateKit.time(startMinutes)) – \(DateKit.time(endMinutes))"
    }

    /// Kurzfassung für Dashboard und Liste, z. B.
    /// „Raumänderung: LF10 findet in Raum 204 statt.“
    var headline: String {
        switch kind {
        case .cancelled:
            return "\(subject.isEmpty ? "Unterricht" : subject) entfällt"
        case .roomChange:
            if !room.isEmpty {
                return "\(subject.isEmpty ? "Unterricht" : subject) findet in Raum \(room) statt"
            }
            return "Raumänderung\(subject.isEmpty ? "" : ": \(subject)")"
        case .teacherChange:
            return "\(subject.isEmpty ? "Unterricht" : subject) bei \(teacher.isEmpty ? "anderer Lehrkraft" : teacher)"
        case .substitution:
            return "Vertretung\(subject.isEmpty ? "" : " in \(subject)")\(teacher.isEmpty ? "" : " bei \(teacher)")"
        case .shift:
            return "\(subject.isEmpty ? "Unterricht" : subject) verschoben"
        case .added:
            return "Zusätzliche Stunde\(subject.isEmpty ? "" : ": \(subject)")"
        case .exam:
            return "Prüfung\(subject.isEmpty ? "" : ": \(subject)")"
        case .other:
            return subject.isEmpty ? "Änderung im Stundenplan" : "Änderung: \(subject)"
        }
    }

    /// Ausführlicher Text mit alten und neuen Werten.
    var detail: String {
        var parts: [String] = []
        if kind == .roomChange {
            if !originalRoom.isEmpty, !room.isEmpty, originalRoom != room {
                parts.append("Raum \(originalRoom) → \(room)")
            } else if !room.isEmpty {
                parts.append("Raum \(room)")
            }
        }
        if !teacher.isEmpty, originalTeacher.isEmpty == false, teacher != originalTeacher {
            parts.append("\(originalTeacher) → \(teacher)")
        }
        if kind == .shift, let rescheduleDate {
            let time = rescheduleStartMinutes.map { DateKit.time($0) } ?? ""
            parts.append("neu: \(DateKit.format(rescheduleDate, choice: .ddMMyyyy))\(time.isEmpty ? "" : ", \(time)")")
        }
        if !className.isEmpty { parts.append(className) }
        if !text.isEmpty { parts.append(text) }
        return parts.joined(separator: " · ")
    }

    var rescheduleLabel: String? {
        guard kind == .shift, let rescheduleDate else { return nil }
        let time = rescheduleStartMinutes.map { DateKit.time($0) } ?? ""
        return "\(DateKit.format(rescheduleDate, choice: .ddMMyyyy))\(time.isEmpty ? "" : " · \(time)")"
    }
}

// MARK: - Verbindung

struct WebUntisSession: Codable, Hashable {
    var sessionID: String
    var personType: Int
    var personID: Int
    var classID: Int?

    enum CodingKeys: String, CodingKey {
        case sessionID = "sessionId"
        case personType
        case personID = "personId"
        case classID = "klasseId"
    }

    init(sessionID: String, personType: Int, personID: Int, classID: Int? = nil) {
        self.sessionID = sessionID
        self.personType = personType
        self.personID = personID
        self.classID = classID
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        sessionID = try container.decodeIfPresent(String.self, forKey: .sessionID) ?? ""
        personType = try container.decodeIfPresent(WebUntisInt.self, forKey: .personType)?.value ?? 0
        personID = try container.decodeIfPresent(WebUntisInt.self, forKey: .personID)?.value ?? 0
        classID = try container.decodeIfPresent(WebUntisInt.self, forKey: .classID)?.value
    }
}

struct WebUntisCredentials: Hashable {
    var server: String
    var school: String
    var username: String
    var password: String

    /// Stabiler Schlüssel für den Schlüsselbund. Enthält bewusst kein Passwort.
    var secretKey: String {
        let host = WebUntisServer.host(from: server) ?? server
        return "webuntis|\(host.lowercased())|\(school.lowercased())|\(username.lowercased())"
    }

    var normalizedServer: String {
        WebUntisServer.normalizedBaseURL(from: server)?.absoluteString ?? server
    }
}

struct WebUntisConnectionInfo: Hashable {
    var server: String
    var school: String
    var schoolDisplayName: String
    var personRole: String
    var personID: Int
    var classID: Int?
    var lessonsToday: Int?
    var warning: String?
}

struct WebUntisSchoolHit: Identifiable, Hashable {
    var id: Int
    var name: String
    var address: String
    var server: String
    var loginName: String
    var schoolType: String

    var serverURL: String {
        WebUntisServer.normalizedBaseURL(from: server)?.absoluteString ?? server
    }
}

enum WebUntisServer {
    /// Akzeptiert „mese“, „mese.webuntis.com“ oder eine vollständige Schul-URL.
    /// Erzwingt HTTPS – Zugangsdaten werden niemals unverschlüsselt übertragen.
    static func normalizedBaseURL(from raw: String) -> URL? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if !text.contains("://") {
            text = text.contains(".") ? "https://\(text)" : "https://\(text).webuntis.com"
        }
        guard var components = URLComponents(string: text), let host = components.host, !host.isEmpty else {
            return nil
        }
        components.scheme = "https"
        components.path = ""
        components.query = nil
        components.fragment = nil
        components.user = nil
        components.password = nil
        return components.url
    }

    static func host(from raw: String) -> String? {
        normalizedBaseURL(from: raw)?.host
    }

    static func schoolName(from raw: String) -> String? {
        guard let components = URLComponents(string: raw.contains("://") ? raw : "https://\(raw)") else { return nil }
        return components.queryItems?.first(where: { $0.name.lowercased() == "school" })?.value
    }
}
