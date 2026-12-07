import XCTest
@testable import SCHULWERK

// MARK: - Mocks

final class MockWebUntisAPI: WebUntisAPI {
    var session = WebUntisSession(sessionID: "SESSION-1", personType: 5, personID: 4711, classID: 12)
    var periods: [WebUntisPeriod] = []
    var substitutions: [WebUntisSubstitution] = []

    var authenticateError: WebUntisError?
    var timetableError: WebUntisError?
    var substitutionsError: WebUntisError?

    private(set) var authenticateCount = 0
    private(set) var logoutCount = 0
    private(set) var timetableRequests: [(elementID: Int, elementType: Int, start: Date, end: Date)] = []

    func authenticate() async throws -> WebUntisSession {
        authenticateCount += 1
        if let authenticateError { throw authenticateError }
        return session
    }

    func logout() async {
        logoutCount += 1
    }

    func timetable(elementID: Int, elementType: Int, start: Date, end: Date) async throws -> [WebUntisPeriod] {
        timetableRequests.append((elementID, elementType, start, end))
        if let timetableError { throw timetableError }
        return periods
    }

    func substitutions(start: Date, end: Date) async throws -> [WebUntisSubstitution] {
        if let substitutionsError { throw substitutionsError }
        return substitutions
    }
}

// MARK: - URLProtocol für echte Client-Tests

final class MockURLProtocol: URLProtocol {
    static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?
    private static let lock = NSLock()

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.lock.lock()
        let handler = Self.handler
        Self.lock.unlock()
        guard let handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.unknown))
            return
        }
        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}

    static func bodyData(_ request: URLRequest) -> Data? {
        if let data = request.httpBody { return data }
        guard let stream = request.httpBodyStream else { return nil }
        stream.open()
        defer { stream.close() }
        var data = Data()
        let size = 4096
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: size)
        defer { buffer.deallocate() }
        while stream.hasBytesAvailable {
            let read = stream.read(buffer, maxLength: size)
            if read <= 0 { break }
            data.append(buffer, count: read)
        }
        return data
    }
}

// MARK: - Tests

final class WebUntisTests: XCTestCase {

    // MARK: Helfer

    private func makeStore() -> SchoolStore {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("schulwerk-webuntis-\(UUID().uuidString)", isDirectory: true)
        let store = SchoolStore(directory: directory)
        store.data = SchoolData()
        return store
    }

    @MainActor
    private func makeCoordinator(
        api: MockWebUntisAPI,
        password: String = "streng-geheim"
    ) -> (store: SchoolStore, coordinator: WebUntisCoordinator, secrets: MemorySecretStore) {
        let store = makeStore()
        var state = WebUntisState()
        state.server = "https://mese.webuntis.com"
        state.school = "mese"
        state.username = "max.mustermann"
        state.schoolDisplayName = "Berufsschule Mitte"
        state.isConnected = true
        state.status = .ready
        store.update { $0.webUntis = state }

        let secrets = MemorySecretStore()
        let credentials = WebUntisCredentials(server: state.server, school: state.school, username: state.username, password: password)
        try? secrets.set(password, for: credentials.secretKey)
        let coordinator = WebUntisCoordinator(store: store, secrets: secrets, apiFactory: { _ in api })
        coordinator.refreshStoredPasswordState()
        return (store, coordinator, secrets)
    }

    private var monday: Date { DateKit.startOfWeek(Date(), mondayFirst: true) }

    @MainActor
    private func assertSync(_ coordinator: WebUntisCoordinator, file: StaticString = #filePath, line: UInt = #line) async {
        let success = await coordinator.syncNow(manual: true, force: true)
        XCTAssertTrue(success, "Synchronisation sollte erfolgreich sein", file: file, line: line)
    }

    @MainActor
    private func assertSyncFails(_ coordinator: WebUntisCoordinator, file: StaticString = #filePath, line: UInt = #line) async {
        let success = await coordinator.syncNow(manual: true, force: true)
        XCTAssertFalse(success, "Synchronisation sollte fehlschlagen", file: file, line: line)
    }

