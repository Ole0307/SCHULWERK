import XCTest
@testable import SCHULWERK

final class DashboardSchoolDayTests: XCTestCase {
    private var directory: URL!

    private var day: Date {
        DateKit.calendar.date(from: DateComponents(year: 2026, month: 12, day: 8))!
    }

    private func time(_ hour: Int, _ minute: Int = 0) -> Date {
        DateKit.date(on: day, minutes: hour * 60 + minute)
    }

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("schulwerk-dashboard-school-day-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func makeStore(
        cancelled: Bool = false,
        allCancelled: Bool = false,
        withHoliday: Bool = false
    ) -> SchoolStore {
        let network = Subject(name: "Netzwerktechnik", shortCode: "NET")
        let systems = Subject(name: "IT-Systeme", shortCode: "ITS")
        let support = Subject(name: "Fachsupport", shortCode: "FS")
        let teacher = Teacher(name: "Müller", shortCode: "MUE")

        var data = SchoolData()
        data.subjects = [network, systems, support]
        data.teachers = [teacher]
        data.holidays = withHoliday
            ? [SchoolHoliday(name: "Testferien", start: day, end: day, kind: .vacation)]
            : []
        data.settings.schoolWeekdays = [DateKit.weekdayNumber(day)]
        data.settings.schoolDaySource = .manual
        data.lessons = [
            Lesson(
                weekday: DateKit.weekdayNumber(day),
                startMinutes: 8 * 60,
                endMinutes: 9 * 60 + 30,
                subjectID: network.id,
                teacherID: teacher.id,
                room: "A204",
                kind: cancelled ? .cancelled : .regular
            ),
            Lesson(
                weekday: DateKit.weekdayNumber(day),
                startMinutes: 10 * 60,
                endMinutes: 11 * 60 + 30,
                subjectID: systems.id,
                room: "B112"
            ),
            Lesson(
                weekday: DateKit.weekdayNumber(day),
                startMinutes: 12 * 60,
                endMinutes: 13 * 60,
                subjectID: support.id,
                room: "C003"
            )
        ]

        if cancelled {
            data.lessons[0].kind = .cancelled
        }
        if allCancelled {
            for index in data.lessons.indices {
                data.lessons[index].kind = .cancelled
            }
        }

        let store = SchoolStore(directory: directory)
        store.data = data
        return store
    }

    func testBeforeSchoolFocusesFirstLessonAndListsFollowingWithBreaks() {
        let model = SchoolDayDashboardModel.build(store: makeStore(), now: time(7, 30))

        XCTAssertEqual(model.phase, .before)
        XCTAssertNil(model.current)
        XCTAssertEqual(model.focus?.subject, "Netzwerktechnik")
        XCTAssertEqual(model.focus?.room, "A204")
        XCTAssertEqual(model.focus?.teacher, "Müller")
        XCTAssertEqual(model.minutesUntilFocus(at: time(7, 30)), 30)
        XCTAssertEqual(model.items.count, 4)

        guard case .pause(let firstBreak) = model.items[0] else {
            return XCTFail("Pause vor der zweiten Stunde erwartet")
        }
        XCTAssertEqual(firstBreak, 30)
        XCTAssertEqual(model.items[1].lesson?.subject, "IT-Systeme")
        guard case .pause(let secondBreak) = model.items[2] else {
            return XCTFail("Pause vor der dritten Stunde erwartet")
        }
        XCTAssertEqual(secondBreak, 30)
        XCTAssertEqual(model.items[3].lesson?.subject, "Fachsupport")
    }

    func testDuringLessonUsesCurrentLessonAndProgress() {
        let now = time(8, 30)
        let model = SchoolDayDashboardModel.build(store: makeStore(), now: now)

        XCTAssertEqual(model.phase, .current)
        XCTAssertEqual(model.current?.subject, "Netzwerktechnik")
        XCTAssertEqual(model.focus?.subject, "Netzwerktechnik")
        XCTAssertEqual(model.progress(at: now), 1.0 / 3.0, accuracy: 0.0001)
        XCTAssertEqual(model.remainingMinutes(at: now), 60)
        XCTAssertEqual(model.followingLessonCount, 2)
    }

    func testBreakMovesFocusToNextLesson() {
        let now = time(9, 45)
        let model = SchoolDayDashboardModel.build(store: makeStore(), now: now)

        XCTAssertEqual(model.phase, .pause)
        XCTAssertNil(model.current)
        XCTAssertEqual(model.focus?.subject, "IT-Systeme")
        XCTAssertEqual(model.minutesUntilFocus(at: now), 15)
        XCTAssertEqual(model.items.count, 2)
        XCTAssertEqual(model.items[1].lesson?.subject, "Fachsupport")
    }

    func testAfterLastLessonShowsFinished() {
        let model = SchoolDayDashboardModel.build(store: makeStore(), now: time(13, 30))

        XCTAssertEqual(model.phase, .finished)
        XCTAssertNil(model.focus)
        XCTAssertTrue(model.items.isEmpty)
        XCTAssertEqual(model.lessons.count, 3)
    }

    func testNoLessonsAndCancelledOnlyAreFree() {
        let emptyModel = SchoolDayDashboardModel.build(store: makeStore(allCancelled: true), now: time(8, 30))
        XCTAssertEqual(emptyModel.phase, .noLessons)
        XCTAssertTrue(emptyModel.lessons.isEmpty)

        let holidayModel = SchoolDayDashboardModel.build(
            store: makeStore(withHoliday: true),
            now: time(8, 30)
        )
        XCTAssertEqual(holidayModel.phase, .noLessons)
        XCTAssertNil(holidayModel.focus)
    }

    func testCancelledFirstLessonIsSkipped() {
        let model = SchoolDayDashboardModel.build(store: makeStore(cancelled: true), now: time(8, 30))

        XCTAssertEqual(model.phase, .before)
        XCTAssertNil(model.current)
        XCTAssertEqual(model.focus?.subject, "IT-Systeme")
        XCTAssertEqual(model.lessons.count, 2)
    }

    func testStoreWithoutLessonsIsFree() {
        let subject = Subject(name: "Netzwerktechnik", shortCode: "NET")
        var data = SchoolData()
        data.subjects = [subject]
        data.settings.schoolWeekdays = [DateKit.weekdayNumber(day)]
        data.settings.schoolDaySource = .manual
        data.lessons = []

        let store = SchoolStore(directory: directory)
        store.data = data

        let model = SchoolDayDashboardModel.build(store: store, now: time(10))
        XCTAssertEqual(model.phase, .noLessons)
        XCTAssertTrue(model.items.isEmpty)
    }
}
