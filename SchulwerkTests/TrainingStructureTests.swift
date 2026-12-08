import XCTest
import UserNotifications
@testable import SCHULWERK

/// Regressionstests für die dreijährige Lehrjahr-Struktur und die
/// Berufsschultage aus dem echten WebUntis-Stundenplan (Blockunterricht).
final class TrainingStructureTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("schulwerk-training-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    // MARK: - Hilfen

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        DateKit.calendar.date(
            from: DateComponents(year: year, month: month, day: day, hour: hour)
        ) ?? Date()
    }

    @discardableResult
    private func makeSyncedStore() -> (store: SchoolStore, subjectID: UUID) {
        let store = SchoolStore(directory: directory)
        let subject = Subject(name: "IT-Systeme", shortCode: "ITS")
        var data = SchoolData()
        data.subjects = [subject]
        data.settings.schoolWeekdays = [1, 2, 3, 4, 5]
        data.settings.schoolDaySource = .webUntis
        data.training = TrainingInfo(
            company: "event it AG",
            startDate: date(2025, 9, 1),
            endDate: date(2028, 8, 31)
        )
        store.data = data
        return (store, subject.id)
    }

    private func addLesson(
        to store: SchoolStore,
        subjectID: UUID,
        on day: Date,
        start: Int = 8 * 60,
        kind: LessonKind = .regular
    ) {
        store.data.lessons.append(
            Lesson(
                weekday: DateKit.weekdayNumber(day),
                startMinutes: start,
                endMinutes: start + 90,
                subjectID: subjectID,
                kind: kind,
                date: DateKit.startOfDay(day),
                origin: .webUntis,
                externalID: UUID().uuidString
            )
        )
    }

    // MARK: - Lehrjahre

    func testTrainingYearsFollowStartDate() {
        let training = TrainingInfo(
            company: "event it AG",
            startDate: date(2025, 9, 1),
            endDate: date(2028, 8, 31)
        )

        XCTAssertEqual(training.years, 3)
        XCTAssertEqual(training.trainingYears.map(\.name), ["1. Lehrjahr", "2. Lehrjahr", "3. Lehrjahr"])

        XCTAssertEqual(training.yearIndex(on: date(2025, 8, 31)), 1)
        XCTAssertEqual(training.yearIndex(on: date(2025, 9, 1)), 1)
        XCTAssertEqual(training.yearIndex(on: date(2026, 8, 31)), 1)
        XCTAssertEqual(training.yearIndex(on: date(2026, 9, 1)), 2)
        XCTAssertEqual(training.yearIndex(on: date(2027, 8, 31)), 2)
        XCTAssertEqual(training.yearIndex(on: date(2027, 9, 1)), 3)
        XCTAssertEqual(training.yearIndex(on: date(2028, 8, 31)), 3)
        XCTAssertEqual(training.yearIndex(on: date(2029, 3, 1)), 3)

        XCTAssertTrue(DateKit.isSameDay(training.yearStart(2), date(2026, 9, 1)))
        XCTAssertTrue(DateKit.isSameDay(training.yearEnd(2), date(2027, 8, 31)))
    }

    func testLeapYearBoundariesStayOneTrainingYear() {
        let training = TrainingInfo(
            company: "",
            startDate: date(2027, 9, 1),
            endDate: date(2030, 8, 31)
        )
        XCTAssertEqual(training.yearIndex(on: date(2028, 2, 29)), 1)
        XCTAssertEqual(training.yearIndex(on: date(2028, 9, 1)), 2)
        XCTAssertTrue(DateKit.isSameDay(training.yearEnd(1), date(2028, 8, 31)))
    }

    func testTrainingYearProgressIsClamped() {
        let training = TrainingInfo(
            company: "",
            startDate: date(2025, 9, 1),
            endDate: date(2028, 8, 31)
        )
        let years = training.trainingYears

        XCTAssertEqual(years[0].progress(on: date(2025, 8, 1)), 0)
        XCTAssertEqual(years[0].progress(on: date(2026, 3, 1)), 0.5, accuracy: 0.01)
        XCTAssertEqual(years[0].progress(on: date(2026, 9, 1)), 1)
        XCTAssertEqual(years[2].progress(on: date(2027, 1, 1)), 0)
        XCTAssertTrue(years[1].contains(date(2027, 3, 15)))
        XCTAssertFalse(years[1].contains(date(2028, 3, 15)))
    }

    // MARK: - Blockunterricht & Berufsschultage

    func testSchoolDaysComeOnlyFromActualTimetable() {
        let (store, subjectID) = makeSyncedStore()
        addLesson(to: store, subjectID: subjectID, on: date(2026, 11, 9))
        addLesson(to: store, subjectID: subjectID, on: date(2026, 11, 11))

        XCTAssertTrue(store.usesSyncedTimetable)
        XCTAssertTrue(store.isSchoolDay(date(2026, 11, 9)))
        XCTAssertFalse(
            store.isSchoolDay(date(2026, 11, 10)),
            "Dienstag steht in der manuellen Wochenstruktur, hat aber keinen Unterricht"
        )
        XCTAssertTrue(store.isSchoolDay(date(2026, 11, 11)))
        XCTAssertFalse(store.isSchoolDay(date(2026, 11, 14)), "Samstag ist kein Berufsschultag")
    }

    func testCancelledLessonDoesNotCreateSchoolDay() {
        let (store, subjectID) = makeSyncedStore()
        addLesson(to: store, subjectID: subjectID, on: date(2026, 11, 12), kind: .cancelled)
        XCTAssertFalse(store.isSchoolDay(date(2026, 11, 12)))
    }

    func testBlocksMergeAcrossWeekendAndSplitAfterLongGap() {
        let (store, subjectID) = makeSyncedStore()
        for day in 9...13 {
            addLesson(to: store, subjectID: subjectID, on: date(2026, 11, day))
        }
        for day in 16...17 {
            addLesson(to: store, subjectID: subjectID, on: date(2026, 11, day))
        }
        addLesson(to: store, subjectID: subjectID, on: date(2026, 12, 2))

        let blocks = store.schoolBlocks(from: date(2026, 11, 1), to: date(2026, 12, 31))
        XCTAssertEqual(blocks.count, 2)
        XCTAssertEqual(blocks.first?.dayCount, 7)
        XCTAssertTrue(DateKit.isSameDay(blocks[0].start, date(2026, 11, 9)))
        XCTAssertTrue(DateKit.isSameDay(blocks[0].end, date(2026, 11, 17)))
        XCTAssertEqual(blocks.last?.dayCount, 1)
        XCTAssertTrue(DateKit.isSameDay(blocks[1].start, date(2026, 12, 2)))
    }

    func testNextSchoolDaySkipsDaysWithoutLessons() {
        let (store, subjectID) = makeSyncedStore()
        addLesson(to: store, subjectID: subjectID, on: date(2026, 11, 9))
        addLesson(to: store, subjectID: subjectID, on: date(2026, 11, 16))
        addLesson(to: store, subjectID: subjectID, on: date(2026, 11, 17))

        // Freitagabend: Montag ist der nächste echte Schultag.
        let fridayEvening = date(2026, 11, 13, hour: 18)
        XCTAssertTrue(DateKit.isSameDay(store.nextSchoolDay(at: fridayEvening) ?? Date(), date(2026, 11, 16)))

        // Montag nach Schulschluss: der Dienstag ist der nächste echte Schultag.
        let mondayEvening = date(2026, 11, 16, hour: 18)
        XCTAssertTrue(DateKit.isSameDay(store.nextSchoolDay(at: mondayEvening) ?? Date(), date(2026, 11, 17)))
    }

    func testNextSchoolDayJumpsToNextBlock() {
        let (store, subjectID) = makeSyncedStore()
        addLesson(to: store, subjectID: subjectID, on: date(2026, 11, 9))
        addLesson(to: store, subjectID: subjectID, on: date(2026, 11, 10))
        addLesson(to: store, subjectID: subjectID, on: date(2026, 12, 2))

        // Mittwoch nach dem ersten Block: der nächste Schultag liegt zwei Wochen später.
        let wednesday = date(2026, 11, 11, hour: 9)
        XCTAssertTrue(DateKit.isSameDay(store.nextSchoolDay(at: wednesday) ?? Date(), date(2026, 12, 2)))

        // Dienstagabend nach dem letzten Blocktag: derselbe nächste Block.
        let tuesdayEvening = date(2026, 11, 10, hour: 19)
        XCTAssertTrue(DateKit.isSameDay(store.nextSchoolDay(at: tuesdayEvening) ?? Date(), date(2026, 12, 2)))
    }

    func testEveningReminderUsesNextRealLessonDay() throws {
        let (store, subjectID) = makeSyncedStore()
        addLesson(to: store, subjectID: subjectID, on: date(2026, 11, 9))
        addLesson(to: store, subjectID: subjectID, on: date(2026, 11, 10))

        let now = date(2026, 11, 5, hour: 19) // Donnerstag
        let requests = NotificationCenterService.buildRequests(store: store, now: now)
        let request = try XCTUnwrap(requests.first { $0.identifier.hasPrefix("schulwerk.schoolday.") })
        XCTAssertEqual(request.content.title, "Morgen: Berufsschulblock")
        XCTAssertTrue(request.content.body.contains("Tag 1 von 2"))

        let trigger = try XCTUnwrap(request.trigger as? UNCalendarNotificationTrigger)
        XCTAssertEqual(trigger.dateComponents.day, 8)
        XCTAssertEqual(trigger.dateComponents.month, 11)
        XCTAssertEqual(trigger.dateComponents.hour, store.data.settings.notificationHour)
        XCTAssertFalse(trigger.repeats)
    }

    func testManualModeWithoutWebUntisUsesWeekdays() {
        let store = SchoolStore(directory: directory)
        store.data.settings.schoolWeekdays = [2]
        store.data.settings.schoolDaySource = .manual

        XCTAssertFalse(store.usesSyncedTimetable)
        XCTAssertTrue(store.isSchoolDay(date(2026, 12, 8)))
        XCTAssertFalse(store.isSchoolDay(date(2026, 12, 7)))
    }

    // MARK: - Datenmigration

    func testMigrationAddsTrainingYearsWithoutLosingData() throws {
        let subject = Subject(name: "Netzwerktechnik", shortCode: "NWT")
        var data = SchoolData()
        data.schemaVersion = 1
        data.subjects = [subject]
        data.training = TrainingInfo(
            company: "event it AG",
            startDate: date(2025, 9, 1),
            endDate: date(2028, 8, 31)
        )
        data.grades = [Grade(subjectID: subject.id, title: "Subnetting", value: 1.3)]
        data.assignments = [Assignment(title: "Übungsblatt")]
        data.milestones = [Milestone(title: "Zwischenprüfung", date: date(2027, 3, 1), kind: .exam)]

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        var object = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: encoder.encode(data)) as? [String: Any]
        )
        var training = try XCTUnwrap(object["training"] as? [String: Any])
        training.removeValue(forKey: "durationYears")
        object["training"] = training
        var settings = try XCTUnwrap(object["settings"] as? [String: Any])
        settings.removeValue(forKey: "schoolDaySource")
        object["settings"] = settings

        let fileURL = directory.appendingPathComponent("schulwerk.json")
        try JSONSerialization.data(withJSONObject: object).write(to: fileURL)

        let store = SchoolStore(directory: directory)
        XCTAssertEqual(store.data.schemaVersion, 2)
        XCTAssertEqual(store.data.training.years, 3)
        XCTAssertEqual(store.data.grades.count, 1)
        XCTAssertEqual(store.data.grades.first?.value, 1.3)
        XCTAssertEqual(store.data.assignments.count, 1)
        XCTAssertEqual(store.data.milestones.count, 1)
        XCTAssertEqual(store.data.settings.effectiveSchoolDaySource, .webUntis)
        XCTAssertTrue(DateKit.isSameDay(store.data.training.startDate, date(2025, 9, 1)))
        XCTAssertTrue(DateKit.isSameDay(store.data.training.endDate, date(2028, 8, 31)))
        XCTAssertEqual(store.trainingYearIndex(for: date(2026, 12, 8)), 2)
    }
}
