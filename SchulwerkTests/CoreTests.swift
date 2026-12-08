import XCTest
@testable import SCHULWERK

final class GradingEngineTests: XCTestCase {
    private func makeGrade(_ value: Double, weight: Double = 1, daysAgo: Int = 0) -> Grade {
        Grade(
            subjectID: UUID(),
            title: "Test",
            value: value,
            weight: weight,
            date: DateKit.adding(days: -daysAgo, to: Date())
        )
    }

    func testSimpleAverage() {
        let grades = [makeGrade(1.0), makeGrade(2.0), makeGrade(3.0)]
        XCTAssertEqual(GradingEngine.average(grades) ?? -1, 2.0, accuracy: 0.0001)
    }

    func testWeightedAverage() {
        let grades = [makeGrade(1.0, weight: 2), makeGrade(4.0, weight: 1)]
        XCTAssertEqual(GradingEngine.average(grades, weighted: true) ?? -1, 2.0, accuracy: 0.0001)
        XCTAssertEqual(GradingEngine.average(grades, weighted: false) ?? -1, 2.5, accuracy: 0.0001)
    }

    func testAverageIgnoresExcludedAndInvalidGrades() {
        var excluded = makeGrade(6.0)
        excluded.countsTowardAverage = false
        let invalid = makeGrade(9.0)
        let grades = [makeGrade(2.0), excluded, invalid]
        XCTAssertEqual(GradingEngine.average(grades) ?? -1, 2.0, accuracy: 0.0001)
    }

    func testEmptyAverageIsNil() {
        XCTAssertNil(GradingEngine.average([]))
    }

    func testPercentConversionBoundaries() {
        XCTAssertEqual(GradingEngine.germanGrade(fromPercent: 100), 1.0, accuracy: 0.05)
        XCTAssertEqual(GradingEngine.germanGrade(fromPercent: 92), 1.0, accuracy: 0.05)
        XCTAssertEqual(GradingEngine.germanGrade(fromPercent: 80), 3.0, accuracy: 0.15)
        XCTAssertEqual(GradingEngine.germanGrade(fromPercent: 50), 4.0, accuracy: 0.15)
        XCTAssertEqual(GradingEngine.germanGrade(fromPercent: 0), 6.0, accuracy: 0.001)
    }

    func testPointsMapping() {
        XCTAssertEqual(GradingEngine.points(fromGermanGrade: 1.0), 15)
        XCTAssertEqual(GradingEngine.points(fromGermanGrade: 4.0), 6)
        XCTAssertEqual(GradingEngine.points(fromGermanGrade: 6.0), 0)
        XCTAssertEqual(GradingEngine.germanGrade(fromPoints: 15), 1.0, accuracy: 0.001)
    }

    func testRequiredGradeForTarget() {
        // Aktuell 3,0 bei Gewicht 4, 2 Restgewichte, Ziel 2,5 → (2,5*6 − 3*4)/2 = 1,5
        let required = GradingEngine.requiredGrade(currentAverage: 3.0, target: 2.5, currentWeight: 4, remainingWeight: 2)
        XCTAssertNotNil(required)
        XCTAssertEqual(required ?? 0, 1.5, accuracy: 0.0001)
    }

    func testUnreachableTargetReturnsNil() {
        XCTAssertNil(GradingEngine.requiredGrade(currentAverage: 5.0, target: 1.0, currentWeight: 10, remainingWeight: 1))
    }

    func testTrendDetectsImprovement() {
        let grades = [
            makeGrade(4.0, daysAgo: 30),
            makeGrade(3.5, daysAgo: 20),
            makeGrade(2.0, daysAgo: 10),
            makeGrade(1.5, daysAgo: 2)
        ]
        let trend = GradingEngine.trend(grades)
        XCTAssertNotNil(trend)
        XCTAssertGreaterThan(trend ?? 0, 0)
    }

    func testImpactOfSingleGrade() {
        let grade = makeGrade(1.0)
        let other = makeGrade(5.0)
        let impact = GradingEngine.impact(of: grade, in: [grade, other])
        XCTAssertNotNil(impact)
        XCTAssertLessThan(impact ?? 0, 0)
    }
}

