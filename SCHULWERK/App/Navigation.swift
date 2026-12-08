import SwiftUI
import Observation
import AppKit

enum NavGroup: String, CaseIterable, Identifiable, Hashable {
    case overview = "Übersicht"
    case organisation = "Organisation"
    case learning = "Lernen"
    case resources = "Ressourcen"
    case training = "Ausbildung"
    case system = "System"

    var id: String { rawValue }
}

enum AppSection: String, CaseIterable, Identifiable, Hashable {
    case dashboard, calendar, schedule, substitutions, weekOverview, holidays
    case tasks, homework, exams, grades, attendance, classBook
    case studyPlanner, flashcards, notes, knowledge
    case documents, pdfTools, subjects, teachers, classes, tools
    case progress
    case statistics, settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dashboard: return "Dashboard"
        case .calendar: return "Kalender"
        case .schedule: return "Stundenplan"
        case .substitutions: return "Vertretungen"
        case .weekOverview: return "Schulwochen"
        case .holidays: return "Ferien & Feiertage"
        case .tasks: return "Aufgaben"
        case .homework: return "Hausaufgaben"
        case .exams: return "Prüfungen"
        case .grades: return "Noten"
        case .attendance: return "Anwesenheit"
        case .classBook: return "Klassenheft"
        case .studyPlanner: return "Lernplaner"
        case .flashcards: return "Karteikarten"
        case .notes: return "Notizen"
        case .knowledge: return "Wissensdatenbank"
        case .documents: return "Dokumente"
        case .pdfTools: return "PDF-Werkzeuge"
        case .subjects: return "Fächer"
        case .teachers: return "Lehrkräfte"
        case .classes: return "Klasse"
        case .tools: return "IT-Werkzeuge"
        case .progress: return "Ausbildung"
        case .statistics: return "Statistiken"
        case .settings: return "Einstellungen"
        }
    }

    var symbol: String {
        switch self {
        case .dashboard: return "square.grid.2x2.fill"
        case .calendar: return "calendar"
        case .schedule: return "tablecells"
        case .substitutions: return "arrow.triangle.swap"
        case .weekOverview: return "calendar.day.timeline.left"
        case .holidays: return "beach.umbrella.fill"
        case .tasks: return "checklist"
        case .homework: return "pencil.and.list.clipboard"
        case .exams: return "doc.text.magnifyingglass"
        case .grades: return "chart.bar.doc.horizontal.fill"
        case .attendance: return "person.badge.clock.fill"
        case .classBook: return "text.book.closed.fill"
        case .studyPlanner: return "calendar.badge.clock"
        case .flashcards: return "rectangle.on.rectangle.angled"
        case .notes: return "note.text"
        case .knowledge: return "books.vertical.fill"
        case .documents: return "folder.fill"
        case .pdfTools: return "doc.richtext.fill"
        case .subjects: return "book.closed.fill"
        case .teachers: return "person.2.fill"
        case .classes: return "person.3.fill"
        case .tools: return "wrench.and.screwdriver.fill"
        case .progress: return "flag.checkered"
        case .statistics: return "chart.xyaxis.line"
        case .settings: return "gearshape.fill"
        }
    }

    var group: NavGroup {
        switch self {
        case .dashboard, .calendar, .schedule, .substitutions, .weekOverview, .holidays: return .overview
        case .tasks, .homework, .exams, .grades, .attendance, .classBook: return .organisation
        case .studyPlanner, .flashcards, .notes, .knowledge: return .learning
        case .documents, .pdfTools, .subjects, .teachers, .classes, .tools: return .resources
        case .progress: return .training
        case .statistics, .settings: return .system
        }
    }

    var tint: Color {
        switch self {
        case .dashboard: return .accentColor
        case .calendar: return .red
        case .schedule: return .indigo
        case .substitutions: return .pink
        case .weekOverview: return .teal
        case .holidays: return .orange
        case .tasks: return .blue
        case .homework: return .mint
        case .exams: return .pink
        case .grades: return .purple
        case .attendance: return .cyan
        case .classBook: return .brown
        case .studyPlanner: return .indigo
        case .flashcards: return .orange
        case .notes: return .yellow
        case .knowledge: return .green
        case .documents: return .blue
        case .pdfTools: return .red
        case .subjects: return .teal
        case .teachers: return .mint
        case .classes: return .cyan
        case .tools: return .gray
        case .progress: return .green
        case .statistics: return .purple
        case .settings: return .secondary
        }
    }

    static func sections(in group: NavGroup) -> [AppSection] {
        allCases.filter { $0.group == group }
    }
}