    private func makePeriod(
        day: Date,
        start: Int = 800,
        end: Int = 930,
        subjectID: Int = 101,
        subjectName: String = "LF10",
        subjectLong: String = "Lernfeld 10",
        teacherID: Int = 201,
        teacherName: String = "MUE",
        teacherLong: String = "Müller",
        roomID: Int = 301,
        room: String = "204",
        className: String = "FISI 12a",
        group: String? = nil,
        code: String? = nil,
        substText: String? = nil
    ) -> WebUntisPeriod {
        WebUntisPeriod(
            id: nil,
            lsid: WebUntisInt(900 + start),
            date: WebUntisInt(WebUntisDateCodec.code(for: day)),
            startTime: WebUntisInt(start),
            endTime: WebUntisInt(end),
            kl: [WebUntisElement(id: WebUntisInt(12), name: className, longName: className, orgID: nil, orgName: nil, externalKey: nil)],
            te: [WebUntisElement(id: WebUntisInt(teacherID), name: teacherName, longName: teacherLong, orgID: nil, orgName: nil, externalKey: nil)],
            su: [WebUntisElement(id: WebUntisInt(subjectID), name: subjectName, longName: subjectLong, orgID: nil, orgName: nil, externalKey: nil)],
            ro: [WebUntisElement(id: WebUntisInt(roomID), name: room, longName: room, orgID: nil, orgName: nil, externalKey: nil)],
            code: code.map(WebUntisText.init),
            lstext: nil,
            substText: substText.map(WebUntisText.init),
            info: nil,
            lsnumber: WebUntisInt(3),
            lstype: nil,
            sg: group.map(WebUntisText.init),
            activityType: nil
        )
    }

    private func makeSubstitution(
        type: String,
        day: Date,
        start: Int = 800,
        end: Int = 930,
        subject: String = "LF10",
        teacher: String = "MUE",
        originalTeacher: String? = nil,
        room: String = "204",
        originalRoom: String? = nil,
        text: String = "",
        reschedule: WebUntisReschedule? = nil
    ) -> WebUntisSubstitution {
        WebUntisSubstitution(
            type: WebUntisText(type),
            lsid: WebUntisInt(500),
            date: WebUntisInt(WebUntisDateCodec.code(for: day)),
            startTime: WebUntisInt(start),
            endTime: WebUntisInt(end),
            kl: [WebUntisElement(id: WebUntisInt(12), name: "FISI 12a", longName: "FISI 12a", orgID: nil, orgName: nil, externalKey: nil)],
            te: [WebUntisElement(id: WebUntisInt(201), name: teacher, longName: teacher, orgID: nil, orgName: originalTeacher, externalKey: nil)],
            su: [WebUntisElement(id: WebUntisInt(101), name: "LF10", longName: "Lernfeld 10", orgID: nil, orgName: nil, externalKey: nil)],
            ro: [WebUntisElement(id: WebUntisInt(301), name: room, longName: room, orgID: nil, orgName: originalRoom, externalKey: nil)],
            txt: WebUntisText(text),
            reschedule: reschedule
        )
    }

    // MARK: Authentifizierung & Client

    func testServerNormalizationAndSchoolParsing() {
        XCTAssertEqual(WebUntisServer.normalizedBaseURL(from: "mese")?.absoluteString, "https://mese.webuntis.com")
        XCTAssertEqual(WebUntisServer.normalizedBaseURL(from: "mese.webuntis.com")?.host, "mese.webuntis.com")
        XCTAssertEqual(
            WebUntisServer.normalizedBaseURL(from: "http://mese.webuntis.com/WebUntis/?school=meine-schule")?.absoluteString,
            "https://mese.webuntis.com"
        )
        XCTAssertEqual(WebUntisServer.schoolName(from: "https://mese.webuntis.com/WebUntis/?school=meine-schule"), "meine-schule")
        XCTAssertNil(WebUntisServer.normalizedBaseURL(from: "   "))
    }

    func testClientAuthenticatesAndRetriesExpiredSession() async throws {
        let credentials = WebUntisCredentials(server: "mese", school: "mese", username: "max", password: "geheim")
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: configuration)
        let client = try WebUntisClient(credentials: credentials, session: session)

        var authenticateCount = 0
        var timetableCount = 0
        var cookieHeader = ""

