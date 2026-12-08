import Foundation

/// Verbindung zur offiziellen WebUntis-JSON-RPC-Schnittstelle.
///
/// - Authentifizierung: `authenticate` (Benutzer, Passwort, Client-Kennung).
/// - Sitzung: `JSESSIONID`-Cookie, wird nur im Speicher gehalten und nach jeder
///   Synchronisation per `logout` freigegeben.
/// - Passwörter werden nie protokolliert und nie in Dateien geschrieben.
final class WebUntisClient: WebUntisAPI {
    private let credentials: WebUntisCredentials
    private let baseURL: URL
    private let urlSession: URLSession
    private let decoder = JSONDecoder()
    private var sessionID: String?
    /// Laufende Neuanmeldung. Parallele Anfragen teilen sich dieselbe Sitzung,
    /// statt mehrfach gleichzeitig `authenticate` aufzurufen.
    private var reauthTask: Task<WebUntisSession, Error>?

    init(credentials: WebUntisCredentials, session: URLSession? = nil) throws {
        guard let baseURL = WebUntisServer.normalizedBaseURL(from: credentials.server) else {
            throw WebUntisError.invalidServer
        }
        self.credentials = credentials
        self.baseURL = baseURL
        if let session {
            self.urlSession = session
        } else {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = 25
            configuration.timeoutIntervalForResource = 40
            configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
            // Cookies werden bewusst selbst gesetzt, damit keine Sitzung auf
            // der Platte landet.
            configuration.httpCookieAcceptPolicy = .never
            configuration.httpShouldSetCookies = false
            self.urlSession = URLSession(configuration: configuration)
        }
    }

    // MARK: - Endpunkt

    private var endpoint: URL? {
        guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else { return nil }
        components.path = "/WebUntis/jsonrpc.do"
        components.queryItems = [URLQueryItem(name: "school", value: credentials.school)]
        return components.url
    }

    // MARK: - Sitzung

    func authenticate() async throws -> WebUntisSession {
        try await renewSession()
    }

    var hasActiveSession: Bool { sessionID != nil }

    /// Meldet genau einmal neu an, auch wenn mehrere Anfragen parallel einen
    /// Sitzungsfehler melden. Die übrigen Aufrufer warten auf dieselbe Sitzung.
    private func renewSession() async throws -> WebUntisSession {
        if let reauthTask {
            WebUntisDiagnostics.log("auth ↻ wartet auf laufende Neuanmeldung")
            return try await reauthTask.value
        }
        WebUntisDiagnostics.log("auth → Neuanmeldung (single-flight) server=\(baseURL.host ?? "?") school=\(credentials.school)")
        let task = Task { [weak self] () throws -> WebUntisSession in
            guard let self else { throw WebUntisError.unauthorized }
            return try await self.login()
        }
        reauthTask = task
        defer { reauthTask = nil }
        return try await task.value
    }

    @discardableResult
    private func login() async throws -> WebUntisSession {
        let params: [String: Any] = [
            "user": credentials.username,
            "password": credentials.password,
            "client": "SCHULWERK"
        ]
        let session: WebUntisSession = try await send("authenticate", params: params, requiresSession: false)
        guard !session.sessionID.isEmpty else {
            WebUntisDiagnostics.log("auth ✕ Antwort ohne sessionId")
            throw WebUntisError.invalidCredentials(nil)
        }
        sessionID = session.sessionID
        WebUntisDiagnostics.log(
            "auth ✓ personType=\(session.personType) personId=\(session.personID) "
                + "klasseId=\(session.classID.map(String.init) ?? "–") session=\(WebUntisDiagnostics.sessionLabel(session.sessionID))"
        )
        return session
    }

    func logout() async {
        if let reauthTask {
            _ = try? await reauthTask.value
        }
        guard sessionID != nil else { return }
        WebUntisDiagnostics.log("auth → logout session=\(WebUntisDiagnostics.sessionLabel(sessionID))")
        do {
            let _: WebUntisEmptyResult = try await send("logout", params: [:], requiresSession: true)
            WebUntisDiagnostics.log("auth ✓ logout")
        } catch {
            // Ein fehlgeschlagenes Logout darf die App nicht behindern.
            WebUntisDiagnostics.log("auth ✕ logout fehlgeschlagen")
        }
        sessionID = nil
    }

