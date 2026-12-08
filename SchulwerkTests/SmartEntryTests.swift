import XCTest
@testable import SCHULWERK

@MainActor
final class SmartEntryTests: XCTestCase {
    private var directory: URL!
    private var now: Date!
    private var subjects: [Subject]!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("schulwerk-smart-entry-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        now = DateKit.calendar.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 10))!
        subjects = [
            Subject(name: "LF 8-1", shortCode: "LF8-1"),
            Subject(name: "Netzwerktechnik", shortCode: "NET"),
            Subject(name: "IT-Systeme", shortCode: "ITS")
        ]
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    // MARK: - Hilfen

    private func parse(
        _ text: String,
        context: SmartEntryContext? = nil
    ) -> SmartEntryDraft {
        SmartEntryParser.parse(text, subjects: subjects, context: context, now: now)
    }

    private func makeStore() -> SchoolStore {
        let store = SchoolStore(directory: directory)
        var data = SchoolData()
        data.subjects = subjects
        data.settings.schoolWeekdays = [1, 2, 3, 4, 5]
        store.data = data
        return store
    }

    private func context(_ subject: Subject) -> SmartEntryContext {
        SmartEntryContext(
            lessonID: UUID(),
            subjectID: subject.id,
            subjectName: subject.name,
            room: "3.01",
            timeRange: "10:35 – 11:20",
            date: DateKit.startOfDay(now)
        )
    }

    private func assertDay(
        _ date: Date?,
        _ year: Int,
        _ month: Int,
        _ day: Int,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        guard let date else {
            return XCTFail("Datum fehlt", file: file, line: line)
        }
        let components = DateKit.calendar.dateComponents([.year, .month, .day], from: date)
        XCTAssertEqual(components.year, year, file: file, line: line)
        XCTAssertEqual(components.month, month, file: file, line: line)
        XCTAssertEqual(components.day, day, file: file, line: line)
    }

    // MARK: - Kategorien

    func testExamWithExplicitDate() {
        let draft = parse("Prüfung 11.02.2027")
        XCTAssertEqual(draft.kind, .exam)
        XCTAssertEqual(draft.examKind, .exam)
        assertDay(draft.date, 2027, 2, 11)
    }

    func testKlausurWithSubjectAndNextFriday() {
        let draft = parse("Klausur in Netzwerktechnik nächsten Freitag")
        XCTAssertEqual(draft.kind, .exam)
        XCTAssertEqual(draft.subjectName, "Netzwerktechnik")
        assertDay(draft.date, 2026, 12, 18)
    }

    func testClassTestWithGermanMonth() {
        let draft = parse("Klassenarbeit am 3. März")
        XCTAssertEqual(draft.kind, .exam)
        XCTAssertEqual(draft.examKind, .classTest)
        assertDay(draft.date, 2027, 3, 3)
    }

    func testHomeworkDueMonday() {
        let draft = parse("Hausaufgabe Seite 42 bis Montag")
        XCTAssertEqual(draft.kind, .homework)
        assertDay(draft.date, 2026, 12, 14)
        XCTAssertEqual(draft.title, "Seite 42")
    }

    func testTaskWithTomorrow() {
        let draft = parse("VLAN-Konfiguration bis morgen fertig machen")
        XCTAssertEqual(draft.kind, .task)
        assertDay(draft.date, 2026, 12, 9)
        XCTAssertEqual(draft.title, "VLAN-Konfiguration")
    }

    func testReminderWithWeekday() {
        let draft = parse("Am Donnerstag Lehrer wegen Projekt fragen")
        XCTAssertEqual(draft.kind, .reminder)
        assertDay(draft.date, 2026, 12, 10)
        XCTAssertEqual(draft.title, "Lehrer wegen Projekt fragen")
    }

    func testLessonContent() {
        let draft = parse("Heute IPv6 und Subnetting behandelt")
        XCTAssertEqual(draft.kind, .lessonContent)
        XCTAssertEqual(draft.noteCategory, .content)
        assertDay(draft.date, 2026, 12, 8)
    }

    func testStudyTaskWithSubject() {
        let draft = parse("Lernzettel für LF 8-1 erstellen")
        XCTAssertEqual(draft.kind, .studyTask)
        XCTAssertEqual(draft.subjectName, "LF 8-1")
    }

    func testTranscript() {
        let draft = parse("Mitschrift VLAN und Routing")
        XCTAssertEqual(draft.kind, .transcript)
        XCTAssertEqual(draft.noteCategory, .transcript)
    }

    func testExamPreparation() {
        let draft = parse("Prüfungsvorbereitung für Netzwerktechnik")
        XCTAssertEqual(draft.kind, .examPreparation)
        XCTAssertEqual(draft.noteCategory, .examPreparation)
        XCTAssertEqual(draft.subjectName, "Netzwerktechnik")
    }

    func testGeneralNote() {
        let draft = parse("Notiz: Projektidee für die Abschlussarbeit")
        XCTAssertEqual(draft.kind, .note)
        XCTAssertTrue(draft.title.contains("Projektidee"))
    }

    func testAmbiguousInputOffersAlternatives() {
        let draft = parse("Blumen gießen")
        XCTAssertTrue(draft.isAmbiguous)
        XCTAssertTrue(draft.alternatives.contains(.note))
    }

    func testMissingDateIsAllowedForTask() {
        let draft = parse("Aufgabe: Bericht schreiben")
        XCTAssertEqual(draft.kind, .task)
        XCTAssertNil(draft.date)
        XCTAssertTrue(draft.canSave)
    }

    // MARK: - Datumsinterpretation

    func testRelativeDays() {
        assertDay(parse("Hausaufgabe bis heute").date, 2026, 12, 8)
        assertDay(parse("Hausaufgabe bis morgen").date, 2026, 12, 9)
        assertDay(parse("Hausaufgabe bis übermorgen").date, 2026, 12, 10)
        assertDay(parse("Hausaufgabe in drei Tagen").date, 2026, 12, 11)
    }

    func testEndOfNextWeek() {
        assertDay(parse("Hausaufgabe bis Ende nächster Woche").date, 2026, 12, 18)
    }

    func testNextMonday() {
        assertDay(parse("Hausaufgabe nächsten Montag").date, 2026, 12, 14)
    }

    func testThisFriday() {
        assertDay(parse("Hausaufgabe diesen Freitag").date, 2026, 12, 11)
    }

    func testDateWithoutYearUsesNextFutureDate() {
        assertDay(parse("Prüfung 11.02.").date, 2027, 2, 11)
    }

    func testTimeForReminder() {
        let draft = parse("Am Donnerstag um 16:30 Lehrer fragen")
        XCTAssertEqual(draft.kind, .reminder)
        XCTAssertTrue(draft.hasTime)
        let components = DateKit.calendar.dateComponents([.hour, .minute], from: draft.date ?? Date())
        XCTAssertEqual(components.hour, 16)
        XCTAssertEqual(components.minute, 30)
    }

    // MARK: - Fachzuordnung

    func testContextSubjectIsUsedWhenNoSubjectIsNamed() {
        let subject = subjects[1]
        let draft = parse("Hausaufgabe bis morgen", context: context(subject))
        XCTAssertEqual(draft.subjectID, subject.id)
        XCTAssertTrue(draft.usedLessonContext)
        XCTAssertFalse(draft.explicitSubject)
    }

    func testExplicitSubjectWinsOverContext() {
        let draft = parse(
            "Hausaufgabe Netzwerktechnik bis morgen",
            context: context(subjects[0])
        )
        XCTAssertEqual(draft.subjectName, "Netzwerktechnik")
        XCTAssertTrue(draft.explicitSubject)
        XCTAssertFalse(draft.usedLessonContext)
    }

    func testNoSubjectWithoutContext() {
        let draft = parse("Hausaufgabe bis morgen")
        XCTAssertNil(draft.subjectID)
        XCTAssertFalse(draft.usedLessonContext)
    }

    func testShortCodeIsRecognized() {
        let draft = parse("Klausur NET am Freitag")
        XCTAssertEqual(draft.subjectName, "Netzwerktechnik")
        XCTAssertEqual(draft.kind, .exam)
    }

    func testUnknownSubjectStaysGeneral() {
        let draft = parse("Hausaufgabe Quantenphysik bis morgen")
        XCTAssertNil(draft.subjectID)
        XCTAssertTrue(draft.title.contains("Quantenphysik"))
    }

    // MARK: - Speichern

    func testExamRequiresSubjectAndDate() {
        let draft = parse("Prüfung")
        XCTAssertFalse(draft.canSave)
        XCTAssertNotNil(draft.validationMessage)
        XCTAssertNil(SmartEntryCommitter.save(draft, in: makeStore(), now: now))
    }

    func testCommitExam() {
        let store = makeStore()
        var draft = parse("Prüfung 11.02.2027")
        draft.subjectID = subjects[1].id
        let result = SmartEntryCommitter.save(draft, in: store, now: now)
        XCTAssertEqual(result?.isDuplicate, false)
        XCTAssertEqual(store.data.exams.count, 1)
        XCTAssertEqual(store.data.exams.first?.kind, .exam)
        XCTAssertEqual(store.data.exams.first?.subjectID, subjects[1].id)
        assertDay(store.data.exams.first?.date, 2027, 2, 11)
    }

    func testCommitHomework() {
        let store = makeStore()
        let draft = parse("Hausaufgabe Seite 42 bis Montag")
        XCTAssertNotNil(SmartEntryCommitter.save(draft, in: store, now: now))
        XCTAssertEqual(store.data.assignments.count, 1)
        XCTAssertEqual(store.data.assignments.first?.kind, .homework)
        assertDay(store.data.assignments.first?.dueDate, 2026, 12, 14)
    }

    func testCommitReminder() {
        let store = makeStore()
        let draft = parse("Am Donnerstag Lehrer wegen Projekt fragen")
        XCTAssertNotNil(SmartEntryCommitter.save(draft, in: store, now: now))
        XCTAssertEqual(store.data.events.count, 1)
        assertDay(store.data.events.first?.date, 2026, 12, 10)
        XCTAssertEqual(store.data.assignments.count, 0)
    }

    func testCommitStudyPlan() {
        let store = makeStore()
        let draft = parse("Lernzettel für LF 8-1 erstellen")
        XCTAssertNotNil(SmartEntryCommitter.save(draft, in: store, now: now))
        XCTAssertEqual(store.data.studyPlans.count, 1)
        XCTAssertEqual(store.data.studyPlans.first?.subjectID, subjects[0].id)
        XCTAssertEqual(store.data.assignments.count, 0)
    }

    func testCommitNoteKeepsLessonContext() {
        let store = makeStore()
        let draft = parse("Heute IPv6 und Subnetting behandelt", context: context(subjects[0]))
        XCTAssertEqual(draft.subjectName, "LF 8-1")
        XCTAssertNotNil(draft.lessonID)
        XCTAssertNotNil(SmartEntryCommitter.save(draft, in: store, now: now))
        XCTAssertEqual(store.data.notes.count, 1)
        XCTAssertEqual(store.data.notes.first?.category, .content)
        XCTAssertNotNil(store.data.notes.first?.lessonID)
        XCTAssertFalse(store.data.notes.first?.lessonContext.isEmpty ?? true)
        XCTAssertEqual(store.data.assignments.count, 0)
    }

    func testDuplicateIsNotCreatedTwice() {
        let store = makeStore()
        let draft = parse("Hausaufgabe Seite 42 bis Montag")
        let first = SmartEntryCommitter.save(draft, in: store, now: now)
        let second = SmartEntryCommitter.save(draft, in: store, now: now)
        XCTAssertEqual(first?.isDuplicate, false)
        XCTAssertEqual(second?.isDuplicate, true)
        XCTAssertEqual(store.data.assignments.count, 1)
    }

    // MARK: - Dashboard-Überblick

    func testOverviewIsNilWhenNothingIsOpen() {
        let store = makeStore()
        XCTAssertNil(SmartOverview.build(store: store, now: now))
    }

    func testOverviewPrioritizesOverdueThenDueSoonThenExams() {
        let store = makeStore()
        let yesterday = DateKit.adding(days: -1, to: DateKit.startOfDay(now))
        let today = DateKit.startOfDay(now)
        let inFiveDays = DateKit.adding(days: 5, to: today)
        let done = Assignment(title: "Erledigt", status: .done)

        store.data.assignments = [
            Assignment(title: "Überfällig", dueDate: yesterday),
            Assignment(title: "Heute fällig", dueDate: today),
            Assignment(title: "Ohne Termin"),
            done
        ]
        store.data.exams = [
            Exam(title: "Prüfung", subjectID: subjects[0].id, date: inFiveDays)
        ]

        let summary = try? XCTUnwrap(SmartOverview.build(store: store, now: now))
        XCTAssertEqual(summary?.items.first?.kind, .overdue)
        XCTAssertEqual(summary?.items.dropFirst().first?.kind, .dueSoon)
        XCTAssertEqual(summary?.items.dropFirst(2).first?.kind, .exam)
        XCTAssertEqual(summary?.items.count, 3)
        XCTAssertFalse(summary?.items.contains(where: { $0.title == "Erledigt" }) ?? true)
    }

    func testOverviewHidesPastExams() {
        let store = makeStore()
        store.data.exams = [
            Exam(title: "Alte Prüfung", subjectID: subjects[0].id, date: DateKit.adding(days: -3, to: now))
        ]
        XCTAssertNil(SmartOverview.build(store: store, now: now))
    }

    func testOverviewLimitsToThreeAndCountsRest() {
        let store = makeStore()
        let yesterday = DateKit.adding(days: -1, to: DateKit.startOfDay(now))
        store.data.assignments = (1...5).map {
            Assignment(title: "Aufgabe \($0)", dueDate: yesterday)
        }
        let summary = SmartOverview.build(store: store, now: now)
        XCTAssertEqual(summary?.items.count, 3)
        XCTAssertEqual(summary?.hiddenCount, 2)
        XCTAssertEqual(summary?.openTaskCount, 5)
    }

    func testOverviewIncludesReminders() {
        let store = makeStore()
        store.data.events = [
            PersonalEvent(title: "Lehrer fragen", date: DateKit.adding(days: 1, to: now))
        ]
        let summary = SmartOverview.build(store: store, now: now)
        XCTAssertEqual(summary?.items.first?.kind, .reminder)
        XCTAssertEqual(summary?.items.first?.target, .calendar)
    }
}