final class SubnetCalculatorTests: XCTestCase {
    func testSlash26Calculation() throws {
        let subnet = try SubnetCalculator.parse(input: "192.168.10.50/26")
        XCTAssertEqual(subnet.prefix, 26)
        XCTAssertEqual(subnet.networkString, "192.168.10.0")
        XCTAssertEqual(subnet.broadcastString, "192.168.10.63")
        XCTAssertEqual(subnet.firstHostString, "192.168.10.1")
        XCTAssertEqual(subnet.lastHostString, "192.168.10.62")
        XCTAssertEqual(subnet.usableHosts, 62)
        XCTAssertEqual(subnet.totalAddresses, 64)
        XCTAssertEqual(subnet.maskString, "255.255.255.192")
        XCTAssertEqual(subnet.wildcardString, "0.0.0.63")
        XCTAssertTrue(subnet.isPrivate)
    }

    func testSlash24Calculation() throws {
        let subnet = try SubnetCalculator.calculate(address: "10.0.5.7", prefix: 24)
        XCTAssertEqual(subnet.networkString, "10.0.5.0")
        XCTAssertEqual(subnet.broadcastString, "10.0.5.255")
        XCTAssertEqual(subnet.usableHosts, 254)
    }

    func testSlash31AndSlash32() throws {
        let p31 = try SubnetCalculator.calculate(address: "192.168.0.1", prefix: 31)
        XCTAssertEqual(p31.usableHosts, 2)
        XCTAssertEqual(p31.networkString, "192.168.0.0")
        XCTAssertEqual(p31.broadcastString, "192.168.0.1")

        let p32 = try SubnetCalculator.calculate(address: "192.168.0.1", prefix: 32)
        XCTAssertEqual(p32.usableHosts, 1)
        XCTAssertEqual(p32.firstHostString, "192.168.0.1")
        XCTAssertEqual(p32.lastHostString, "192.168.0.1")
    }

    func testMaskParsing() throws {
        XCTAssertEqual(IPv4.prefix(fromMask: "255.255.255.0"), 24)
        XCTAssertEqual(IPv4.prefix(fromMask: "255.255.254.0"), 23)
        XCTAssertNil(IPv4.prefix(fromMask: "255.0.255.0"))
        let subnet = try SubnetCalculator.calculate(address: "172.16.1.1", mask: "255.255.255.0")
        XCTAssertEqual(subnet.cidr, "172.16.1.0/24")
    }

    func testInvalidAddressesThrow() {
        XCTAssertThrowsError(try SubnetCalculator.parse(input: "192.168.1.300/24"))
        XCTAssertThrowsError(try SubnetCalculator.parse(input: "abc"))
        XCTAssertThrowsError(try SubnetCalculator.parse(input: "10.0.0.1/33"))
    }

    func testBinaryRepresentation() {
        let subnet = try? SubnetCalculator.calculate(address: "192.168.1.1", prefix: 24)
        XCTAssertEqual(subnet?.binaryAddress, "11000000.10101000.00000001.00000001")
        XCTAssertEqual(subnet?.binaryMask, "11111111.11111111.11111111.00000000")
    }

    func testSplitIntoSubnets() throws {
        let subnet = try SubnetCalculator.calculate(address: "192.168.0.0", prefix: 24)
        let split = try SubnetCalculator.split(subnet, into: 26)
        XCTAssertEqual(split.count, 4)
        XCTAssertEqual(split[0].networkString, "192.168.0.0")
        XCTAssertEqual(split[1].networkString, "192.168.0.64")
        XCTAssertEqual(split[3].broadcastString, "192.168.0.255")
    }

    func testPrefixForHostCount() {
        XCTAssertEqual(SubnetCalculator.prefix(forHostCount: 62), 26)
        XCTAssertEqual(SubnetCalculator.prefix(forHostCount: 254), 24)
        XCTAssertEqual(SubnetCalculator.prefix(forHostCount: 2), 30)
    }

    func testIPv6ExpandCompress() {
        XCTAssertEqual(IPv6.expand("2001:db8::1"), "2001:0db8:0000:0000:0000:0000:0000:0001")
        XCTAssertEqual(IPv6.compress("2001:0db8:0000:0000:0000:0000:0000:0001"), "2001:db8::1")
        XCTAssertEqual(IPv6.compress("::1"), "::1")
    }
}