    // MARK: - Daten

    func timetable(elementID: Int, elementType: Int, start: Date, end: Date) async throws -> [WebUntisPeriod] {
        let options: [String: Any] = [
            "id": WebUntisDateCodec.code(for: end),
            "element": ["id": elementID, "type": elementType, "keyType": "id"],
            "startDate": WebUntisDateCodec.code(for: start),
            "endDate": WebUntisDateCodec.code(for: end),
            "showLsText": true,
            "showStudentgroup": true,
            "showSubstText": true,
            "showInfo": true,
            "showBooking": true,
            "klasseFields": ["id", "name", "longname", "externalkey"],
            "roomFields": ["id", "name", "longname", "externalkey"],
            "subjectFields": ["id", "name", "longname", "externalkey"],
            "teacherFields": ["id", "name", "longname", "externalkey"]
        ]
        // Die offizielle Schnittstelle erwartet die Optionen unter „options“.
        // Ein flacher Zweitversuch wurde früher als „Method not found“
        // beantwortet und hat den ursprünglichen Fehler verdeckt.
        return try await call("getTimetable", params: ["options": options])
    }

    func substitutions(start: Date, end: Date) async throws -> [WebUntisSubstitution] {
        let params: [String: Any] = [
            "startDate": WebUntisDateCodec.code(for: start),
            "endDate": WebUntisDateCodec.code(for: end),
            "departmentId": 0
        ]
        return try await call("getSubstitutions", params: params)
    }

    // MARK: - Stammdaten, Prüfungen & Abwesenheiten

    func subjects() async throws -> [WebUntisElement] {
        try await call("getSubjects", params: [:])
    }

    func classes() async throws -> [WebUntisElement] {
        try await call("getKlassen", params: [:])
    }

    func examTypes() async throws -> [WebUntisExamType] {
        try await call("getExamTypes", params: [:])
    }

    func exams(examTypeID: Int, start: Date, end: Date) async throws -> [WebUntisExam] {
        let params: [String: Any] = [
            "examTypeId": examTypeID,
            "startDate": WebUntisDateCodec.code(for: start),
            "endDate": WebUntisDateCodec.code(for: end)
        ]
        return try await call("getExams", params: params)
    }

    func absences(start: Date, end: Date) async throws -> [WebUntisAbsence] {
        let options: [String: Any] = [
            "startDate": WebUntisDateCodec.code(for: start),
            "endDate": WebUntisDateCodec.code(for: end)
        ]
        // Auch hier gilt ausschließlich die dokumentierte Form unter „options“.
        let result: WebUntisAbsencesResult = try await call(
            "getTimetableWithAbsences",
            params: ["options": options]
        )
        return result.periodsWithAbsences
    }

    // MARK: - JSON-RPC

    private func call<T: Decodable>(_ method: String, params: [String: Any], allowReauthenticate: Bool = true) async throws -> T {
        do {
            return try await send(method, params: params, requiresSession: true)
        } catch WebUntisError.sessionExpired where allowReauthenticate {
            // Abgelaufene Sitzung: genau einmal neu anmelden und wiederholen.
            // Die neue Sitzung wird mit parallelen Anfragen geteilt.
            WebUntisDiagnostics.log("rpc ↻ \(method) Sitzung abgelaufen → Neuanmeldung und Wiederholung")
            _ = try await renewSession()
            return try await send(method, params: params, requiresSession: true)
        }
    }

