import XCTest
import AppKit
import SwiftUI
@testable import SCHULWERK

/// Regressionstest für das leere Menüleisten-Popup: Der Inhalt muss eine eigene
/// ideale Höhe haben. Eine ScrollView ohne ideale Höhe kollabierte im
/// `MenuBarExtra`-Fenster auf 0 pt – sichtbar war nur der leere Rahmen.
final class MenuBarPopupTests: XCTestCase {
    private var directory: URL!

    override func setUp() {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("schulwerk-menubar-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: directory)
    }

    @MainActor
    func testPopupContentHasIntrinsicHeight() {
        let store = SchoolStore(directory: directory)
        store.data = SchoolData()
        store.data.settings.schoolWeekdays = [DateKit.weekdayNumber(Date())]

        let subject = Subject(name: "Lernfeld 10", shortCode: "LF10")
        store.data.subjects = [subject]
        let nowMinutes = DateKit.minutesOfDay(Date())
        store.data.lessons = [
            Lesson(
                weekday: DateKit.weekdayNumber(Date()),
                startMinutes: max(0, nowMinutes - 15),
                endMinutes: min(24 * 60 - 1, nowMinutes + 45),
                subjectID: subject.id,
                room: "204"
            )
        ]
        store.data.assignments = [Assignment(title: "Übungsblatt", dueDate: Date())]

        let coordinator = WebUntisCoordinator(
            store: store,
            secrets: MemorySecretStore(),
            apiFactory: { _ in throw WebUntisError.notConfigured }
        )

        let host = NSHostingView(
            rootView: MenuBarView()
                .environment(store)
                .environment(AppState())
                .environment(coordinator)
        )
        host.frame = NSRect(x: 0, y: 0, width: 364, height: 800)
        host.layoutSubtreeIfNeeded()

        let size = host.fittingSize
        XCTAssertEqual(size.width, 364, accuracy: 1, "Das Popup behält seine feste Breite")
        XCTAssertGreaterThan(
            size.height,
            220,
            "Der Popup-Inhalt muss eine eigene Höhe messen; ein Wert nahe 0 bedeutet ein leeres Popup"
        )
    }
}
