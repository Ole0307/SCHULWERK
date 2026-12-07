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
        try await login()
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
            throw WebUntisError.invalidCredentials(nil)
        }
        sessionID = session.sessionID
        return session
    }

    func logout() async {
        guard sessionID != nil else { return }
        do {
            let _: WebUntisEmptyResult = try await send("logout", params: [:], requiresSession: true)
        } catch {
            // Ein fehlgeschlagenes Logout darf die App nicht behindern.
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
        do {
            let periods: [WebUntisPeriod] = try await call("getTimetable", params: ["options": options])
            return periods
        } catch let error as WebUntisError {
            // Manche Server erwarten die Optionen direkt statt unter „options“.
            guard !error.isNetworkIssue, !error.isAuthenticationIssue, !error.isPermissionIssue, !error.isRateLimited else {
                throw error
            }
            let periods: [WebUntisPeriod] = try await call("getTimetable", params: options)
            return periods
        }
    }

    func substitutions(start: Date, end: Date) async throws -> [WebUntisSubstitution] {
        let params: [String: Any] = [
            "startDate": WebUntisDateCodec.code(for: start),
            "endDate": WebUntisDateCodec.code(for: end),
            "departmentId": 0
        ]
        return try await call("getSubstitutions", params: params)
    }

    // MARK: - JSON-RPC

    private func call<T: Decodable>(_ method: String, params: [String: Any], allowReauthenticate: Bool = true) async throws -> T {
        do {
            return try await send(method, params: params, requiresSession: true)
        } catch WebUntisError.sessionExpired where allowReauthenticate && sessionID != nil {
            // Abgelaufene Sitzung: genau einmal neu anmelden und wiederholen.
            _ = try await login()
            return try await send(method, params: params, requiresSession: true)
        }
    }

    private func send<T: Decodable>(_ method: String, params: [String: Any], requiresSession: Bool) async throws -> T {
        guard let endpoint else { throw WebUntisError.invalidServer }

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("SCHULWERK/1.0 (macOS)", forHTTPHeaderField: "User-Agent")

        if requiresSession, let sessionID, !sessionID.isEmpty {
            let encodedSchool = Data(credentials.school.utf8).base64EncodedString()
            request.setValue(
                "JSESSIONID=\(sessionID); schoolname=_\(encodedSchool)",
                forHTTPHeaderField: "Cookie"
            )
        }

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
        if http.statusCode == 429 { throw WebUntisError.rateLimited }
        if http.statusCode == 401 || http.statusCode == 403 { throw WebUntisError.unauthorized }
        guard (200...299).contains(http.statusCode) else { throw WebUntisError.http(http.statusCode) }

        return try Self.decodeResult(data: data, decoder: decoder, method: method)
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
            return .invalidCredentials(message.isEmpty ? nil : message)
        }

        switch code {
        case -8509:
            return .sessionExpired
        case -8520, -8504:
            return .permissionDenied(message.isEmpty ? nil : message)
        default:
            break
        }

        if lower.contains("session") || lower.contains("sitzung") {
            return .sessionExpired
        }
        if lower.contains("auth") || lower.contains("login") || lower.contains("password") || lower.contains("passwort") {
            return .invalidCredentials(message.isEmpty ? nil : message)
        }
        if lower.contains("right") || lower.contains("permission") || lower.contains("berechtig") {
            return .permissionDenied(message.isEmpty ? nil : message)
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
        request.setValue("SCHULWERK/1.0 (macOS)", forHTTPHeaderField: "User-Agent")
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
