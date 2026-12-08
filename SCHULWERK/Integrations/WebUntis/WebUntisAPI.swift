import Foundation
import CryptoKit

// MARK: - Fehler

enum WebUntisError: LocalizedError, Hashable {
    case invalidCredentials(String?)
    case permissionDenied(String?)
    case sessionExpired
    case unauthorized
    case notConfigured
    case missingPassword
    case invalidServer
    case unreachable
    case timedOut
    case offline
    case tlsFailure
    case http(Int)
    case rateLimited
    case invalidResponse
    case server(String)
    case unsupported(String)

    var errorDescription: String? {
        switch self {
        case .invalidCredentials:
            return "Anmeldung fehlgeschlagen. Prüfe Schule, Server, Benutzername und Passwort."
        case .permissionDenied(let detail):
            if let detail, !detail.isEmpty {
                return "Der WebUntis-Zugang erlaubt diesen Zugriff nicht. (\(detail))"
            }
            return "Der WebUntis-Zugang erlaubt diesen Zugriff nicht."
        case .sessionExpired:
            return "Die WebUntis-Sitzung ist abgelaufen."
        case .unauthorized:
            return "WebUntis hat die Anfrage abgelehnt. Bitte Zugangsdaten prüfen."
        case .notConfigured:
            return "WebUntis ist noch nicht eingerichtet."
        case .missingPassword:
            return "Für diese Verbindung ist kein Passwort im Schlüsselbund gespeichert. Bitte erneut verbinden."
        case .invalidServer:
            return "Bitte eine gültige Schul-URL angeben, z. B. mese.webuntis.com."
        case .unreachable:
            return "Der WebUntis-Server ist nicht erreichbar. Prüfe die Schul-URL und deine Internetverbindung."
        case .timedOut:
            return "WebUntis antwortet nicht rechtzeitig. Bitte später erneut versuchen."
        case .offline:
            return "Keine Internetverbindung. Bereits synchronisierte Daten bleiben verfügbar."
        case .tlsFailure:
            return "Die sichere Verbindung zu WebUntis konnte nicht aufgebaut werden."
        case .http(let code):
            return "Der WebUntis-Server antwortete mit HTTP \(code)."
        case .rateLimited:
            return "WebUntis hat zu viele Anfragen erkannt. Bitte einige Minuten warten."
        case .invalidResponse:
            return "Die Antwort von WebUntis konnte nicht gelesen werden."
        case .server(let message):
            return message.isEmpty ? "WebUntis meldet einen Fehler." : "WebUntis: \(message)"
        case .unsupported(let feature):
            return "Diese WebUntis-Funktion wird nicht unterstützt: \(feature)"
        }
    }

    var recoverySuggestion: String? {
        switch self {
        case .invalidCredentials:
            return "Schul-Login, Server und Zugangsdaten werden von der Schule vergeben. Bei Unsicherheit im Sekretariat nachfragen."
        case .permissionDenied:
            return "WebUntis gibt Vertretungsdaten nicht für jedes Konto frei. Stundenplan und Ausfälle werden weiterhin synchronisiert."
        case .offline, .unreachable, .timedOut:
            return "Sobald die Verbindung wieder steht, synchronisiert SCHULWERK automatisch weiter."
        case .rateLimited:
            return "Das Synchronisationsintervall erhöhen, um weitere Anfragen zu vermeiden."
        default:
            return nil
        }
    }

    var isPermissionIssue: Bool {
        if case .permissionDenied = self { return true }
        return false
    }

    var isNetworkIssue: Bool {
        switch self {
        case .unreachable, .timedOut, .offline, .tlsFailure: return true
        default: return false
        }
    }

    var isAuthenticationIssue: Bool {
        switch self {
        case .invalidCredentials, .unauthorized: return true
        default: return false
        }
    }

    /// Eine abgelaufene Sitzung ist kein Bereichsfehler: Sie betrifft die
    /// gesamte Verbindung und muss zu einer neuen Anmeldung führen.
    var isSessionExpired: Bool {
        if case .sessionExpired = self { return true }
        return false
    }

    /// Fehler, bei denen eine neue Anmeldung nötig ist.
    var isSessionIssue: Bool { isSessionExpired || isAuthenticationIssue }

    var isRateLimited: Bool {
        switch self {
        case .rateLimited: return true
        case .http(let code): return code == 429
        default: return false
        }
    }
}

// MARK: - Flexible Rohwerte
//
// WebUntis-Server liefern Zahlen und Texte je nach Version als Zahl oder
// Zeichenkette. Diese Wrapper machen das Decoding robust.

