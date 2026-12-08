import XCTest
@testable import SCHULWERK

final class AppBehaviorTests: XCTestCase {
    func testDefaultsAreBackwardsCompatible() throws {
        let settings = try JSONDecoder().decode(AppBehaviorSettings.self, from: Data("{}".utf8))
        XCTAssertFalse(settings.backgroundMode)
        XCTAssertTrue(settings.backgroundSyncEnabled)
        XCTAssertTrue(settings.showSyncStatus)
        XCTAssertTrue(settings.keepInBackgroundOnClose)
    }

    func testBehaviorRoundtripKeepsValues() throws {
        var settings = AppBehaviorSettings()
        settings.backgroundMode = true
        settings.backgroundSyncEnabled = false
        settings.showSyncStatus = false
        settings.keepInBackgroundOnClose = false

        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(AppBehaviorSettings.self, from: data)
        XCTAssertEqual(decoded, settings)
    }

    func testExistingSettingsWithoutBehaviorUseDefaults() {
        var settings = AppSettings()
        XCTAssertFalse(settings.effectiveAppBehavior.backgroundMode)
        XCTAssertTrue(settings.effectiveAppBehavior.backgroundSyncEnabled)

        var behavior = AppBehaviorSettings()
        behavior.backgroundMode = true
        settings.appBehavior = behavior
        XCTAssertTrue(settings.effectiveAppBehavior.backgroundMode)
    }

    @MainActor
    func testCommitterCreatesOneEntryPerMenuBarInput() {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("schulwerk-behavior-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let now = DateKit.calendar.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 10))!
        let subjects = [
            Subject(name: "LF 8-1", shortCode: "LF8-1"),
            Subject(name: "Netzwerktechnik", shortCode: "NET")
        ]
        let store = SchoolStore(directory: directory)
        var data = SchoolData()
        data.subjects = subjects
        store.data = data

        let inputs = [
            "Prüfung 11.02.2027",
            "Hausaufgabe Seite 42 bis Montag",
            "VLAN-Konfiguration bis morgen erledigen",
            "Heute IPv6 behandelt"
        ]
        for text in inputs {
            var draft = SmartEntryParser.parse(text, subjects: subjects, now: now)
            if draft.kind == .exam, draft.subjectID == nil {
                draft.subjectID = subjects[1].id
                draft.subjectName = subjects[1].name
            }
            XCTAssertNotNil(SmartEntryCommitter.save(draft, in: store, now: now), "Nicht gespeichert: \(text)")
        }

        XCTAssertEqual(store.data.exams.count, 1)
        XCTAssertEqual(store.data.assignments.count, 2)
        XCTAssertEqual(store.data.notes.count, 1)
        XCTAssertEqual(store.data.assignments.filter { $0.kind == .homework }.count, 1)
        XCTAssertNotNil(SmartOverview.build(store: store, now: now))
    }
}