        MockURLProtocol.handler = { request in
            let body = (try? JSONSerialization.jsonObject(with: MockURLProtocol.bodyData(request) ?? Data())) as? [String: Any]
            let method = body?["method"] as? String ?? ""
            let json: String
            switch method {
            case "authenticate":
                authenticateCount += 1
                json = #"{"jsonrpc":"2.0","id":"1","result":{"sessionId":"ABC","personType":5,"personId":99,"klasseId":7}}"#
            case "getTimetable":
                timetableCount += 1
                cookieHeader = request.value(forHTTPHeaderField: "Cookie") ?? ""
                if timetableCount == 1 {
                    json = #"{"jsonrpc":"2.0","id":"2","error":{"code":-8509,"message":"Session expired"}}"#
                } else {
                    json = #"{"jsonrpc":"2.0","id":"3","result":[{"lsid":1,"date":20261207,"startTime":800,"endTime":930,"su":[{"id":11,"name":"LF10","longname":"Lernfeld 10"}],"ro":[{"id":13,"name":"204"}],"code":"cancelled"}]}"#
                }
            default:
                json = #"{"jsonrpc":"2.0","id":"4","result":{}}"#
            }
            return (
                HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!,
                Data(json.utf8)
            )
        }
        defer { MockURLProtocol.handler = nil }

        let info = try await client.authenticate()
        XCTAssertEqual(info.sessionID, "ABC")
        XCTAssertEqual(info.classID, 7)

