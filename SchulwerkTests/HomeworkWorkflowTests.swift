import XCTest
@testable import SCHULWERK

@MainActor
final class HomeworkWorkflowTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("schulwerk-homework-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let directory { try? FileManager.default.removeItem(at: directory) }
    }

    private let fixedDate = Date(timeIntervalSince1970: 1_800_000_000)

    func testSubmittedThenReopenedKeepsAllContent() {
        let subject = Subject(name: "Netzwerktechnik", shortCode: "NET")
        var task = Assignment(
            title: "Seite 42",
            details: "Aufgaben 3 bis 7",
            kind: .homework,
            subjectID: subject.id,
            dueDate: fixedDate,
            priority: .high
        )
        task.submissionNote = "Auf Papier abgegeben"
        task.attachments = [Attachment(fileName: "a.pdf", originalName: "Seite42.pdf")]

        let submitted = HomeworkWorkflow.submitted(task, at: fixedDate)
        XCTAssertEqual(submitted.status, .done)
        XCTAssertEqual(submitted.completedAt, fixedDate)
        XCTAssertEqual(submitted.kind, .homework)

        let reopened = HomeworkWorkflow.reopened(submitted)
        XCTAssertEqual(reopened.id, task.id)
        XCTAssertEqual(reopened.status, .open)
        XCTAssertNil(reopened.completedAt)
        XCTAssertEqual(reopened.title, "Seite 42")
        XCTAssertEqual(reopened.details, "Aufgaben 3 bis 7")
        XCTAssertEqual(reopened.subjectID, subject.id)
        XCTAssertEqual(reopened.dueDate, fixedDate)
        XCTAssertEqual(reopened.priority, .high)
        XCTAssertEqual(reopened.submissionNote, "Auf Papier abgegeben")
        XCTAssertEqual(reopened.attachments, task.attachments)
    }

    func testSubmittedHomeworkCanBeEditedAndUnsubmittedAcrossReloads() throws {
        let firstSubject = Subject(name: "Netzwerktechnik", shortCode: "NET")
        let secondSubject = Subject(name: "Mathematik", shortCode: "MAT")
        let originalDue = DateKit.adding(days: 2, to: DateKit.startOfDay(fixedDate))
        let newDue = DateKit.adding(days: 9, to: DateKit.startOfDay(fixedDate))

        let store = SchoolStore(directory: directory)
        var data = SchoolData()
        data.subjects = [firstSubject, secondSubject]
        data.assignments = [
            Assignment(
                title: "Seite 42",
                details: "Aufgaben 3 bis 7",
                kind: .homework,
                subjectID: firstSubject.id,
                dueDate: originalDue
            )
        ]
        store.data = data
        XCTAssertTrue(store.saveImmediately())

        let submitted = HomeworkWorkflow.submitted(store.data.assignments[0], at: fixedDate)
        store.upsert(submitted, in: \.assignments)
        XCTAssertTrue(store.saveImmediately())

        let afterSubmit = SchoolStore(directory: directory)
        XCTAssertEqual(afterSubmit.data.assignments.count, 1)
        XCTAssertEqual(afterSubmit.data.assignments[0].status, .done)
        XCTAssertEqual(afterSubmit.data.assignments[0].completedAt, fixedDate)

        // Bereits abgegebene Hausaufgabe bearbeiten: alle Felder ändern,
        // der Abgabezeitpunkt bleibt bei unverändertem Status erhalten.
        var editedSubmitted = afterSubmit.data.assignments[0]
        editedSubmitted.title = "Seite 42 und 43"
        editedSubmitted.details = "Vollständiger Rechenweg"
        editedSubmitted.subjectID = secondSubject.id
        editedSubmitted.dueDate = newDue
        editedSubmitted.submissionNote = "Digital hochgeladen"
        afterSubmit.upsert(editedSubmitted, in: \.assignments)
        XCTAssertTrue(afterSubmit.saveImmediately())

        let afterEdit = SchoolStore(directory: directory)
        let persistedEdit = try XCTUnwrap(afterEdit.data.assignments.first)
        XCTAssertEqual(persistedEdit.title, "Seite 42 und 43")
        XCTAssertEqual(persistedEdit.details, "Vollständiger Rechenweg")
        XCTAssertEqual(persistedEdit.subjectID, secondSubject.id)
        XCTAssertEqual(persistedEdit.dueDate, newDue)
        XCTAssertEqual(persistedEdit.submissionNote, "Digital hochgeladen")
        XCTAssertEqual(persistedEdit.status, .done)
        XCTAssertEqual(persistedEdit.completedAt, fixedDate)

        // Abgabe zurücknehmen und danach normal weiterbearbeiten.
        let reopened = HomeworkWorkflow.reopened(persistedEdit)
        afterEdit.upsert(reopened, in: \.assignments)
        XCTAssertTrue(afterEdit.saveImmediately())

        let afterUnsubmit = SchoolStore(directory: directory)
        let reopenedPersisted = try XCTUnwrap(afterUnsubmit.data.assignments.first)
        XCTAssertEqual(reopenedPersisted.status, .open)
        XCTAssertNil(reopenedPersisted.completedAt)
        XCTAssertEqual(reopenedPersisted.title, "Seite 42 und 43")
        XCTAssertEqual(reopenedPersisted.subjectID, secondSubject.id)
        XCTAssertEqual(reopenedPersisted.dueDate, newDue)

        var editedOpen = reopenedPersisted
        editedOpen.status = .inProgress
        editedOpen.dueDate = originalDue
        editedOpen.subjectID = firstSubject.id
        afterUnsubmit.upsert(editedOpen, in: \.assignments)
        XCTAssertTrue(afterUnsubmit.saveImmediately())

        let finalStore = SchoolStore(directory: directory)
        let final = try XCTUnwrap(finalStore.data.assignments.first)
        XCTAssertEqual(final.status, .inProgress)
        XCTAssertNil(final.completedAt)
        XCTAssertEqual(final.subjectID, firstSubject.id)
        XCTAssertEqual(final.dueDate, originalDue)
    }

    func testGeneralTaskLifecycleIsNotAffectedByHomeworkWorkflow() {
        var task = Assignment(title: "Allgemeine Aufgabe", kind: .task)
        task.status = .done
        task.completedAt = fixedDate

        XCTAssertFalse(task.isHomework)
        XCTAssertEqual(task.kind, .task)

        // Allgemeine Aufgaben nutzen weiterhin ihren eigenen Pfad.
        task.status = .open
        task.completedAt = nil
        XCTAssertEqual(task.status, .open)
        XCTAssertNil(task.completedAt)
        XCTAssertEqual(task.kind, .task)
    }

    func testAssignmentJSONRoundTripPreservesHomeworkState() throws {
        var assignment = Assignment(title: "Alte Hausaufgabe", kind: .homework)
        assignment.status = .done
        assignment.completedAt = fixedDate
        assignment.submissionNote = "Abgegeben"

        let data = try JSONEncoder().encode(assignment)
        let decoded = try JSONDecoder().decode(Assignment.self, from: data)
        XCTAssertEqual(decoded.id, assignment.id)
        XCTAssertEqual(decoded.title, assignment.title)
        XCTAssertEqual(decoded.kind, .homework)
        XCTAssertEqual(decoded.status, .done)
        XCTAssertEqual(decoded.completedAt, fixedDate)
        XCTAssertEqual(decoded.submissionNote, "Abgegeben")
    }
}