final class DateKitTests: XCTestCase {
    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        DateKit.calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? Date()
    }

    func testWeekdayNumbering() {
        XCTAssertEqual(DateKit.weekdayNumber(date(2026, 12, 7)), 1) // Montag
        XCTAssertEqual(DateKit.weekdayNumber(date(2026, 12, 13)), 7) // Sonntag
    }

    func testISOWeek() {
        XCTAssertEqual(DateKit.isoWeek(date(2026, 12, 7)), 50)
        XCTAssertEqual(DateKit.isoWeek(date(2026, 1, 1)), 1)
    }

    func testNextSchoolDaySkipsNonSchoolDays() {
        let weekdays = [2] // Dienstag
        let next = DateKit.nextSchoolDay(after: date(2026, 12, 7), weekdays: weekdays, holidays: [])
        XCTAssertEqual(next, DateKit.startOfDay(date(2026, 12, 8)))
    }

    func testNextSchoolDayRespectsHolidays() {
        let holiday = SchoolHoliday(
            name: "Testferien",
            start: date(2026, 12, 7),
            end: date(2026, 12, 11),
            kind: .vacation
        )
        let next = DateKit.nextSchoolDay(after: date(2026, 12, 7), weekdays: [1], holidays: [holiday])
        XCTAssertEqual(next, DateKit.startOfDay(date(2026, 12, 14)))
    }

    func testSchoolDayCount() {
        let count = DateKit.countSchoolDays(
            from: date(2026, 12, 1),
            to: date(2026, 12, 31),
            weekdays: [2, 4],
            holidays: []
        )
        XCTAssertEqual(count, 10)
    }

    func testDaysBetween() {
        XCTAssertEqual(DateKit.daysBetween(date(2026, 12, 1), date(2026, 12, 7)), 6)
        XCTAssertEqual(DateKit.daysBetween(date(2026, 12, 7), date(2026, 12, 1)), -6)
    }

    func testTimeFormatting() {
        XCTAssertEqual(DateKit.time(8 * 60 + 5), "08:05")
        XCTAssertEqual(DateKit.time(13 * 60 + 30), "13:30")
        XCTAssertEqual(DateKit.parseTime("09:45"), 585)
        XCTAssertNil(DateKit.parseTime("25:00"))
    }

    func testMonthGridHasFullWeeks() {
        let grid = DateKit.monthGrid(for: date(2026, 12, 1))
        XCTAssertEqual(grid.count % 7, 0)
        XCTAssertGreaterThanOrEqual(grid.count, 28)
    }
}

final class FlashcardEngineTests: XCTestCase {
    func testFirstSuccessfulReview() {
        let card = Flashcard(front: "Frage", back: "Antwort")
        let reviewed = FlashcardEngine.review(card: card, quality: 5)
        XCTAssertEqual(reviewed.repetitions, 1)
        XCTAssertEqual(reviewed.intervalDays, 1)
        XCTAssertEqual(reviewed.easeFactor, 2.6, accuracy: 0.0001)
        XCTAssertNotNil(reviewed.lastReviewed)
    }

    func testSecondReviewUsesSixDays() {
        var card = Flashcard(front: "Frage", back: "Antwort")
        card.repetitions = 1
        card.intervalDays = 1
        let reviewed = FlashcardEngine.review(card: card, quality: 4)
        XCTAssertEqual(reviewed.repetitions, 2)
        XCTAssertEqual(reviewed.intervalDays, 6)
    }

    func testFailedReviewResetsProgress() {
        var card = Flashcard(front: "Frage", back: "Antwort")
        card.repetitions = 4
        card.intervalDays = 20
        let reviewed = FlashcardEngine.review(card: card, quality: 1)
        XCTAssertEqual(reviewed.repetitions, 0)
        XCTAssertEqual(reviewed.intervalDays, 1)
        XCTAssertEqual(reviewed.lapses, 1)
        XCTAssertGreaterThanOrEqual(reviewed.easeFactor, 1.3)
    }