        let today = Date()
        let periods = try await client.timetable(elementID: 7, elementType: 1, start: today, end: today)
        XCTAssertEqual(periods.count, 1)
        XCTAssertEqual(periods.first?.code?.value, "cancelled")
        XCTAssertEqual(periods.first?.su?.first?.fullName, "Lernfeld 10")
        XCTAssertEqual(authenticateCount, 2, "Abgelaufene Sitzung muss genau einmal neu angemeldet werden")
        XCTAssertTrue(cookieHeader.contains("JSESSIONID=ABC"))
        await client.logout()
    }

    func testClientMapsInvalidCredentials() async throws {
        let credentials = WebUntisCredentials(server: "mese", school: "mese", username: "max", password: "falsch")
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        let client = try WebUntisClient(credentials: credentials, session: URLSession(configuration: configuration))

        MockURLProtocol.handler = { request in
            let body = #"{"jsonrpc":"2.0","id":"1","result":{"code":-8520,"message":"invalid credentials"}}"#
            return (
                HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!,
                Data(body.utf8)
            )
        }
        defer { MockURLProtocol.handler = nil }

        do {
            _ = try await client.authenticate()
            XCTFail("Anmeldung hätte fehlschlagen müssen")
        } catch let error as WebUntisError {
            guard case .invalidCredentials = error else {
                return XCTFail("Erwartet: invalidCredentials, erhalten: \(error)")
            }
        }
    }

    // MARK: Stundenplan & Duplikate

    @MainActor
    func testSyncImportsTimetableWithoutDuplicates() async {
        let api = MockWebUntisAPI()
        let day1 = monday
        let day2 = DateKit.adding(days: 1, to: monday)
        api.periods = [
            makePeriod(day: day1, start: 800, end: 930, group: "Gruppe A"),
            makePeriod(day: day2, start: 1000, end: 1130, subjectID: 102, subjectName: "LF11", subjectLong: "Lernfeld 11", room: "B 2.01")
        ]
        let (store, coordinator, _) = makeCoordinator(api: api)

        await assertSync(coordinator)
        await assertSync(coordinator)

        XCTAssertEqual(store.webUntisImportedLessonCount, 2)
        XCTAssertEqual(Set(store.webUntisImportedLessons.compactMap(\.externalID)).count, 2)
        XCTAssertEqual(store.data.subjects.filter { $0.externalID != nil }.count, 2)
        XCTAssertEqual(store.data.teachers.filter { $0.externalID != nil }.count, 1)

        let first = store.webUntisImportedLessons.first { DateKit.isSameDay($0.date ?? .distantPast, day1) }
        XCTAssertEqual(first?.room, "204")
        XCTAssertEqual(first?.studentGroup, "Gruppe A")
        XCTAssertEqual(first?.className, "FISI 12a")
        XCTAssertEqual(first?.origin, .webUntis)
        XCTAssertEqual(store.teacherName(first?.teacherID), "Müller")
        XCTAssertEqual(store.subjectName(first?.subjectID), "Lernfeld 10")

        XCTAssertEqual(api.timetableRequests.first?.elementType, 1, "Bei vorhandener Klasse wird die Klasse synchronisiert")
        XCTAssertEqual(api.timetableRequests.first?.elementID, 12)
        XCTAssertEqual(store.webUntisState.lastSummary?.lessonsImported, 2)
        XCTAssertEqual(store.webUntisState.changesSource, .substitutionAPI)
        XCTAssertNotNil(store.webUntisState.lastSuccessfulSyncAt)
        XCTAssertTrue(store.schoolWeekdays.contains(DateKit.weekdayNumber(day1)))
    }

    @MainActor
    func testManualLessonIsNeverOverwrittenAndBlocksDuplicateImport() async {
        let api = MockWebUntisAPI()
        api.periods = [makePeriod(day: monday, start: 800, end: 930)]

        let (store, coordinator, _) = makeCoordinator(api: api)
        var subject = Subject(name: "Lernfeld 10", shortCode: "LF10")
        subject.sortIndex = 0
        let manual = Lesson(
            weekday: DateKit.weekdayNumber(monday),
            startMinutes: 8 * 60,
            endMinutes: 9 * 60 + 30,
            subjectID: subject.id,
            room: "Raum 111"
        )
        store.update { data in
            data.subjects.append(subject)
            data.lessons.append(manual)
        }

        await assertSync(coordinator)
        XCTAssertEqual(store.data.lessons.filter { $0.origin == .manual }.count, 1)
        XCTAssertEqual(store.data.lessons.first(where: { $0.id == manual.id })?.room, "Raum 111")
        XCTAssertEqual(store.webUntisImportedLessonCount, 0)
        XCTAssertEqual(store.webUntisState.lastSummary?.lessonsSkippedAsDuplicates, 1)
    }

    @MainActor
    func testTimetableCodesAndStudentGroupMapping() async {
        let api = MockWebUntisAPI()
        api.periods = [
            makePeriod(day: monday, start: 800, end: 930, code: "cancelled"),
            makePeriod(day: monday, start: 1000, end: 1130, code: "irregular", substText: "Vertretung bei Frau Schmidt")
        ]
        let (store, coordinator, _) = makeCoordinator(api: api)
        await assertSync(coordinator)

        let lessons = store.webUntisImportedLessons.sorted { $0.startMinutes < $1.startMinutes }
        XCTAssertEqual(lessons.count, 2)
        XCTAssertEqual(lessons.first?.kind, .cancelled)
        XCTAssertEqual(lessons.last?.kind, .substitution)
        XCTAssertEqual(lessons.last?.note, "Vertretung bei Frau Schmidt")
    }

    // MARK: Vertretungsplan

    @MainActor
    func testSubstitutionsAreMappedAndStayStableAcrossSyncs() async {
        let api = MockWebUntisAPI()
        let day = Date()
        let reschedule = WebUntisReschedule(
            date: WebUntisInt(WebUntisDateCodec.code(for: DateKit.adding(days: 1, to: day))),
            startTime: WebUntisInt(1000),
            endTime: WebUntisInt(1130)
        )
        api.substitutions = [
            makeSubstitution(type: "cancel", day: day, start: 800, end: 930, text: "Lehrkraft erkrankt"),
            makeSubstitution(type: "rmchg", day: day, start: 1000, end: 1130, room: "204", originalRoom: "102"),
            makeSubstitution(type: "cancel", day: day, start: 1200, end: 1330, reschedule: reschedule)
        ]
        let (store, coordinator, _) = makeCoordinator(api: api)

        await assertSync(coordinator)
        let firstSnapshot = store.webUntisState.changes
        XCTAssertEqual(firstSnapshot.count, 3)
        XCTAssertTrue(firstSnapshot.allSatisfy(\.isNew))

        let kinds = Set(firstSnapshot.map(\.kind))
        XCTAssertTrue(kinds.contains(.cancelled))
        XCTAssertTrue(kinds.contains(.roomChange))
        XCTAssertTrue(kinds.contains(.shift))

        let roomChange = firstSnapshot.first { $0.kind == .roomChange }
        XCTAssertEqual(roomChange?.room, "204")
        XCTAssertEqual(roomChange?.originalRoom, "102")
        XCTAssertTrue(roomChange?.headline.contains("Raum 204") == true)
        XCTAssertTrue(roomChange?.detail.contains("102 → 204") == true)

        let firstSeen = roomChange?.firstSeenAt
        await assertSync(coordinator)
        let secondSnapshot = store.webUntisState.changes
        XCTAssertEqual(secondSnapshot.count, 3, "Erneutes Synchronisieren darf keine Duplikate erzeugen")
        XCTAssertEqual(secondSnapshot.first { $0.kind == .roomChange }?.firstSeenAt, firstSeen)
        XCTAssertEqual(Set(secondSnapshot.map(\.id)).count, 3)
    }

    @MainActor
    func testWithdrawnSubstitutionDisappearsOnNextSync() async {
        let api = MockWebUntisAPI()
        api.substitutions = [makeSubstitution(type: "cancel", day: Date())]
        let (store, coordinator, _) = makeCoordinator(api: api)

        await assertSync(coordinator)
        XCTAssertEqual(store.webUntisState.changes.count, 1)

        api.substitutions = []
        await assertSync(coordinator)
        XCTAssertEqual(store.webUntisState.changes.count, 0)
    }

    @MainActor
    func testPermissionDeniedFallsBackToTimetableChanges() async {
        let api = MockWebUntisAPI()
        api.substitutionsError = .permissionDenied("no right for substitutions")
        api.periods = [
            makePeriod(day: monday, start: 800, end: 930, code: "cancelled", substText: "Entfall")
        ]
        let (store, coordinator, _) = makeCoordinator(api: api)

        await assertSync(coordinator)
        XCTAssertEqual(store.webUntisState.changesSource, .timetable)
        XCTAssertEqual(store.webUntisState.changes.count, 1)
        XCTAssertEqual(store.webUntisState.changes.first?.kind, .cancelled)
        XCTAssertEqual(store.webUntisState.changes.first?.source, .timetable)
        XCTAssertNotNil(store.webUntisState.permissionNote)
        XCTAssertEqual(store.webUntisImportedLessonCount, 1)
    }

    // MARK: Fehler & Offline

    @MainActor
    func testFailedSyncKeepsLocalDataIntact() async {
        let api = MockWebUntisAPI()
        api.periods = [makePeriod(day: monday)]
        let (store, coordinator, _) = makeCoordinator(api: api)

        await assertSync(coordinator)
        let lessonsBefore = store.data.lessons
        let lastSuccess = store.webUntisState.lastSuccessfulSyncAt

        api.timetableError = .offline
        await assertSyncFails(coordinator)

        XCTAssertEqual(store.data.lessons, lessonsBefore)
        XCTAssertEqual(store.webUntisState.lastSuccessfulSyncAt, lastSuccess)
        XCTAssertNotNil(store.webUntisState.lastError)
        XCTAssertEqual(store.webUntisState.status, .failed)
        XCTAssertEqual(store.webUntisState.syncHistory.first?.isSuccess, false)
    }

    @MainActor
    func testInvalidCredentialsProduceUnderstandableMessage() async {
        let api = MockWebUntisAPI()
        api.authenticateError = .invalidCredentials(nil)
        let (store, coordinator, _) = makeCoordinator(api: api)

        await assertSyncFails(coordinator)
        XCTAssertTrue(store.webUntisState.lastError?.contains("Anmeldung fehlgeschlagen") == true)
        XCTAssertEqual(store.webUntisState.status, .failed)
    }

    // MARK: Kalender & Persistenz

    @MainActor
    func testCalendarMarksWebUntisEntriesAsExternal() async {
        let api = MockWebUntisAPI()
        api.periods = [makePeriod(day: monday)]
        let (store, coordinator, _) = makeCoordinator(api: api)
        await assertSync(coordinator)

        let items = store.calendarItems(on: monday)
        guard let item = items.first(where: { $0.isExternal }) else {
            return XCTFail("WebUntis-Stunde muss im Kalender erscheinen")
        }
        XCTAssertTrue(item.id.hasPrefix("webuntis-"))
        XCTAssertTrue(item.subtitle.contains("WebUntis"))
        XCTAssertEqual(item.source, .lesson)
        XCTAssertEqual(store.data.events.filter { $0.title.contains("WebUntis") }.count, 0, "Es werden keine künstlichen lokalen Termine erzeugt")
    }

    @MainActor
    func testWebUntisStateAndLessonsSurvivePersistenceRoundTrip() async throws {
        let api = MockWebUntisAPI()
        api.periods = [makePeriod(day: monday)]
        api.substitutions = [makeSubstitution(type: "cancel", day: Date())]
        let (store, coordinator, _) = makeCoordinator(api: api)
        await assertSync(coordinator)

        let raw = try store.exportJSONData()
        let decoded = try SchoolStore.decode(raw)
        XCTAssertEqual(decoded.lessons.filter { $0.origin == .webUntis }.count, 1)
        XCTAssertEqual(decoded.webUntis?.changes.count, 1)
        XCTAssertEqual(decoded.webUntis?.school, "mese")
        XCTAssertEqual(decoded.webUntis?.serverHost, "mese.webuntis.com")
    }

    @MainActor
    func testOlderLessonJSONWithoutWebUntisFieldsStillDecodes() throws {
        let id = UUID()
        let subjectID = UUID()
        let json = """
        {"id":"\(id.uuidString)","weekday":2,"startMinutes":480,"endMinutes":570,"subjectID":"\(subjectID.uuidString)"}
        """
        let lesson = try JSONDecoder().decode(Lesson.self, from: Data(json.utf8))
        XCTAssertEqual(lesson.origin, .manual)
        XCTAssertNil(lesson.date)
        XCTAssertEqual(lesson.studentGroup, "")
        XCTAssertEqual(lesson.room, "")
    }

    // MARK: Sicherheit

    @MainActor
    func testConnectStoresPasswordOnlyInKeychain() async throws {
        let api = MockWebUntisAPI()
        api.periods = []
        let store = makeStore()
        let password = "S3cret!-Passwort"
        let secrets = MemorySecretStore()
        let coordinator = WebUntisCoordinator(store: store, secrets: secrets, apiFactory: { _ in api })
        coordinator.updateState { state in
            state.server = "mese.webuntis.com"
            state.school = "mese"
            state.username = "max"
        }

        let connected = await coordinator.connect(password: password)
        XCTAssertTrue(connected)
        XCTAssertTrue(coordinator.state.isConnected)

        let key = WebUntisCredentials(server: "mese.webuntis.com", school: "mese", username: "max", password: "").secretKey
        XCTAssertEqual(secrets.secret(for: key), password)

        let raw = try store.exportJSONData()
        let text = String(decoding: raw, as: UTF8.self)
        XCTAssertFalse(text.contains(password), "Das Passwort darf niemals in der Datendatei landen")
        XCTAssertFalse(text.contains("password"), "Es dürfen keine Passwortfelder serialisiert werden")
        XCTAssertFalse(text.contains("max.mustermann"), "Auch der Benutzername gehört nicht in einen Export")

        let backupURL = try XCTUnwrap(store.createBackup(label: "WebUntis-Test"))
        let backupText = String(decoding: try Data(contentsOf: backupURL), as: UTF8.self)
        XCTAssertFalse(backupText.contains(password))
        XCTAssertFalse(backupText.contains("max.mustermann"), "Backups dürfen keine Zugangsdaten enthalten")
    }

    @MainActor
    func testDisconnectRemovesPasswordButKeepsSyncedLessons() async {
        let api = MockWebUntisAPI()
        api.periods = [makePeriod(day: monday)]
        let password = "geheim-123"
        let store = makeStore()
        let secrets = MemorySecretStore()
        let coordinator = WebUntisCoordinator(store: store, secrets: secrets, apiFactory: { _ in api })
        coordinator.updateState { state in
            state.server = "mese.webuntis.com"
            state.school = "mese"
            state.username = "max"
        }

        let connected = await coordinator.connect(password: password)
        XCTAssertTrue(connected)
        XCTAssertEqual(store.webUntisImportedLessonCount, 1)

        coordinator.disconnect()
        let key = WebUntisCredentials(server: "mese.webuntis.com", school: "mese", username: "max", password: "").secretKey
        XCTAssertNil(secrets.secret(for: key))
        XCTAssertFalse(coordinator.state.isConnected)
        XCTAssertFalse(coordinator.hasStoredPassword)
        XCTAssertEqual(store.webUntisImportedLessonCount, 1, "Offline-Daten bleiben nach dem Trennen erhalten")
    }

    @MainActor
    func testSubstitutionsForOtherClassesAreFilteredOut() async {
        let api = MockWebUntisAPI()
        var otherClass = makeSubstitution(type: "cancel", day: Date(), start: 1200, end: 1330)
        otherClass.kl = [WebUntisElement(id: WebUntisInt(99), name: "Andere Klasse", longName: "Andere Klasse", orgID: nil, orgName: nil, externalKey: nil)]
        api.substitutions = [
            makeSubstitution(type: "cancel", day: Date(), start: 800, end: 930),
            otherClass
        ]
        let (store, coordinator, _) = makeCoordinator(api: api)

        await assertSync(coordinator)
        XCTAssertEqual(store.webUntisState.changes.count, 1, "Meldungen fremder Klassen dürfen nicht übernommen werden")
        XCTAssertEqual(store.webUntisState.changes.first?.startMinutes, 8 * 60)
    }

    @MainActor
    func testDisconnectRemovesSecretEvenAfterEditingConnectionFields() async {
        let api = MockWebUntisAPI()
        let password = "geheim-456"
        let store = makeStore()
        let secrets = MemorySecretStore()
        let coordinator = WebUntisCoordinator(store: store, secrets: secrets, apiFactory: { _ in api })
        coordinator.updateState { state in
            state.server = "mese.webuntis.com"
            state.school = "mese"
            state.username = "max"
        }

        let connected = await coordinator.connect(password: password)
        XCTAssertTrue(connected)
        let originalKey = WebUntisCredentials(server: "mese.webuntis.com", school: "mese", username: "max", password: "").secretKey
        XCTAssertEqual(secrets.secret(for: originalKey), password)

        // Formularfeld ändern, ohne neu zu verbinden – der alte Keychain-Eintrag
        // muss beim Trennen trotzdem entfernt werden.
        coordinator.updateState { $0.username = "anderer.name" }
        coordinator.disconnect()
        XCTAssertNil(secrets.secret(for: originalKey))
    }

    @MainActor
    func testRemoveSyncedDataKeepsManualLessons() async {
        let api = MockWebUntisAPI()
        api.periods = [makePeriod(day: monday)]
        let (store, coordinator, _) = makeCoordinator(api: api)

        let subject = Subject(name: "Eigene Stunde", shortCode: "EIG")
        let manual = Lesson(
            weekday: 3,
            startMinutes: 900,
            endMinutes: 990,
            subjectID: subject.id
        )
        store.update { data in
            data.subjects.append(subject)
            data.lessons.append(manual)
        }
        await assertSync(coordinator)
        XCTAssertEqual(store.webUntisImportedLessonCount, 1)

        coordinator.removeSyncedData()
        XCTAssertEqual(store.webUntisImportedLessonCount, 0)
        XCTAssertEqual(store.data.lessons.count, 1)
        XCTAssertEqual(store.data.lessons.first?.id, manual.id)
    }

    // MARK: Abbildung

    func testMapperBuildsStableIdentityAndDeduplicatesPeriods() {
        let day = monday
        let period = makePeriod(day: day)
        let context = WebUntisMapper.Context(subjects: [], teachers: [], manualLessons: [], syncedAt: Date())
        let first = WebUntisMapper.map(periods: [period, period], context: context)
        let second = WebUntisMapper.map(periods: [period], context: context)

        XCTAssertEqual(first.lessons.count, 1)
        XCTAssertEqual(first.lessons.first?.id, second.lessons.first?.id)
        XCTAssertEqual(first.lessons.first?.externalID, second.lessons.first?.externalID)
    }

    func testFlexiblePeriodDecodingAcceptsStringDatesAndTimes() throws {
        let json = """
        {"lsid":"77","date":"20261207","startTime":"800","endTime":"930","su":[{"id":"11","name":"LF10"}],"ro":[{"id":13,"name":"204"}],"code":"cancelled"}
        """
        let period = try JSONDecoder().decode(WebUntisPeriod.self, from: Data(json.utf8))
        XCTAssertEqual(period.date.value, 20261207)
        XCTAssertEqual(WebUntisTimeCodec.minutes(from: period.startTime.value), 480)
        XCTAssertEqual(period.su?.first?.identifier, 11)
        XCTAssertEqual(period.code?.value, "cancelled")
        XCTAssertEqual(WebUntisDateCodec.date(from: period.date.value).map(DateKit.weekdayNumber), 1, "7. Dezember 2026 ist ein Montag")
    }
}
