import XCTest
@testable import SCHULWERK

final class SchoolDayProgressTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private var day: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 8))!
    }

    private func time(_ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: hour, minute: minute))!
    }

    private func lesson(
        _ start: Int,
        _ end: Int,
        kind: LessonKind = .regular,
        origin: EntryOrigin = .webUntis
    ) -> Lesson {
        Lesson(
            weekday: 2,
            startMinutes: start,
            endMinutes: end,
            subjectID: UUID(),
            kind: kind,
            date: day,
            origin: origin
        )
    }

    private func minutes(_ hour: Int, _ minute: Int = 0) -> Int {
        hour * 60 + minute
    }

    func testBeforeFirstLessonIsZero() {
        let progress = SchoolDayProgress.make(
            lessons: [lesson(minutes(8), minutes(9, 30))],
            on: day,
            calendar: calendar
        )

        XCTAssertEqual(progress.phase(at: time(7, 59)), .before)
        XCTAssertEqual(progress.fraction(at: time(7, 59)), 0, accuracy: 0.0001)
        XCTAssertEqual(progress.percent(at: time(7, 59)), 0)
        XCTAssertEqual(progress.phase(at: time(8)), .during)
        XCTAssertEqual(progress.fraction(at: time(8)), 0, accuracy: 0.0001)
    }

    func testTimeRangeUsesFirstStartAndLastEnd() {
        let progress = SchoolDayProgress.make(
            lessons: [
                lesson(minutes(9, 50), minutes(11, 20)),
                lesson(minutes(13), minutes(15))
            ],
            on: day,
            calendar: calendar
        )

        XCTAssertEqual(progress.timeRangeText, "09:50–15:00")
    }

    func testBreakBetweenLessonsCountsTowardSpan() {
        let progress = SchoolDayProgress.make(
            lessons: [
                lesson(minutes(8), minutes(9, 30)),
                lesson(minutes(11), minutes(12, 30)),
                lesson(minutes(14), minutes(16))
            ],
            on: day,
            calendar: calendar
        )

        // 08:00–16:00 = 8 Stunden. Um 10:00 sind 2 Stunden vergangen,
        // obwohl dort eine Freistunde liegt.
        XCTAssertEqual(progress.fraction(at: time(10)), 0.25, accuracy: 0.0001)
        XCTAssertEqual(progress.percent(at: time(10)), 25)
        XCTAssertEqual(progress.fraction(at: time(12)), 0.5, accuracy: 0.0001)
        XCTAssertEqual(progress.lessonCount, 3)
    }

    func testEndOfLastLessonIsHundredPercent() {
        let progress = SchoolDayProgress.make(
            lessons: [lesson(minutes(8), minutes(9, 30)), lesson(minutes(11), minutes(16))],
            on: day,
            calendar: calendar
        )

        XCTAssertEqual(progress.fraction(at: time(16)), 1, accuracy: 0.0001)
        XCTAssertEqual(progress.percent(at: time(16)), 100)
        XCTAssertEqual(progress.phase(at: time(16)), .after)
        XCTAssertEqual(progress.fraction(at: time(18)), 1, accuracy: 0.0001)
        XCTAssertEqual(progress.percent(at: time(18)), 100)
    }

    func testCancelledLessonsDoNotExtendTheSpan() {
        let progress = SchoolDayProgress.make(
            lessons: [
                lesson(minutes(7, 30), minutes(8), kind: .cancelled),
                lesson(minutes(8), minutes(9)),
                lesson(minutes(10), minutes(11), kind: .cancelled)
            ],
            on: day,
            calendar: calendar
        )

        XCTAssertEqual(progress.start, time(8))
        XCTAssertEqual(progress.end, time(9))
        XCTAssertEqual(progress.timeRangeText, "08:00–09:00")
        XCTAssertEqual(progress.lessonCount, 1)
        XCTAssertEqual(progress.fraction(at: time(8, 30)), 0.5, accuracy: 0.0001)
    }

    func testNoLessonsShowRestingState() {
        let free = SchoolDayProgress.make(lessons: [], on: day, calendar: calendar)
        XCTAssertFalse(free.hasLessons)
        XCTAssertEqual(free.phase(at: time(12)), .noSchool)
        XCTAssertNil(free.percent(at: time(12)))
        XCTAssertEqual(free.shortText(at: time(12)), "frei")
        XCTAssertEqual(free.timeRangeText, "Heute frei")
        XCTAssertEqual(free.label(at: time(12)), "Kein Unterricht heute")
    }

    func testHolidayOverridesExistingLessons() {
        let holiday = SchoolDayProgress.make(
            lessons: [lesson(minutes(8), minutes(12))],
            on: day,
            calendar: calendar,
            holidayName: "Weihnachtsferien"
        )
        XCTAssertFalse(holiday.hasLessons)
        XCTAssertTrue(holiday.isSchoolFree)
        XCTAssertEqual(holiday.phase(at: time(10)), .noSchool)
        XCTAssertNil(holiday.percent(at: time(10)))
        XCTAssertEqual(holiday.timeRangeText, "Heute frei")
        XCTAssertTrue(holiday.label(at: time(10)).contains("Weihnachtsferien"))
    }

    func testScheduleChangeRecomputesSpan() {
        let beforeChange = SchoolDayProgress.make(
            lessons: [lesson(minutes(8), minutes(12))],
            on: day,
            calendar: calendar
        )
        XCTAssertEqual(beforeChange.fraction(at: time(13)), 1, accuracy: 0.0001)
        XCTAssertEqual(beforeChange.timeRangeText, "08:00–12:00")

        let afterChange = SchoolDayProgress.make(
            lessons: [lesson(minutes(8), minutes(12)), lesson(minutes(12), minutes(14))],
            on: day,
            calendar: calendar
        )
        XCTAssertEqual(afterChange.fraction(at: time(13)), 5.0 / 6.0, accuracy: 0.0001)
        XCTAssertEqual(afterChange.percent(at: time(13)), 83)
        XCTAssertEqual(afterChange.timeRangeText, "08:00–14:00")
    }

    @MainActor
    func testStoreUsesDatedWebUntisLessonsForProgress() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("schulwerk-school-day-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let subject = Subject(name: "Netzwerktechnik", shortCode: "NET")
        let store = SchoolStore(directory: directory)
        let storeDay = DateKit.calendar.date(from: DateComponents(year: 2026, month: 12, day: 8))!
        var data = SchoolData()
        data.subjects = [subject]
        data.settings.schoolDaySource = .webUntis
        data.lessons = [
            Lesson(
                weekday: DateKit.weekdayNumber(storeDay),
                startMinutes: minutes(8),
                endMinutes: minutes(10),
                subjectID: subject.id,
                date: storeDay,
                origin: .webUntis
            ),
            Lesson(
                weekday: DateKit.weekdayNumber(storeDay),
                startMinutes: minutes(10),
                endMinutes: minutes(12),
                subjectID: subject.id,
                date: storeDay,
                origin: .webUntis
            )
        ]
        store.data = data

        let progress = store.schoolDayProgress(at: DateKit.date(on: storeDay, minutes: minutes(9)))
        XCTAssertEqual(progress.lessonCount, 2)
        XCTAssertEqual(progress.timeRangeText, "08:00–12:00")
        XCTAssertEqual(progress.phase(at: DateKit.date(on: storeDay, minutes: minutes(7))), .before)
        XCTAssertEqual(progress.percent(at: DateKit.date(on: storeDay, minutes: minutes(9))), 25)
        XCTAssertEqual(progress.phase(at: DateKit.date(on: storeDay, minutes: minutes(12))), .after)
        XCTAssertEqual(progress.percent(at: DateKit.date(on: storeDay, minutes: minutes(12))), 100)
    }
}
