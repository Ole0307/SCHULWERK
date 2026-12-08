import XCTest
@testable import SCHULWERK

// MARK: - Mocks

final class MockWebUntisAPI: WebUntisAPI {
    var session = WebUntisSession(sessionID: "SESSION-1", personType: 5, personID: 4711, classID: 12)
    var periods: [WebUntisPeriod] = []
    var substitutions: [WebUntisSubstitution] = []
    var examTypes: [WebUntisExamType] = []
    var examsByType: [Int: [WebUntisExam]] = [:]
    var absences: [WebUntisAbsence] = []
    var subjectElements: [WebUntisElement] = []
    var classElements: [WebUntisElement] = []

    var authenticateError: WebUntisError?
    var timetableError: WebUntisError?
    var substitutionsError: WebUntisError?
    /// Wird vor `substitutionsError` abgearbeitet: pro Aufruf ein Eintrag
    /// (`nil` = Erfolg). So lassen sich abgelaufene Sitzungen simulieren, die
    /// beim zweiten Versuch wieder funktionieren.
    var substitutionsErrorSequence: [WebUntisError?] = []
    var examTypesError: WebUntisError?
    var examsError: WebUntisError?
    var absencesError: WebUntisError?

    private(set) var authenticateCount = 0
    private(set) var logoutCount = 0
    private(set) var timetableRequests: [(elementID: Int, elementType: Int, start: Date, end: Date)] = []
    private(set) var examRequests: [Int] = []
    private(set) var absencesRequestCount = 0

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
        if !substitutionsErrorSequence.isEmpty {
            if let error = substitutionsErrorSequence.removeFirst() { throw error }
            return substitutions
        }
        if let substitutionsError { throw substitutionsError }
        return substitutions
    }

    func subjects() async throws -> [WebUntisElement] { subjectElements }

    func classes() async throws -> [WebUntisElement] { classElements }

    func examTypes() async throws -> [WebUntisExamType] {
        if let examTypesError { throw examTypesError }
        return examTypes
    }

    func exams(examTypeID: Int, start: Date, end: Date) async throws -> [WebUntisExam] {
        examRequests.append(examTypeID)
        if let examsError { throw examsError }
        return examsByType[examTypeID] ?? []
    }

    func absences(start: Date, end: Date) async throws -> [WebUntisAbsence] {
        absencesRequestCount += 1
        if let absencesError { throw absencesError }
        return absences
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

    // MARK: Prüfungen, Abwesenheiten & Tagesplan

    private func makeExamType() -> WebUntisExamType {
        WebUntisExamType(id: WebUntisInt(3), name: "KA", longName: "Klassenarbeit")
    }

    private func makeExam(day: Date, type: WebUntisExamType) -> WebUntisExam {
        WebUntisExam(
            id: WebUntisInt(700),
            classes: [WebUntisRef(id: 12, name: "FISI 12a")],
            teachers: [WebUntisRef(id: 201, name: "MUE")],
            students: nil,
            subject: WebUntisRef(id: 101, name: "LF10", longName: "Lernfeld 10"),
            rooms: [WebUntisRef(id: 301, name: "204")],
            date: WebUntisInt(WebUntisDateCodec.code(for: day)),
            startTime: WebUntisInt(800),
            endTime: WebUntisInt(930),
            name: WebUntisText("Netzwerke & Subnetting"),
            text: nil
        )
    }

    private func makeAbsence(day: Date, subjectID: Int = 101) -> WebUntisAbsence {
        WebUntisAbsence(
            date: WebUntisInt(WebUntisDateCodec.code(for: day)),
            startTime: WebUntisInt(800),
            endTime: WebUntisInt(930),
            studentId: WebUntisText("EXT-42"),
            subjectId: WebUntisInt(subjectID),
            teacherIds: [WebUntisRef(id: 201, name: "MUE")],
            studentGroup: nil,
            status: WebUntisText("irregular"),
            absenceReason: WebUntisText("Krankheit"),
            absentTime: WebUntisInt(90),
            excuseStatus: WebUntisText("1"),
            user: WebUntisText("max.mustermann"),
            checked: WebUntisText("1"),
            invalid: nil
        )
    }

    @MainActor
    func testExamSyncImportsAndRemovesVanishedExams() async {
        let api = MockWebUntisAPI()
        let type = makeExamType()
        api.examTypes = [type]
        api.examsByType[type.identifier] = [makeExam(day: monday, type: type)]
        let (store, coordinator, _) = makeCoordinator(api: api)

        await assertSync(coordinator)
        XCTAssertEqual(store.data.exams.filter(\.isExternal).count, 1)
        XCTAssertEqual(store.data.exams.first?.origin, .webUntis)
        XCTAssertEqual(store.data.exams.first?.room, "204")
        XCTAssertEqual(store.data.exams.first?.startMinutes, 8 * 60)
        XCTAssertEqual(store.webUntisState.lastSummary?.examsImported, 1)

        // Ein späterer Abruf ohne die Prüfung entfernt nur den importierten Eintrag.
        api.examsByType[type.identifier] = []
        await assertSync(coordinator)
        XCTAssertEqual(store.data.exams.filter(\.isExternal).count, 0)
    }

    @MainActor
    func testExamSyncPreservesManualExamAndSkipsDuplicate() async {
        let api = MockWebUntisAPI()
        let type = makeExamType()
        api.examTypes = [type]
        api.examsByType[type.identifier] = [makeExam(day: monday, type: type)]
        let (store, coordinator, _) = makeCoordinator(api: api)

        var subject = Subject(name: "LF10", shortCode: "LF10")
        subject.externalID = "101"
        let manual = Exam(title: "Eigene Planung", subjectID: subject.id, date: monday)
        store.update { data in
            data.subjects.append(subject)
            data.exams.append(manual)
        }

        await assertSync(coordinator)
        XCTAssertEqual(store.data.exams.count, 1)
        XCTAssertEqual(store.data.exams.first?.id, manual.id)
        XCTAssertEqual(store.data.exams.first?.origin, .manual)
    }

    @MainActor
    func testAbsenceSyncIsOptionalAndKeepsManualEntries() async {
        let api = MockWebUntisAPI()
        let (store, coordinator, _) = makeCoordinator(api: api)

        await assertSync(coordinator)
        XCTAssertEqual(api.absencesRequestCount, 0, "Abwesenheiten sind standardmäßig optional deaktiviert")

        coordinator.updateState { $0.absencesSyncSetting = true }
        api.absences = [makeAbsence(day: monday)]
        await assertSync(coordinator)
        XCTAssertEqual(api.absencesRequestCount, 1)
        let imported = store.data.attendance.filter { $0.origin == .webUntis }
        XCTAssertEqual(imported.count, 1)
        XCTAssertEqual(imported.first?.status, .excused)
        XCTAssertEqual(imported.first?.startMinutes, 8 * 60)

        // Manueller Eintrag am selben Tag/Fach verhindert einen zweiten Import.
        let manual = AttendanceRecord(date: monday, subjectID: imported.first?.subjectID, status: .present, note: "manuell")
        store.update { $0.attendance.append(manual) }
        await assertSync(coordinator)
        XCTAssertEqual(store.data.attendance.filter { $0.origin == .webUntis }.count, 0)
        XCTAssertTrue(store.data.attendance.contains { $0.id == manual.id })
    }

    @MainActor
    func testEffectiveLessonsApplyCancellationAndRoomChange() {
        let store = makeStore()
        let subject = Subject(name: "LF10", shortCode: "LF10")
        let day = monday
        let lesson = Lesson(
            weekday: DateKit.weekdayNumber(day),
            startMinutes: 480,
            endMinutes: 570,
            subjectID: subject.id,
            room: "204",
            date: day,
            origin: .webUntis
        )
        var state = WebUntisState()
        state.changesSource = .substitutionAPI
        state.changes = [
            WebUntisChange(
                key: "cancel",
                kind: .cancelled,
                date: day,
                startMinutes: 480,
                endMinutes: 570,
                subject: "LF10",
                firstSeenAt: Date(),
                lastSeenAt: Date()
            )
        ]
        store.update { data in
            data.subjects = [subject]
            data.lessons = [lesson]
            data.webUntis = state
        }
        XCTAssertEqual(store.lessons(on: day).first?.kind, .cancelled)
        XCTAssertNil(store.nextLesson(after: DateKit.date(on: day, minutes: 500)))

        state.changes[0].kind = .roomChange
        state.changes[0].room = "112"
        store.update { $0.webUntis = state }
        XCTAssertEqual(store.lessons(on: day).first?.room, "112")

        state.changes[0].kind = .shift
        state.changes[0].rescheduleDate = DateKit.adding(days: 1, to: day)
        state.changes[0].rescheduleStartMinutes = 600
        state.changes[0].rescheduleEndMinutes = 690
        store.update { $0.webUntis = state }
        XCTAssertEqual(store.lessons(on: day).first?.kind, .cancelled, "Eine auf einen anderen Tag verschobene Stunde darf am alten Termin nicht als normaler Unterricht erscheinen")
    }

    // MARK: Menüleisten-Zeitlogik

    private func menuLesson(day: Date, start: Int, end: Int, subject: String = "LF10", cancelled: Bool = false) -> MenuBarLesson {
        let subjectModel = Subject(name: subject, shortCode: subject)
        var lesson = Lesson(
            weekday: DateKit.weekdayNumber(day),
            startMinutes: start,
            endMinutes: end,
            subjectID: subjectModel.id
        )
        if cancelled { lesson.kind = .cancelled }
        return MenuBarLesson(lesson: lesson, date: day, subject: subject, teacher: "MUE")
    }

    private func testDay(_ year: Int, _ month: Int, _ day: Int) -> Date {
        DateKit.calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? Date()
    }

    func testMenuBarTimelineDistinguishesCurrentBreakAndUpcoming() {
        let day = testDay(2026, 12, 7)
        let first = menuLesson(day: day, start: 480, end: 570)
        let second = menuLesson(day: day, start: 600, end: 690, subject: "Netzwerktechnik")

        let during = MenuBarTimeline.status(now: DateKit.date(on: day, minutes: 495), today: [first, second], nextDay: nil)
        XCTAssertEqual(during.phase.currentLesson?.subject, "LF10")
        XCTAssertEqual(during.phase.nextLesson?.subject, "Netzwerktechnik")

        let pause = MenuBarTimeline.status(now: DateKit.date(on: day, minutes: 585), today: [first, second], nextDay: nil)
        if case .breakUntil(let until, let next) = pause.phase {
            XCTAssertEqual(DateKit.minutesOfDay(until), 600)
            XCTAssertEqual(next?.subject, "Netzwerktechnik")
        } else {
            XCTFail("Pause erwartet, war \(pause.phase)")
        }

        let before = MenuBarTimeline.status(now: DateKit.date(on: day, minutes: 450), today: [first, second], nextDay: nil)
        if case .beforeSchool(let next) = before.phase {
            XCTAssertEqual(next.subject, "LF10")
        } else {
            XCTFail("Vor dem Unterricht erwartet")
        }
    }

    func testMenuBarTimelineHandlesEndOfDayAndNextSchoolDay() {
        let day = testDay(2026, 12, 7)
        let nextDay = testDay(2026, 12, 9)
        let first = menuLesson(day: day, start: 480, end: 570)
        let next = menuLesson(day: nextDay, start: 480, end: 570, subject: "IT-Systeme")

        let after = MenuBarTimeline.status(
            now: DateKit.date(on: day, minutes: 720),
            today: [first],
            nextDay: (nextDay, [next])
        )
        if case .finished(let nextDate, let nextLesson) = after.phase {
            XCTAssertEqual(nextDate, nextDay)
            XCTAssertEqual(nextLesson?.subject, "IT-Systeme")
        } else {
            XCTFail("Feierabend erwartet, war \(after.phase)")
        }

        let empty = MenuBarTimeline.status(now: DateKit.date(on: day, minutes: 540), today: [], nextDay: (nextDay, [next]))
        if case .noLessonsToday(let nextDate, _) = empty.phase {
            XCTAssertEqual(nextDate, nextDay)
        } else {
            XCTFail("Heute kein Unterricht erwartet")
        }

        let free = MenuBarTimeline.status(now: DateKit.date(on: day, minutes: 540), today: [], nextDay: nil, isSchoolDay: false)
        if case .noSchool = free.phase {} else { XCTFail("Schulfreier Tag erwartet") }
    }

    func testMenuBarTimelineIgnoresCancelledLessonsAtBoundaries() {
        let day = testDay(2026, 12, 7)
        let cancelled = menuLesson(day: day, start: 480, end: 570, subject: "Ausfall", cancelled: true)
        let later = menuLesson(day: day, start: 600, end: 690)

        let atStart = MenuBarTimeline.status(now: DateKit.date(on: day, minutes: 480), today: [cancelled, later], nextDay: nil)
        XCTAssertNil(atStart.phase.currentLesson)
        if case .beforeSchool(let next) = atStart.phase {
            XCTAssertEqual(next.subject, "LF10")
        } else {
            XCTFail("Ausfall darf nicht als laufender Unterricht gelten")
        }

        let atEnd = MenuBarTimeline.status(now: DateKit.date(on: day, minutes: 690), today: [later], nextDay: nil)
        if case .finished = atEnd.phase {} else { XCTFail("Exaktes Stundenende muss Feierabend sein") }

        let inCancelledGap = MenuBarTimeline.status(now: DateKit.date(on: day, minutes: 570), today: [cancelled, later], nextDay: nil)
        if case .breakUntil(let until, let next) = inCancelledGap.phase {
            XCTAssertEqual(DateKit.minutesOfDay(until), 600)
            XCTAssertEqual(next?.subject, "LF10")
        } else {
            XCTFail("Nach einem Ausfall muss die Pause bis zur nächsten Stunde gelten, war \(inCancelledGap.phase)")
        }
    }

    // MARK: Sitzung, Status & Bereiche (Regressionen)

    @MainActor
    func testExpiredSessionIsRenewedAndSyncIsRetried() async {
        let api = MockWebUntisAPI()
        api.periods = [makePeriod(day: monday)]
        api.substitutions = [makeSubstitution(type: "cancel", day: Date())]
        api.substitutionsErrorSequence = [.sessionExpired]
        let (store, coordinator, _) = makeCoordinator(api: api)

        await assertSync(coordinator)

        XCTAssertEqual(store.webUntisState.status, .ready)
        XCTAssertNil(store.webUntisState.lastError)
        XCTAssertEqual(store.webUntisState.changesSource, .substitutionAPI, "Der zweite Versuch muss den Vertretungsplan liefern")
        XCTAssertEqual(api.authenticateCount, 2, "Nach der abgelaufenen Sitzung wird genau einmal neu angemeldet und der Lauf wiederholt")
        XCTAssertEqual(api.logoutCount, 2)
        XCTAssertEqual(store.webUntisImportedLessonCount, 1)
        XCTAssertEqual(store.webUntisState.badge(isSyncing: false), .connected)
    }

    @MainActor
    func testPersistentSessionExpiryMarksConnectionFailedAndKeepsData() async {
        let api = MockWebUntisAPI()
        api.periods = [makePeriod(day: monday)]
        let (store, coordinator, _) = makeCoordinator(api: api)
        await assertSync(coordinator)
        let lessonsBefore = store.webUntisImportedLessonCount

        api.substitutionsError = .sessionExpired
        await assertSyncFails(coordinator)

        XCTAssertEqual(store.webUntisState.status, .failed)
        XCTAssertFalse(store.webUntisState.isConnected, "Eine abgelaufene Sitzung darf nicht als verbunden gelten")
        XCTAssertEqual(store.webUntisState.badge(isSyncing: false), .failed)
        XCTAssertNil(store.webUntisState.permissionNote, "Eine abgelaufene Sitzung ist keine fehlende Bereichsberechtigung")
        XCTAssertTrue(store.webUntisState.lastError?.contains("Sitzung") == true)
        XCTAssertEqual(api.authenticateCount, 3, "Ein Versuch vorab plus zwei Versuche der Wiederholung")
        XCTAssertEqual(store.webUntisImportedLessonCount, lessonsBefore, "Bereits synchronisierte Daten bleiben erhalten")
    }

    @MainActor
    func testPermissionDeniedIsNotReportedAsExpiredSession() async {
        let api = MockWebUntisAPI()
        api.periods = [makePeriod(day: monday, code: "cancelled")]
        api.substitutionsError = .permissionDenied("no right for substitutions")
        let (store, coordinator, _) = makeCoordinator(api: api)

        await assertSync(coordinator)

        XCTAssertEqual(store.webUntisState.status, .ready)
        XCTAssertNil(store.webUntisState.lastError)
        let note = store.webUntisState.permissionNote ?? ""
        XCTAssertTrue(note.contains("nicht freigegeben"))
        XCTAssertFalse(note.localizedCaseInsensitiveContains("sitzung"), "Ein Rechtfehler darf nicht wie eine abgelaufene Sitzung klingen")
        XCTAssertNil(store.webUntisState.syncWarnings)
        XCTAssertEqual(store.webUntisState.changesSource, .timetable)
        XCTAssertEqual(store.webUntisState.badge(isSyncing: false), .connected)
    }

    @MainActor
    func testFailedExamAreaDoesNotBlockTimetable() async {
        let api = MockWebUntisAPI()
        api.periods = [makePeriod(day: monday)]
        api.examTypes = [WebUntisExamType(id: WebUntisInt(1), name: "KA", longName: "Klassenarbeit")]
        api.examsError = .server("Prüfungsdienst nicht verfügbar")
        let (store, coordinator, _) = makeCoordinator(api: api)

        await assertSync(coordinator)

        XCTAssertEqual(store.webUntisImportedLessonCount, 1, "Ein Fehler bei Prüfungen darf den Stundenplan nicht blockieren")
        XCTAssertEqual(store.webUntisState.status, .ready)
        XCTAssertNil(store.webUntisState.permissionNote)
        XCTAssertEqual(store.webUntisState.badge(isSyncing: false), .connected)
        XCTAssertTrue(store.webUntisState.syncWarnings?.contains { $0.contains("Prüfungen") } == true)
    }

    // MARK: Echte Serverantworten (Regression: -8509 ist auch „no right“)

    /// Der Schulserver antwortet auf nicht freigegebene Methoden mit
    /// {"code":-8509,"message":"no right for getSubstitutions()"}.
    /// Das ist eine fehlende Berechtigung und keine abgelaufene Sitzung.
    func testServerNoRightWithCode8509IsPermissionNotSession() {
        let error = WebUntisClient.mapRPCError(
            ["code": -8509, "message": "no right for getSubstitutions()"],
            method: "getSubstitutions"
        )
        guard case .permissionDenied(let detail) = error else {
            return XCTFail("Erwartet: permissionDenied, erhalten: \(error)")
        }
        XCTAssertEqual(detail, "no right for getSubstitutions()")
        XCTAssertTrue(error.isPermissionIssue)
        XCTAssertFalse(error.isSessionIssue, "Ein Rechtfehler darf keinen erneuten Login auslösen")
    }

    /// Die echte abgelaufene bzw. unbekannte Sitzung dieses Servers lautet
    /// {"code":-8520,"message":"not authenticated"}.
    func testServerNotAuthenticatedIsSessionExpired() {
        let error = WebUntisClient.mapRPCError(
            ["code": -8520, "message": "not authenticated"],
            method: "getTimetable"
        )
        XCTAssertTrue(error.isSessionExpired, "not authenticated muss als Sitzungsfehler gelten")
        XCTAssertFalse(error.isPermissionIssue)
    }

    func testClientDoesNotReauthenticateWhenServerReportsMissingRight() async throws {
        let credentials = WebUntisCredentials(server: "mmbbs-hannover", school: "mmbbs-hannover", username: "max", password: "geheim")
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        let client = try WebUntisClient(credentials: credentials, session: URLSession(configuration: configuration))

        var authenticateCount = 0
        var substitutionCount = 0

        MockURLProtocol.handler = { request in
            let body = (try? JSONSerialization.jsonObject(with: MockURLProtocol.bodyData(request) ?? Data())) as? [String: Any]
            let method = body?["method"] as? String ?? ""
            let json: String
            switch method {
            case "authenticate":
                authenticateCount += 1
                json = #"{"jsonrpc":"2.0","id":"1","result":{"sessionId":"SESSION","personType":5,"personId":37610,"klasseId":3462}}"#
            case "getSubstitutions":
                substitutionCount += 1
                json = #"{"jsonrpc":"2.0","id":"2","error":{"code":-8509,"message":"no right for getSubstitutions()"}}"#
            default:
                json = #"{"jsonrpc":"2.0","id":"3","result":[]}"#
            }
            return (
                HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!,
                Data(json.utf8)
            )
        }
        defer { MockURLProtocol.handler = nil }

        _ = try await client.authenticate()
        do {
            _ = try await client.substitutions(start: Date(), end: Date())
            XCTFail("Der Aufruf hätte einen Berechtigungsfehler liefern müssen")
        } catch let error as WebUntisError {
            XCTAssertTrue(error.isPermissionIssue)
            XCTAssertFalse(error.isSessionExpired)
        }
        XCTAssertEqual(authenticateCount, 1, "Ein Rechtfehler darf keine Neuanmeldung auslösen")
        XCTAssertEqual(substitutionCount, 1, "Es darf keinen zweiten, flachen Versuch geben")
        await client.logout()
    }

    func testClientReauthenticatesOnNotAuthenticated() async throws {
        let credentials = WebUntisCredentials(server: "mmbbs-hannover", school: "mmbbs-hannover", username: "max", password: "geheim")
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        let client = try WebUntisClient(credentials: credentials, session: URLSession(configuration: configuration))

        var authenticateCount = 0
        var timetableCount = 0

        MockURLProtocol.handler = { request in
            let body = (try? JSONSerialization.jsonObject(with: MockURLProtocol.bodyData(request) ?? Data())) as? [String: Any]
            let method = body?["method"] as? String ?? ""
            let json: String
            switch method {
            case "authenticate":
                authenticateCount += 1
                json = #"{"jsonrpc":"2.0","id":"1","result":{"sessionId":"SESSION","personType":5,"personId":37610}}"#
            case "getTimetable":
                timetableCount += 1
                if timetableCount == 1 {
                    json = #"{"jsonrpc":"2.0","id":"2","error":{"code":-8520,"message":"not authenticated"}}"#
                } else {
                    json = #"{"jsonrpc":"2.0","id":"3","result":[]}"#
                }
            default:
                json = #"{"jsonrpc":"2.0","id":"4","result":{}}"#
            }
            return (
                HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!,
                Data(json.utf8)
            )
        }
        defer { MockURLProtocol.handler = nil }

        _ = try await client.authenticate()
        let periods = try await client.timetable(elementID: 3462, elementType: 1, start: Date(), end: Date())
        XCTAssertTrue(periods.isEmpty)
        XCTAssertEqual(authenticateCount, 2, "not authenticated muss genau eine Neuanmeldung auslösen")
        XCTAssertEqual(timetableCount, 2)
        await client.logout()
    }

    /// Schülerkonto dieses Schulservers: Stundenplan und Stammdaten sind
    /// freigegeben, Vertretungsplan, Prüfungen und Abwesenheiten nicht.
    /// Der Lauf muss trotzdem erfolgreich sein und den Stundenplan importieren.
    @MainActor
    func testStudentAccountWithoutOptionalRightsStillSyncsTimetable() async {
        let api = MockWebUntisAPI()
        api.periods = [makePeriod(day: monday, code: "cancelled")]
        api.substitutionsError = .permissionDenied("no right for getSubstitutions()")
        api.examTypesError = .permissionDenied("no right for getExamTypes()")
        api.absencesError = .permissionDenied("no right for getTimetableWithAbsences()")
        let (store, coordinator, _) = makeCoordinator(api: api)
        store.update { $0.webUntis?.absencesSyncSetting = true }

        await assertSync(coordinator)

        XCTAssertEqual(store.webUntisImportedLessonCount, 1)
        XCTAssertEqual(store.webUntisState.status, .ready)
        XCTAssertNil(store.webUntisState.lastError)
        XCTAssertTrue(store.webUntisState.isConnected)
        XCTAssertEqual(store.webUntisState.badge(isSyncing: false), .connected)
        XCTAssertEqual(store.webUntisState.changesSource, .timetable)

        let notes = store.webUntisState.permissionNotes ?? []
        XCTAssertEqual(notes.count, 3, "Jeder gesperrte Bereich wird einzeln ausgewiesen")
        XCTAssertTrue(notes.contains { $0.contains("Vertretungsplan") && $0.contains("no right for getSubstitutions()") })
        XCTAssertTrue(notes.contains { $0.contains("Prüfungen") && $0.contains("no right for getExamTypes()") })
        XCTAssertTrue(notes.contains { $0.contains("Abwesenheiten") && $0.contains("no right for getTimetableWithAbsences()") })
        XCTAssertFalse(notes.contains { $0.localizedCaseInsensitiveContains("sitzung") })
        XCTAssertNil(store.webUntisState.syncWarnings, "Berechtigungen sind keine technischen Warnungen")
    }

    func testDiagnosticsRedactPasswordAndSessionIDs() {
        XCTAssertEqual(WebUntisDiagnostics.sessionLabel(nil), "keine")
        XCTAssertEqual(WebUntisDiagnostics.sessionLabel("GEHEIME-SESSION-123"), "len=19")
        XCTAssertFalse(WebUntisDiagnostics.sessionLabel("GEHEIME-SESSION-123").contains("GEHEIM"))

        let names = WebUntisDiagnostics.parameterNames(["user": "max", "password": "streng-geheim", "client": "SCHULWERK"])
        XCTAssertEqual(names, "client,password,user")
        XCTAssertFalse(names.contains("streng-geheim"))
    }

    func testBadgePrefersFailureOverConnectedFlag() {
        var state = WebUntisState()
        state.server = "https://mese.webuntis.com"
        state.school = "mese"
        state.username = "max"
        state.isConnected = true
        state.status = .failed
        state.lastError = "Die WebUntis-Sitzung ist abgelaufen."

        XCTAssertEqual(state.badge(isSyncing: false), .failed, "Fehler hat Vorrang vor dem grünen Verbunden-Status")
        XCTAssertEqual(state.badge(isSyncing: true), .syncing)

        state.status = .ready
        state.lastError = nil
        XCTAssertEqual(state.badge(isSyncing: false), .connected)
        XCTAssertEqual(state.badge(isSyncing: true), .syncing)
    }

    @MainActor
    func testMenuBarQuickNoteIsPersisted() {
        let store = makeStore()
        let subject = Subject(name: "Lernfeld 10", shortCode: "LF10")
        store.data.subjects = [subject]

        let saved = MenuBarQuickNote.save(
            text: "  Subnetting wiederholen\nÜbungsblatt 3  ",
            subjectID: subject.id,
            date: Date(),
            in: store
        )

        XCTAssertNotNil(saved)
        XCTAssertEqual(store.data.notes.count, 1)
        XCTAssertEqual(store.data.notes.first?.title, "Subnetting wiederholen")
        XCTAssertEqual(store.data.notes.first?.subjectID, subject.id)
        XCTAssertNotNil(store.data.notes.first?.date)
        XCTAssertNil(MenuBarQuickNote.save(text: "   ", subjectID: nil, date: nil, in: store))
        XCTAssertEqual(store.data.notes.count, 1, "Leere Notizen werden nicht gespeichert")
    }
}