    private func send<T: Decodable>(_ method: String, params: [String: Any], requiresSession: Bool) async throws -> T {
        guard let endpoint else { throw WebUntisError.invalidServer }

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("SCHULWERK/1.1.0 (macOS)", forHTTPHeaderField: "User-Agent")

        if requiresSession, let sessionID, !sessionID.isEmpty {
            let encodedSchool = Data(credentials.school.utf8).base64EncodedString()
            request.setValue(
                "JSESSIONID=\(sessionID); schoolname=_\(encodedSchool)",
                forHTTPHeaderField: "Cookie"
            )
        }

        WebUntisDiagnostics.log(
            "rpc → \(method) params=[\(WebUntisDiagnostics.parameterNames(params))] "
                + "session=\(requiresSession ? WebUntisDiagnostics.sessionLabel(sessionID) : "ohne") "
                + "host=\(baseURL.host ?? "?")"
        )

        let payload: [String: Any] = [
            "id": "SW-\(UUID().uuidString.prefix(8))",
            "method": method,
            "params": params,
            "jsonrpc": "2.0"
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await urlSession.data(for: request)
        } catch let error as URLError {
            throw Self.mapURLError(error)
        } catch {
            throw WebUntisError.unreachable
        }

        guard let http = response as? HTTPURLResponse else { throw WebUntisError.invalidResponse }
        WebUntisDiagnostics.log(
            "rpc ← \(method) HTTP \(http.statusCode) \(WebUntisDiagnostics.describeResponse(data, method: method))"
        )
        if http.statusCode == 429 { throw WebUntisError.rateLimited }
        if http.statusCode == 401 || http.statusCode == 403 { throw WebUntisError.unauthorized }
        guard (200...299).contains(http.statusCode) else { throw WebUntisError.http(http.statusCode) }

        do {
            return try Self.decodeResult(data: data, decoder: decoder, method: method)
        } catch let error as WebUntisError {
            WebUntisDiagnostics.log("rpc ✕ \(method) → \(error.diagnosticName)")
            throw error
        }
    }

    // MARK: - Antworten

    static func decodeResult<T: Decodable>(data: Data, decoder: JSONDecoder, method: String) throws -> T {
        guard let object = try? JSONSerialization.jsonObject(with: data),
              let root = object as? [String: Any] else {
            throw WebUntisError.invalidResponse
        }

        if let error = root["error"] as? [String: Any] {
            throw mapRPCError(error, method: method)
        }

        guard let result = root["result"] else { throw WebUntisError.invalidResponse }

        // Manche Server liefern Fehler als erfolgreiches Ergebnis mit Code.
        if let dictionary = result as? [String: Any],
           let code = dictionary["code"] as? NSNumber,
           code.intValue < 0 {
            throw mapRPCError(dictionary, method: method)
        }

        let resultData: Data
        if result is NSNull {
            resultData = Data("null".utf8)
        } else {
            resultData = (try? JSONSerialization.data(withJSONObject: result)) ?? Data("null".utf8)
        }

        do {
            return try decoder.decode(T.self, from: resultData)
        } catch {
            throw WebUntisError.invalidResponse
        }
    }