    func testLongIntervalGrows() {
        var card = Flashcard(front: "Frage", back: "Antwort")
        card.repetitions = 3
        card.intervalDays = 6
        let reviewed = FlashcardEngine.review(card: card, quality: 5)
        XCTAssertGreaterThan(reviewed.intervalDays, 6)
    }
}

final class PersistenceTests: XCTestCase {
    private var directory: URL!

    override func setUp() {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("schulwerk-tests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: directory)
    }

    func testRoundTripPersistsAllData() {
        let store = SchoolStore(directory: directory)
        let subject = Subject(name: "Netzwerktechnik", shortCode: "NWT")
        store.data.subjects.append(subject)
        store.data.grades.append(Grade(subjectID: subject.id, title: "Subnetting", value: 1.3, weight: 2))
        store.data.assignments.append(Assignment(title: "Übungsblatt", dueDate: Date()))
        store.data.notes.append(Note(title: "Notiz", body: "Inhalt"))
        XCTAssertTrue(store.saveImmediately())

        let reloaded = SchoolStore(directory: directory)
        XCTAssertEqual(reloaded.data.subjects.count, 1)
        XCTAssertEqual(reloaded.data.subjects.first?.name, "Netzwerktechnik")
        XCTAssertEqual(reloaded.data.grades.first?.value, 1.3)
        XCTAssertEqual(reloaded.data.assignments.first?.title, "Übungsblatt")
        XCTAssertEqual(reloaded.data.notes.first?.body, "Inhalt")
    }

    func testBackupAndRestore() throws {
        let store = SchoolStore(directory: directory)
        store.data.subjects = [Subject(name: "Alt", shortCode: "ALT")]
        _ = store.saveImmediately()
        let backupURL = try XCTUnwrap(store.createBackup(label: "Test"))
        store.data.subjects = [Subject(name: "Neu", shortCode: "NEU")]
        store.saveImmediately()

        try store.restore(from: backupURL)
        XCTAssertEqual(store.data.subjects.first?.name, "Alt")
    }

    func testImportExportRoundTrip() throws {
        let store = SchoolStore(directory: directory)
        store.data.subjects = [Subject(name: "IT-Systeme", shortCode: "ITS")]
        let data = try store.exportJSONData()

        let other = SchoolStore(directory: directory.appendingPathComponent("other", isDirectory: true))
        try other.importJSON(data, mode: .replace)
        XCTAssertEqual(other.data.subjects.first?.name, "IT-Systeme")
    }

    func testInvalidJSONIsRejected() {
        let store = SchoolStore(directory: directory)
        XCTAssertThrowsError(try store.importJSON(Data("kein json".utf8), mode: .replace))
    }

    func testStoreQuerySchoolDay() {
        let store = SchoolStore(directory: directory)
        store.data.settings.schoolWeekdays = [2]
        store.data.holidays = []
        let next = store.nextSchoolDay
        XCTAssertNotNil(next)
        XCTAssertEqual(next.map(DateKit.weekdayNumber), 2)
    }

    func testNextSchoolDayIsNotAFinishedDay() {
        let store = SchoolStore(directory: directory)
        store.data.settings.schoolWeekdays = [1]
        store.data.holidays = []
        let subject = Subject(name: "Netzwerktechnik", shortCode: "NT")
        store.data.subjects = [subject]
        store.data.lessons = [
            Lesson(weekday: 1, startMinutes: 8 * 60, endMinutes: 9 * 60, subjectID: subject.id)
        ]

        var components = DateComponents()
        components.year = 2026
        components.month = 12
        components.day = 7
        components.hour = 18
        let evening = Calendar.current.date(from: components)!

        let next = store.nextSchoolDay(at: evening)
        XCTAssertEqual(next, DateKit.startOfDay(DateKit.adding(days: 7, to: evening)))
    }
}

final class CSVTests: XCTestCase {
    private var directory: URL!

