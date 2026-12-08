import XCTest
@testable import SCHULWERK

/// Regressionstests für kontextbezogene Schnellnotizen aus der Menüleiste:
/// Erkennung der laufenden Stunde, Fachzuordnung, Datum, optionaler
/// Stundenbezug sowie Aufgaben und allgemeine Notizen.
@MainActor
final class QuickNoteContextTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("schulwerk-quicknote-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    // MARK: - Hilfen

    private func makeStore() -> (store: SchoolStore, subject: Subject, teacher: Teacher, lesson: Lesson) {
        let store = SchoolStore(directory: directory)
        let teacher = Teacher(name: "Frau Meyer", shortCode: "MEY")
        let subject = Subject(name: "LF 8-1", shortCode: "LF8-1", teacherID: teacher.id)
        let day = DateKit.startOfDay(Date())

        var data = SchoolData()
        data.subjects = [subject]
        data.teachers = [teacher]
        data.settings.schoolWeekdays = [1, 2, 3, 4, 5]
        data.settings.schoolDaySource = .webUntis

        let lesson = Lesson(
            weekday: DateKit.weekdayNumber(day),
            startMinutes: 10 * 60 + 35,
            endMinutes: 11 * 60 + 20,
            subjectID: subject.id,
            teacherID: teacher.id,
            room: "3.01",
            date: day,
            origin: .webUntis,
            externalID: "stunde-1"
        )
        data.lessons = [lesson]
        store.data = data
        return (store, subject, teacher, lesson)
    }

    private func time(hour: Int, minute: Int) -> Date {
        DateKit.calendar.date(
            bySettingHour: hour,
            minute: minute,
            second: 0,
            of: DateKit.startOfDay(Date())
        ) ?? Date()
    }

    private func makeSubject(at index: Int) -> Subject {
        Subject(name: "Fach \(index)", shortCode: "F\(index)")
    }

    // MARK: - Unterrichtskontext

    func testCurrentLessonContextDescribesRunningLesson() throws {
        let (store, subject, _, lesson) = makeStore()

        let context = try XCTUnwrap(LessonContext.current(store: store, now: time(hour: 10, minute: 45)))

        XCTAssertEqual(context.lessonID, lesson.id)
        XCTAssertEqual(context.subjectID, subject.id)
        XCTAssertEqual(context.subjectName, "LF 8-1")
        XCTAssertEqual(context.teacher, "Frau Meyer")
        XCTAssertEqual(context.room, "3.01")
        XCTAssertEqual(context.timeRange, "10:35 – 11:20")
        XCTAssertEqual(context.lessonNumber, 1)
        XCTAssertEqual(context.lessonCount, 1)
        XCTAssertEqual(context.date, DateKit.startOfDay(Date()))
        XCTAssertTrue(context.roomAndTime.contains("Raum 3.01"))
    }

    func testNoContextOutsideLessonTime() {
        let (store, _, _, _) = makeStore()

        XCTAssertNil(LessonContext.current(store: store, now: time(hour: 11, minute: 20)))
        XCTAssertNil(LessonContext.current(store: store, now: time(hour: 8, minute: 0)))
    }

    func testCancelledLessonNeverProvidesContext() {
        let (store, _, _, _) = makeStore()
        store.data.lessons[0].kind = .cancelled

        XCTAssertNil(LessonContext.current(store: store, now: time(hour: 10, minute: 45)))
    }

    // MARK: - Schnellnotiz mit Kontext

    func testQuickNoteFromContextLinksSubjectDateAndLesson() throws {
        let (store, subject, _, lesson) = makeStore()
        let context = try XCTUnwrap(LessonContext.current(store: store, now: time(hour: 10, minute: 45)))

        var draft = QuickNoteDraft()
        draft.text = "  Aufgabe: VLAN-Konfiguration für nächste Woche vorbereiten.\nDetails folgen  "
        draft.subjectID = subject.id
        draft.category = .content
        draft.date = time(hour: 10, minute: 45)
        draft.includeDate = true
        draft.linkLesson = true

        let outcome = try XCTUnwrap(MenuBarQuickNote.save(draft: draft, context: context, in: store))
        guard case .note(let note) = outcome else { return XCTFail("Es muss eine Notiz entstehen") }

        XCTAssertEqual(store.data.notes.count, 1)
        XCTAssertEqual(note.title, "Aufgabe: VLAN-Konfiguration für nächste Woche vorbereiten.")
        XCTAssertEqual(note.body, "Aufgabe: VLAN-Konfiguration für nächste Woche vorbereiten.\nDetails folgen")
        XCTAssertEqual(note.subjectID, subject.id)
        XCTAssertEqual(note.category, .content)
        XCTAssertEqual(note.date, DateKit.startOfDay(Date()))
        XCTAssertEqual(note.lessonID, lesson.id)
        XCTAssertTrue(note.lessonContext.contains("LF 8-1"))
        XCTAssertTrue(note.lessonContext.contains("Raum 3.01"))
        XCTAssertTrue(note.lessonContext.contains("10:35 – 11:20"))
    }

    func testQuickNoteWithoutLessonLinkKeepsSubjectOnly() throws {
        let (store, subject, _, _) = makeStore()
        let context = try XCTUnwrap(LessonContext.current(store: store, now: time(hour: 10, minute: 45)))

        var draft = QuickNoteDraft()
        draft.text = "Mitschrift: VLANs"
        draft.subjectID = subject.id
        draft.linkLesson = false

        let outcome = try XCTUnwrap(MenuBarQuickNote.save(draft: draft, context: context, in: store))
        guard case .note(let note) = outcome else { return XCTFail("Es muss eine Notiz entstehen") }

        XCTAssertEqual(note.subjectID, subject.id)
        XCTAssertNil(note.lessonID)
        XCTAssertEqual(note.lessonContext, "")
        XCTAssertEqual(note.category, .note)
    }

    func testGeneralQuickNoteHasNoSubjectAndNoLesson() throws {
        let (store, _, _, _) = makeStore()

        var draft = QuickNoteDraft()
        draft.text = "Allgemeine Idee"
        draft.subjectID = nil
        draft.linkLesson = false

        let outcome = try XCTUnwrap(MenuBarQuickNote.save(draft: draft, context: nil, in: store))
        guard case .note(let note) = outcome else { return XCTFail("Es muss eine Notiz entstehen") }

        XCTAssertNil(note.subjectID)
        XCTAssertNil(note.lessonID)
        XCTAssertEqual(note.lessonContext, "")
        XCTAssertEqual(note.category, .note)
    }

    func testQuickTaskFromContextCreatesAssignment() throws {
        let (store, subject, _, _) = makeStore()

        var draft = QuickNoteDraft()
        draft.kind = .task
        draft.text = "Aufgabe: VLAN-Konfiguration vorbereiten"
        draft.subjectID = subject.id
        draft.category = .task
        draft.includeDate = true
        draft.date = Date()

        let outcome = try XCTUnwrap(MenuBarQuickNote.save(draft: draft, context: nil, in: store))
        guard case .task(let assignment) = outcome else { return XCTFail("Es muss eine Aufgabe entstehen") }

        XCTAssertTrue(store.data.notes.isEmpty)
        XCTAssertEqual(store.data.assignments.count, 1)
        XCTAssertEqual(assignment.kind, .task)
        XCTAssertEqual(assignment.subjectID, subject.id)
        XCTAssertEqual(assignment.title, "Aufgabe: VLAN-Konfiguration vorbereiten")
        XCTAssertEqual(assignment.details, "Aufgabe: VLAN-Konfiguration vorbereiten")
        XCTAssertEqual(assignment.dueDate, DateKit.startOfDay(Date()))
    }

    func testEmptyQuickNoteIsNotPersisted() {
        let (store, _, _, _) = makeStore()

        var draft = QuickNoteDraft()
        draft.text = "   \n  "

        XCTAssertNil(MenuBarQuickNote.save(draft: draft, context: nil, in: store))
        XCTAssertTrue(store.data.notes.isEmpty)
        XCTAssertTrue(store.data.assignments.isEmpty)
    }

    // MARK: - Datenmigration & Fachzuordnung

    func testLegacyNoteDecodesWithoutCategoryAndLessonContext() throws {
        struct LegacyNote: Encodable {
            var id = UUID()
            var title = "Alte Notiz"
            var body = "Inhalt"
            var folder = "Allgemein"
            var tags: [String] = []
            var isPinned = false
            var createdAt = Date()
            var updatedAt = Date()
            var subjectID: UUID?
            var attachments: [Attachment] = []
        }

        let legacy = LegacyNote()
        let data = try JSONEncoder().encode(legacy)
        let note = try JSONDecoder().decode(Note.self, from: data)

        XCTAssertEqual(note.title, "Alte Notiz")
        XCTAssertEqual(note.category, .note)
        XCTAssertNil(note.lessonID)
        XCTAssertEqual(note.lessonContext, "")
    }

    func testNoteCategorySurvivesRoundTrip() throws {
        var note = Note(title: "Prüfung", body: "Themen", category: .examPreparation, lessonID: UUID(), lessonContext: "LF 8-1 · Raum 3.01")
        note.date = Date()

        let data = try JSONEncoder().encode(note)
        let decoded = try JSONDecoder().decode(Note.self, from: data)

        XCTAssertEqual(decoded.category, .examPreparation)
        XCTAssertEqual(decoded.lessonContext, "LF 8-1 · Raum 3.01")
        XCTAssertNotNil(decoded.lessonID)
        XCTAssertNotNil(decoded.date)
    }

    func testNotesCanBeCollectedPerSubjectAndCategory() {
        let (store, subject, _, _) = makeStore()
        let other = makeSubject(at: 2)
        store.data.subjects.append(other)

        var transcript = Note(title: "Mitschrift", subjectID: subject.id, category: .transcript)
        transcript.date = Date()
        store.data.notes.append(transcript)
        store.data.notes.append(Note(title: "Hinweis", subjectID: subject.id, category: .hint))
        store.data.notes.append(Note(title: "Fremd", subjectID: other.id, category: .note))

        XCTAssertEqual(store.notes(for: subject.id).count, 2)
        XCTAssertEqual(store.notes(for: subject.id, category: .transcript).count, 1)
        XCTAssertEqual(store.noteCount(for: subject.id), 2)
        XCTAssertEqual(store.subjectsWithNotes.count, 2)
    }
}