    static func mapRPCError(_ dictionary: [String: Any], method: String) -> WebUntisError {
        let code = (dictionary["code"] as? NSNumber)?.intValue ?? 0
        let message = (dictionary["message"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let lower = message.lowercased()

        if method == "authenticate" {
            let authenticationCodes: Set<Int> = [-8503, -8504, -8509, -8520]
            if authenticationCodes.contains(code)
                || lower.contains("login")
                || lower.contains("password")
                || lower.contains("passwort")
                || lower.contains("credential")
                || lower.contains("benutzer")
                || lower.contains("user") {
                return .invalidCredentials(message.isEmpty ? nil : message)
            }
            // Ein Serverfehler bei der Anmeldung ist kein falsches Passwort.
            return .server(message.isEmpty ? "Fehlercode \(code)" : message)
        }

        // WebUntis verwendet denselben Code (-8509) sowohl für abgelaufene
        // Sitzungen als auch – etwa bei Schülerkonten – für fehlende Rechte:
        // {"code":-8509,"message":"no right for getSubstitutions()"}.
        // Deshalb entscheidet zuerst der Meldungstext und erst danach der Code.
        let permissionWords = [
            "no right", "no permission", "not allowed", "forbidden",
            "permission", "berechtig", "kein recht", "nicht erlaubt",
            "not authorized"
        ]
        if permissionWords.contains(where: { lower.contains($0) }) {
            return .permissionDenied(message.isEmpty ? nil : message)
        }

        if lower.contains("password") || lower.contains("passwort") || lower.contains("credentials") {
            return .invalidCredentials(message.isEmpty ? nil : message)
        }

        // -8520 mit „not authenticated“ ist die echte abgelaufene bzw.
        // unbekannte Sitzung dieses Servers; -8509 nur dann, wenn die Meldung
        // nicht bereits als fehlendes Recht erkannt wurde.
        if code == -8509 || code == -8520
            || lower.contains("session") || lower.contains("sitzung")
            || lower.contains("not authenticated") || lower.contains("nicht angemeldet") {
            return .sessionExpired
        }

        if code == -8504 {
            return .invalidCredentials(message.isEmpty ? nil : message)
        }

        return .server(message.isEmpty ? "Fehlercode \(code)" : message)
    }

    static func mapURLError(_ error: URLError) -> WebUntisError {
        switch error.code {
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff:
            return .offline
        case .timedOut:
            return .timedOut
        case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
            return .unreachable
        case .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate,
             .serverCertificateHasUnknownRoot, .serverCertificateNotYetValid:
            return .tlsFailure
        default:
            return .unreachable
        }
    }
}

struct WebUntisEmptyResult: Decodable {
    init(from decoder: Decoder) throws {}
}

// MARK: - Schulsuche

/// Schulverzeichnis von WebUntis. Der Dienst wird von den offiziellen
/// WebUntis-Apps zur Schulsuche verwendet; die Schule kann alternativ immer
/// manuell über Server und Loginname eingetragen werden.
enum WebUntisDiscovery {
    static let endpoint = URL(string: "https://schoolsearch.webuntis.com/schoolquery2")!

    static func search(_ query: String, session: URLSession = .shared) async throws -> [WebUntisSchoolHit] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard term.count >= 2 else { return [] }

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("SCHULWERK/1.1.0 (macOS)", forHTTPHeaderField: "User-Agent")
        let payload: [String: Any] = [
            "id": "SCHULWERK",
            "jsonrpc": "2.0",
            "method": "searchSchool",
            "params": [["schoolid": 0, "search": term]]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError {
            throw WebUntisClient.mapURLError(error)
        } catch {
            throw WebUntisError.unreachable
        }

        guard let http = response as? HTTPURLResponse else { throw WebUntisError.invalidResponse }
        if http.statusCode == 429 { throw WebUntisError.rateLimited }
        guard (200...299).contains(http.statusCode) else { throw WebUntisError.http(http.statusCode) }

        guard let object = try? JSONSerialization.jsonObject(with: data),
              let root = object as? [String: Any] else {
            throw WebUntisError.invalidResponse
        }
        if let error = root["error"] as? [String: Any] {
            throw WebUntisClient.mapRPCError(error, method: "searchSchool")
        }
        guard let result = root["result"] as? [String: Any],
              let schools = result["schools"] as? [[String: Any]] else {
            return []
        }

        return schools.compactMap { entry in
            let serverValue = entry["server"] as? String
                ?? entry["serverUrl"] as? String
                ?? ""
            let login = entry["loginName"] as? String
                ?? entry["schoolName"] as? String
                ?? WebUntisServer.host(from: serverValue)
                ?? ""
            let identifier = (entry["id"] as? NSNumber)?.intValue
                ?? Int((entry["id"] as? String) ?? "")
                ?? abs(login.hashValue)
            let name = entry["displayName"] as? String
                ?? entry["name"] as? String
                ?? login
            guard !serverValue.isEmpty, !login.isEmpty else { return nil }
            return WebUntisSchoolHit(
                id: identifier,
                name: name,
                address: entry["address"] as? String ?? "",
                server: serverValue,
                loginName: login,
                schoolType: entry["schoolType"] as? String ?? ""
            )
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}