    override func setUp() {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("schulwerk-csv-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: directory)
    }

    func testGradeExportImportRoundTrip() throws {
        let store = SchoolStore(directory: directory)
        let subject = Subject(name: "Mathematik", shortCode: "M")
        store.data.subjects = [subject]
        store.data.grades = [
            Grade(subjectID: subject.id, title: "Klausur", value: 2.3, weight: 2, date: Date(), kind: .exam)
        ]
        let csv = try CSVService.exportGrades(store: store)
        XCTAssertTrue(csv.contains("Mathematik"))
        XCTAssertTrue(csv.hasPrefix(CSVService.gradeHeader))

        let target = SchoolStore(directory: directory.appendingPathComponent("target", isDirectory: true))
        target.data.subjects = [subject]
        let result = CSVService.importGrades(text: csv, store: target)
        XCTAssertEqual(result.imported, 1)
        XCTAssertTrue(result.errors.isEmpty)
        XCTAssertEqual(target.data.grades.first?.value, 2.3)
    }

    func testInvalidGradeIsReported() {
        let store = SchoolStore(directory: directory)
        store.data.subjects = [Subject(name: "Mathematik", shortCode: "M")]
        let csv = "Fach;Titel;Note;Gewichtung;Datum;Art;Kommentar\nMathematik;Test;9,0;1;01.12.2026;Test;"
        let result = CSVService.importGrades(text: csv, store: store)
        XCTAssertEqual(result.imported, 0)
        XCTAssertFalse(result.errors.isEmpty)
    }

    func testUnknownSubjectIsReported() {
        let store = SchoolStore(directory: directory)
        let csv = "Fach;Titel;Note;Gewichtung;Datum;Art;Kommentar\nPhysik;Test;2,0;1;01.12.2026;Test;"
        let result = CSVService.importGrades(text: csv, store: store)
        XCTAssertEqual(result.imported, 0)
        XCTAssertTrue(result.errors.first?.contains("Physik") == true)
    }

    func testCSVParserHandlesQuotes() {
        let rows = CSVService.parse("A;B\n\"Wert;mit Semikolon\";\"Anführungszeichen \"\"x\"\"\"\n")
        XCTAssertEqual(rows.count, 2)
        XCTAssertEqual(rows[1][0], "Wert;mit Semikolon")
        XCTAssertEqual(rows[1][1], "Anführungszeichen \"x\"")
    }
}

final class ToolTests: XCTestCase {
    func testBaseConverter() {
        XCTAssertEqual(BaseConverter.parse("255", base: .decimal), 255)
        XCTAssertEqual(BaseConverter.parse("FF", base: .hex), 255)
        XCTAssertEqual(BaseConverter.parse("11111111", base: .binary), 255)
        XCTAssertEqual(BaseConverter.string(255, base: .binary), "1111 1111")
        XCTAssertNil(BaseConverter.parse("2", base: .binary))
    }

    func testRAIDCalculation() {
        let raid5 = RAIDCalculator.calculate(level: .raid5, diskCount: 4, diskSizeGB: 1000)
        XCTAssertNotNil(raid5)
        XCTAssertEqual(raid5?.usableBytes ?? 0, 3_000_000_000_000, accuracy: 1)
        XCTAssertNil(RAIDCalculator.calculate(level: .raid5, diskCount: 2, diskSizeGB: 1000))
    }

    func testMACFormatting() {
        XCTAssertEqual(MACTool.format("aa-bb-cc-dd-ee-ff", as: .colon), "AA:BB:CC:DD:EE:FF")
        XCTAssertEqual(MACTool.format("AABBCCDDEEFF", as: .dot), "AABB.CCDD.EEFF")
        XCTAssertNil(MACTool.format("AA:BB", as: .colon))
    }

    func testJSONFormatterRejectsInvalid() {
        switch JSONTool.format("{ungültig}") {
        case .success:
            XCTFail("Ungültiges JSON wurde akzeptiert")
        case .failure(let error):
            XCTAssertEqual(error, .invalidJSON)
        }
    }

    func testRegexMatches() throws {
        let result = RegexTool.matches(pattern: #"(\d{2})\.(\d{2})"#, in: "Termin 12.12. und 24.12.")
        switch result {
        case .success(let matches):
            XCTAssertEqual(matches.count, 2)
            XCTAssertEqual(matches.first?.groups.first, "12")
        case .failure:
            XCTFail("Regex sollte Treffer liefern")
        }
    }

    func testPasswordGeneratorRespectsLength() {
        let password = PasswordGenerator.generate(length: 24, useUpper: true, useDigits: true, useSymbols: true)
        XCTAssertEqual(password.count, 24)
    }
}