struct WebUntisInt: Codable, Hashable, CustomStringConvertible {
    var value: Int

    init(_ value: Int) { self.value = value }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let int = try? container.decode(Int.self) {
            value = int
        } else if let string = try? container.decode(String.self) {
            value = Int(string.trimmingCharacters(in: .whitespaces)) ?? 0
        } else if let double = try? container.decode(Double.self) {
            value = Int(double)
        } else {
            value = 0
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(value)
    }

    var description: String { String(value) }
}

struct WebUntisText: Codable, Hashable, CustomStringConvertible {
    var value: String

    init(_ value: String) { self.value = value }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let string = try? container.decode(String.self) {
            value = string
        } else if let int = try? container.decode(Int.self) {
            value = String(int)
        } else if let list = try? container.decode([String].self) {
            value = list.joined(separator: " ")
        } else {
            value = ""
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(value)
    }

    var description: String { value }
}

// MARK: - Datum & Uhrzeit

enum WebUntisDateCodec {
    static func date(from code: Int) -> Date? {
        guard code > 1_000_000 else { return nil }
        let year = code / 10_000
        let month = (code / 100) % 100
        let day = code % 100
        guard (1...12).contains(month), (1...31).contains(day) else { return nil }
        return DateKit.calendar.date(from: DateComponents(year: year, month: month, day: day))
    }

    static func code(for date: Date) -> Int {
        let components = DateKit.calendar.dateComponents([.year, .month, .day], from: date)
        return (components.year ?? 0) * 10_000 + (components.month ?? 0) * 100 + (components.day ?? 0)
    }
}

enum WebUntisTimeCodec {
    /// WebUntis liefert „800“ oder „1345“ – daraus werden Minuten seit Mitternacht.
    static func minutes(from raw: Int) -> Int {
        guard raw >= 0 else { return 0 }
        let hour = raw / 100
        let minute = raw % 100
        guard hour <= 24, minute < 60 else { return 0 }
        return min(24 * 60, hour * 60 + minute)
    }

    static func raw(fromMinutes minutes: Int) -> Int {
        (minutes / 60) * 100 + minutes % 60
    }
}

/// Deterministische UUID aus einem stabilen Schlüssel. So behalten importierte
/// Stunden auch nach einem Neustart ihre Identität.
enum StableIdentifier {
    static func uuid(from text: String) -> UUID {
        let digest = SHA256.hash(data: Data(text.utf8))
        var bytes = Array(digest.prefix(16))
        bytes[6] = (bytes[6] & 0x0F) | 0x40
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        return bytes.withUnsafeBytes { raw in
            NSUUID(uuidBytes: raw.bindMemory(to: UInt8.self).baseAddress!) as UUID
        }
    }
}

// MARK: - DTOs

struct WebUntisElement: Codable, Hashable {
    var id: WebUntisInt
    var name: String?
    var longName: String?
    var orgID: WebUntisInt?
    var orgName: String?
    var externalKey: String?

    enum CodingKeys: String, CodingKey {
        case id, name
        case longName = "longname"
        case orgID = "orgid"
        case orgName = "orgname"
        case externalKey = "externalkey"
    }

    var identifier: Int { id.value }

    var displayName: String {
        if let name, !name.isEmpty { return name }
        if let longName, !longName.isEmpty { return longName }
        return String(id.value)
    }

    var fullName: String {
        if let longName, !longName.isEmpty { return longName }
        return displayName
    }
}

struct WebUntisPeriod: Codable, Hashable {
    var id: WebUntisInt?
    var lsid: WebUntisInt?
    var date: WebUntisInt
    var startTime: WebUntisInt
    var endTime: WebUntisInt
    var kl: [WebUntisElement]?
    var te: [WebUntisElement]?
    var su: [WebUntisElement]?
    var ro: [WebUntisElement]?
    var code: WebUntisText?
    var lstext: WebUntisText?
    var substText: WebUntisText?
    var info: WebUntisText?
    var lsnumber: WebUntisInt?
    var lstype: WebUntisText?
    var sg: WebUntisText?
    var activityType: WebUntisText?
}

struct WebUntisReschedule: Codable, Hashable {
    var date: WebUntisInt
    var startTime: WebUntisInt
    var endTime: WebUntisInt
}

struct WebUntisSubstitution: Codable, Hashable {
    var type: WebUntisText
    var lsid: WebUntisInt?
    var date: WebUntisInt
    var startTime: WebUntisInt
    var endTime: WebUntisInt
    var kl: [WebUntisElement]?
    var te: [WebUntisElement]?
    var su: [WebUntisElement]?
    var ro: [WebUntisElement]?
    var txt: WebUntisText?
    var reschedule: WebUntisReschedule?
}