struct ToastMessage: Identifiable, Equatable {
    let id = UUID()
    var text: String
    var symbol: String = "checkmark.circle.fill"
    var tint: String = "green"
}

/// Kontext, mit dem die Schnellaufnahme geöffnet wird – etwa aus dem
/// Unterrichts-HUD oder aus der Menüleiste.
struct QuickEntrySeed {
    var text = ""
    var subjectID: UUID?
    var lessonID: UUID?
    var subjectName = ""
    var room = ""
    var timeRange = ""
    var date = Date()

    var context: SmartEntryContext? {
        guard let subjectID else { return nil }
        return SmartEntryContext(
            lessonID: lessonID,
            subjectID: subjectID,
            subjectName: subjectName,
            room: room,
            timeRange: timeRange,
            date: date
        )
    }
}

@Observable
final class AppState {
    var section: AppSection = AppState.initialSection
    var searchPresented = false
    var selectedSubjectID: UUID?
    var selectedExamID: UUID?
    var selectedTaskID: UUID?
    var selectedHomeworkID: UUID?
    var selectedDocumentID: UUID?
    var selectedNoteID: UUID?
    /// Fachfilter der Notizenansicht, z. B. aus dem Menüleisten-Popup.
    var notesSubjectFilter: UUID?
    var selectedDeckID: UUID?
    var selectedKnowledgeID: UUID?
    var selectedCalendarDate = Date()
    var pendingNewAssignment = 0
    /// Legt beim nächsten Öffnen der Notizen eine neue Notiz für dieses Fach an.
    var pendingNewNoteForSubject: UUID?
    /// Vorbelegung für die intelligente Schnellaufnahme (HUD, Menüleiste).
    var quickEntrySeed: QuickEntrySeed?
    /// Testhook: Text für das echte Menüleisten-Popup vorbelegen.
    var menuBarInputSeed: String?
    /// Deep-Link in die Einstellungen, z. B. von einem Dashboard-Widget.
    var settingsTarget: SettingsSection?

    var toast: ToastMessage?
    @ObservationIgnored private var toastWorkItem: DispatchWorkItem?

    /// Erlaubt automatisierte Screenshots einer bestimmten Ansicht.
    static var initialSection: AppSection {
#if DEBUG
        if let raw = ProcessInfo.processInfo.environment["SCHULWERK_SECTION"],
           let section = AppSection(rawValue: raw) {
            return section
        }
#endif
        return .dashboard
    }

    func navigate(to section: AppSection) {
        self.section = section
    }

    func open(_ section: AppSection, subject: UUID? = nil) {
        if let subject { selectedSubjectID = subject }
        self.section = section
    }

    func showToast(_ text: String, symbol: String = "checkmark.circle.fill") {
        toastWorkItem?.cancel()
        toast = ToastMessage(text: text, symbol: symbol)
        let work = DispatchWorkItem { [weak self] in
            self?.toast = nil
        }
        toastWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4, execute: work)
    }
}

/// Brücke für Aktionen außerhalb der SwiftUI-Hierarchie (globaler Hotkey).
final class WindowBridge {
    static let shared = WindowBridge()
    var openQuickEntry: (() -> Void)?
    var openMainWindow: (() -> Void)?
    private init() {}
}
