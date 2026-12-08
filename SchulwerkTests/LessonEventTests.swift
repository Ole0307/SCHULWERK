import XCTest
@testable import SCHULWERK

/// Tests für den Unterrichtsassistenten: Ereignisplanung aus dem echten
/// Stundenplan, stabile IDs, Dedupe, Ruhezeiten und geänderte Pläne.
@MainActor
final class LessonEventTests: XCTestCase {
    private var directory: URL!
    private var day: Date!
    private var subjectA: Subject!
    private var subjectB: Subject!
    private var teacherA: Teacher!
    private var teacherB: Teacher!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("schulwerk-lesson-events-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        day = DateKit.calendar.date(from: DateComponents(year: 2026, month: 3, day: 10))!
        subjectA = Subject(name: "LF 8-1", shortCode: "LF8-1")
        subjectB = Subject(name: "Netzwerktechnik", shortCode: "NET")
        teacherA = Teacher(name: "Frau Meyer", shortCode: "MEY")
        teacherB = Teacher(name: "Herr Klein", shortCode: "KLE")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    // MARK: - Hilfen

    private func makeStore(
        lessons: [Lesson],
        changes: [WebUntisChange] = [],
        settings: LessonNotificationSettings = LessonNotificationSettings()
    ) -> SchoolStore {
        let store = SchoolStore(directory: directory)
        var data = SchoolData()
        data.subjects = [subjectA, subjectB]
        data.teachers = [teacherA, teacherB]
        data.settings.schoolWeekdays = [1, 2, 3, 4, 5]
        data.settings.schoolDaySource = .webUntis
        data.settings.lessonNotifications = settings
        data.lessons = lessons
        var webUntis = WebUntisState()
        webUntis.changes = changes
        data.webUntis = webUntis
        store.data = data
        return store
    }

    private func lesson(
        _ subject: Subject,
        teacher: Teacher? = nil,
        room: String,
        from start: Int,
        to end: Int,
        kind: LessonKind = .regular,
        externalID: String
    ) -> Lesson {
        Lesson(
            weekday: DateKit.weekdayNumber(day),
            startMinutes: start,
            endMinutes: end,
            subjectID: subject.id,
            teacherID: (teacher ?? teacherA).id,
            room: room,
            kind: kind,
            date: day,
            origin: .webUntis,
            externalID: externalID
        )
    }

    private func change(
        _ kind: WebUntisChangeKind,
        from start: Int,
        to end: Int,
        originalRoom: String = "",
        room: String = "",
        originalTeacher: String = "",
        teacher: String = ""
    ) -> WebUntisChange {
        WebUntisChange(
            key: UUID().uuidString,
            kind: kind,
            date: day,
            startMinutes: start,
            endMinutes: end,
            teacher: teacher,
            originalTeacher: originalTeacher,
            room: room,
            originalRoom: originalRoom,
            firstSeenAt: day,
            lastSeenAt: day
        )
    }

    private func events(_ store: SchoolStore) -> [LessonEvent] {
        LessonEventEngine.events(store: store, now: day)
    }

    private func event(_ kind: LessonEventKind, in events: [LessonEvent]) -> LessonEvent? {
        events.first { $0.kind == kind }
    }

    // MARK: - Planung

    func testLessonStartBreakAndEnd() {
        let store = makeStore(lessons: [
            lesson(subjectA, room: "3.01", from: 8 * 60, to: 9 * 60 + 30, externalID: "a1"),
            lesson(subjectB, room: "204", from: 10 * 60, to: 11 * 60 + 30, externalID: "b1")
        ])

        let all = events(store)
        let start = event(.lessonStart, in: all)
        XCTAssertEqual(start?.subject, "LF 8-1")
        XCTAssertEqual(start?.room, "3.01")
        XCTAssertEqual(start?.teacher, "Frau Meyer")
        XCTAssertEqual(start?.fireAt, DateKit.date(on: day, minutes: 8 * 60))

        let pause = event(.breakStart, in: all)
        XCTAssertEqual(pause?.fireAt, DateKit.date(on: day, minutes: 9 * 60 + 30))
        XCTAssertEqual(pause?.breakMinutes, 30)
        XCTAssertEqual(pause?.nextSubject, "Netzwerktechnik")
        XCTAssertEqual(pause?.nextRoom, "204")

        let end = event(.lessonEnd, in: all)
        XCTAssertEqual(end?.subject, "Netzwerktechnik")
        XCTAssertEqual(end?.fireAt, DateKit.date(on: day, minutes: 11 * 60 + 30))
        XCTAssertNil(end?.nextSubject)
        XCTAssertTrue(end?.detailLines.contains("Für heute beendet.") == true)
    }

    func testContiguousBlockIsOneLesson() {
        let store = makeStore(lessons: [
            lesson(subjectA, room: "3.01", from: 8 * 60, to: 9 * 60 + 30, externalID: "a1"),
            lesson(subjectA, room: "3.01", from: 9 * 60 + 30, to: 11 * 60, externalID: "a2")
        ])

        let all = events(store)
        XCTAssertEqual(all.filter { $0.kind == .lessonStart }.count, 1)
        XCTAssertEqual(all.filter { $0.kind == .lessonStart }.first?.fireAt,
                       DateKit.date(on: day, minutes: 8 * 60))
        XCTAssertTrue(all.filter { $0.kind == .breakStart }.isEmpty)
        XCTAssertEqual(all.filter { $0.kind == .lessonEnd }.first?.fireAt,
                       DateKit.date(on: day, minutes: 11 * 60))
    }

    func testCancelledLessonReferencesNextRealLesson() {
        let store = makeStore(lessons: [
            lesson(subjectA, room: "3.01", from: 8 * 60, to: 9 * 60 + 30, kind: .cancelled, externalID: "a1"),
            lesson(subjectB, room: "204", from: 10 * 60, to: 11 * 60 + 30, externalID: "b1")
        ])

        let all = events(store)
        let cancelled = event(.cancelled, in: all)
        XCTAssertEqual(cancelled?.subject, "LF 8-1")
        XCTAssertEqual(cancelled?.fireAt, DateKit.date(on: day, minutes: 8 * 60))
        XCTAssertEqual(cancelled?.nextSubject, "Netzwerktechnik")
        XCTAssertEqual(cancelled?.nextStartMinutes, 10 * 60)
        XCTAssertTrue(all.filter { $0.kind == .lessonStart }.allSatisfy { $0.subject == "Netzwerktechnik" })
    }

    func testRoomChangeReplacesLessonStart() {
        let store = makeStore(
            lessons: [lesson(subjectA, room: "3.07", from: 8 * 60, to: 9 * 60 + 30, externalID: "a1")],
            changes: [change(.roomChange, from: 8 * 60, to: 9 * 60 + 30, originalRoom: "3.01", room: "3.07")]
        )

        let all = events(store)
        let roomChange = event(.roomChange, in: all)
        XCTAssertEqual(roomChange?.previousRoom, "3.01")
        XCTAssertEqual(roomChange?.room, "3.07")
        XCTAssertEqual(roomChange?.fireAt, DateKit.date(on: day, minutes: 8 * 60))
        XCTAssertNil(event(.lessonStart, in: all))
    }

    func testTeacherChangeReplacesLessonStart() {
        let store = makeStore(
            lessons: [lesson(subjectA, teacher: teacherB, room: "3.01", from: 8 * 60, to: 9 * 60 + 30, externalID: "a1")],
            changes: [change(.teacherChange, from: 8 * 60, to: 9 * 60 + 30, originalTeacher: "Frau Meyer", teacher: "Herr Klein")]
        )

        let all = events(store)
        let substitution = event(.teacherChange, in: all)
        XCTAssertEqual(substitution?.previousTeacher, "Frau Meyer")
        XCTAssertEqual(substitution?.teacher, "Herr Klein")
        XCTAssertNil(event(.lessonStart, in: all))
    }

    func testEventIdentifiersAreStable() {
        let store = makeStore(lessons: [
            lesson(subjectA, room: "3.01", from: 8 * 60, to: 9 * 60 + 30, externalID: "a1")
        ])
        let first = events(store).map(\.id)
        let second = events(store).map(\.id)
        XCTAssertEqual(first, second)
        XCTAssertEqual(Set(first).count, first.count)
    }

    // MARK: - Dedupe

    func testSchedulerDeliversEachEventOnce() {
        let store = makeStore(lessons: [
            lesson(subjectA, room: "3.01", from: 8 * 60, to: 9 * 60 + 30, externalID: "a1")
        ])
        let scheduler = LessonEventScheduler(store: store, appState: AppState())
        var delivered: [LessonEvent] = []
        scheduler.onDeliver = { event, _ in delivered.append(event) }

        scheduler.tick(now: DateKit.date(on: day, minutes: 8 * 60))
        scheduler.tick(now: DateKit.date(on: day, minutes: 8 * 60 + 1))

        XCTAssertEqual(delivered.count, 1)
        XCTAssertEqual(delivered.first?.kind, .lessonStart)
    }

    func testLaunchDuringLessonDoesNotNotifyPastStart() {
        let store = makeStore(lessons: [
            lesson(subjectA, room: "3.01", from: 8 * 60, to: 9 * 60 + 30, externalID: "a1")
        ])
        let scheduler = LessonEventScheduler(store: store, appState: AppState())
        var delivered: [LessonEvent] = []
        scheduler.onDeliver = { event, _ in delivered.append(event) }

        scheduler.tick(now: DateKit.date(on: day, minutes: 8 * 60 + 20))

        XCTAssertTrue(delivered.isEmpty)
        XCTAssertTrue(store.data.lessonNotificationState?.processedEventIDs.isEmpty == false)
    }

    func testWakeDoesNotRepeatDeliveredEvent() {
        let store = makeStore(lessons: [
            lesson(subjectA, room: "3.01", from: 8 * 60, to: 9 * 60 + 30, externalID: "a1")
        ])
        let scheduler = LessonEventScheduler(store: store, appState: AppState())
        var delivered: [LessonEvent] = []
        scheduler.onDeliver = { event, _ in delivered.append(event) }

        scheduler.tick(now: DateKit.date(on: day, minutes: 8 * 60))
        // Aufwachen mitten in der Stunde: kein erneutes Popup.
        scheduler.tick(now: DateKit.date(on: day, minutes: 8 * 60 + 12))

        XCTAssertEqual(delivered.count, 1)
    }

    func testQuietHoursSuppressButMarkEvent() {
        var settings = LessonNotificationSettings()
        settings.quietHoursEnabled = true
        settings.quietFromHour = 7
        settings.quietToHour = 12
        let store = makeStore(
            lessons: [lesson(subjectA, room: "3.01", from: 8 * 60, to: 9 * 60 + 30, externalID: "a1")],
            settings: settings
        )
        let scheduler = LessonEventScheduler(store: store, appState: AppState())
        var delivered: [LessonEvent] = []
        scheduler.onDeliver = { event, _ in delivered.append(event) }

        scheduler.tick(now: DateKit.date(on: day, minutes: 8 * 60))

        XCTAssertTrue(delivered.isEmpty)
        XCTAssertTrue(store.data.lessonNotificationState?.processedEventIDs.contains(where: { $0.hasPrefix("lessonStart") }) == true)
    }

    func testQuietHoursWrapMidnight() {
        var settings = LessonNotificationSettings()
        settings.quietHoursEnabled = true
        settings.quietFromHour = 22
        settings.quietToHour = 6

        let evening = DateKit.calendar.date(bySettingHour: 23, minute: 0, second: 0, of: day)!
        let morning = DateKit.calendar.date(bySettingHour: 7, minute: 0, second: 0, of: day)!
        XCTAssertTrue(settings.isQuiet(at: evening))
        XCTAssertFalse(settings.isQuiet(at: morning))
    }

    func testDisabledKindsAreNotDelivered() {
        var settings = LessonNotificationSettings()
        settings.showLessonStart = false
        let store = makeStore(
            lessons: [lesson(subjectA, room: "3.01", from: 8 * 60, to: 9 * 60 + 30, externalID: "a1")],
            settings: settings
        )
        let scheduler = LessonEventScheduler(store: store, appState: AppState())
        var delivered: [LessonEvent] = []
        scheduler.onDeliver = { event, _ in delivered.append(event) }

        scheduler.tick(now: DateKit.date(on: day, minutes: 8 * 60))

        XCTAssertTrue(delivered.isEmpty)
    }

    func testNextLessonPreview() {
        var settings = LessonNotificationSettings()
        settings.showNextLesson = true
        let store = makeStore(
            lessons: [
                lesson(subjectA, room: "3.01", from: 8 * 60, to: 9 * 60 + 30, externalID: "a1"),
                lesson(subjectB, room: "204", from: 10 * 60 + 30, to: 12 * 60, externalID: "b1")
            ],
            settings: settings
        )
        let scheduler = LessonEventScheduler(store: store, appState: AppState())
        var delivered: [LessonEvent] = []
        scheduler.onDeliver = { event, _ in delivered.append(event) }

        scheduler.tick(now: DateKit.date(on: day, minutes: 10 * 60 + 20))

        XCTAssertEqual(delivered.first?.kind, .nextLesson)
        XCTAssertEqual(delivered.first?.nextSubject, "Netzwerktechnik")
        XCTAssertEqual(delivered.first?.nextStartMinutes, 10 * 60 + 30)
    }

    func testTimetableChangeDoesNotDuplicateStartNotification() {
        let store = makeStore(lessons: [
            lesson(subjectA, room: "3.01", from: 8 * 60, to: 9 * 60 + 30, externalID: "a1")
        ])
        let scheduler = LessonEventScheduler(store: store, appState: AppState())
        var delivered: [LessonEvent] = []
        scheduler.onDeliver = { event, _ in delivered.append(event) }

        scheduler.tick(now: DateKit.date(on: day, minutes: 8 * 60))
        XCTAssertEqual(delivered.count, 1)

        // WebUntis meldet später eine Raumänderung für dieselbe Stunde.
        store.data.webUntis?.changes = [
            change(.roomChange, from: 8 * 60, to: 9 * 60 + 30, originalRoom: "3.01", room: "3.07")
        ]
        store.data.lessons[0].room = "3.07"
        scheduler.tick(now: DateKit.date(on: day, minutes: 8 * 60 + 20))

        XCTAssertEqual(delivered.count, 1)
        XCTAssertEqual(delivered.first?.kind, .lessonStart)
    }
}