/// WebUntis liefert Verweise je nach Server als reine ID oder als Objekt.
struct WebUntisRef: Codable, Hashable {
    var id: Int
    var name: String?
    var longName: String?

    init(id: Int, name: String? = nil, longName: String? = nil) {
        self.id = id
        self.name = name
        self.longName = longName
    }

    enum CodingKeys: String, CodingKey {
        case id, name
        case longName = "longname"
        case longNameCamel = "longName"
    }

    init(from decoder: Decoder) throws {
        if let value = try? decoder.singleValueContainer().decode(Int.self) {
            id = value
            return
        }
        if let value = try? decoder.singleValueContainer().decode(String.self) {
            id = Int(value) ?? 0
            return
        }
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(WebUntisInt.self, forKey: .id)?.value ?? 0
        name = try container.decodeIfPresent(String.self, forKey: .name)
        longName = try container.decodeIfPresent(String.self, forKey: .longName)
            ?? (try container.decodeIfPresent(String.self, forKey: .longNameCamel))
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encodeIfPresent(name, forKey: .name)
        try container.encodeIfPresent(longName, forKey: .longName)
    }

    var displayName: String {
        if let name, !name.isEmpty { return name }
        if let longName, !longName.isEmpty { return longName }
        return String(id)
    }
}

struct WebUntisExamType: Codable, Hashable, Identifiable {
    var id: WebUntisInt
    var name: String?
    var longName: String?

    var identifier: Int { id.value }
    var displayName: String {
        if let longName, !longName.isEmpty { return longName }
        if let name, !name.isEmpty { return name }
        return "Prüfungstyp \(id.value)"
    }
}

struct WebUntisExam: Codable, Hashable {
    var id: WebUntisInt
    var classes: [WebUntisRef]?
    var teachers: [WebUntisRef]?
    var students: [WebUntisRef]?
    var subject: WebUntisRef?
    var rooms: [WebUntisRef]?
    var date: WebUntisInt
    var startTime: WebUntisInt
    var endTime: WebUntisInt
    var name: WebUntisText?
    var text: WebUntisText?
}

/// Antwort von `getTimetableWithAbsences`. Die offizielle Spezifikation nennt
/// `periodsWithAbsences`; ältere Server liefern gelegentlich direkt ein Array.
struct WebUntisAbsencesResult: Decodable {
    var periodsWithAbsences: [WebUntisAbsence]

    enum CodingKeys: String, CodingKey { case periodsWithAbsences }

    init(from decoder: Decoder) throws {
        if let container = try? decoder.container(keyedBy: CodingKeys.self) {
            periodsWithAbsences = try container.decodeIfPresent([WebUntisAbsence].self, forKey: .periodsWithAbsences) ?? []
        } else {
            let single = try decoder.singleValueContainer()
            periodsWithAbsences = try single.decode([WebUntisAbsence].self)
        }
    }
}

struct WebUntisAbsence: Codable, Hashable {
    var date: WebUntisInt
    var startTime: WebUntisInt
    var endTime: WebUntisInt
    var studentId: WebUntisText?
    var subjectId: WebUntisInt?
    var teacherIds: [WebUntisRef]?
    var studentGroup: WebUntisText?
    var status: WebUntisText?
    var absenceReason: WebUntisText?
    var absentTime: WebUntisInt?
    var excuseStatus: WebUntisText?
    var user: WebUntisText?
    var checked: WebUntisText?
    var invalid: WebUntisText?
}

// MARK: - Schnittstelle

/// Kapselt die offizielle WebUntis-JSON-RPC-Schnittstelle. Tests verwenden
/// eine Mock-Implementierung, damit keine echten Zugangsdaten nötig sind.
protocol WebUntisAPI: AnyObject {
    func authenticate() async throws -> WebUntisSession
    func logout() async
    func timetable(elementID: Int, elementType: Int, start: Date, end: Date) async throws -> [WebUntisPeriod]
    func substitutions(start: Date, end: Date) async throws -> [WebUntisSubstitution]
    func subjects() async throws -> [WebUntisElement]
    func classes() async throws -> [WebUntisElement]
    func examTypes() async throws -> [WebUntisExamType]
    func exams(examTypeID: Int, start: Date, end: Date) async throws -> [WebUntisExam]
    func absences(start: Date, end: Date) async throws -> [WebUntisAbsence]
}
