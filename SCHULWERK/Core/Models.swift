import Foundation

// MARK: - Datenherkunft

/// Kennzeichnet, ob ein Datensatz in SCHULWERK entstanden ist oder aus einer
/// externen Quelle (WebUntis) synchronisiert wurde. Externe Datensätze werden
/// bei der Synchronisation aktualisiert, manuelle Datensätze nie überschrieben.
enum EntryOrigin: String, Codable, CaseIterable, Hashable {
    case manual
    case webUntis

    var title: String {
        switch self {
        case .manual: return "Manuell"
        case .webUntis: return "WebUntis"
        }
    }

    var symbol: String {
        switch self {
        case .manual: return "pencil"
        case .webUntis: return "arrow.triangle.2.circlepath"
        }
    }
}

// MARK: - Darstellung & Formate

enum AppearanceMode: String, Codable, CaseIterable, Identifiable, Hashable {
    case system, light, dark
    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: return "System"
        case .light: return "Hell"
        case .dark: return "Dunkel"
        }
    }
}

enum AccentChoice: String, Codable, CaseIterable, Identifiable, Hashable {
    case system, blue, indigo, purple, pink, red, orange, yellow, green, graphite
    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: return "Systemfarbe"
        case .blue: return "Blau"
        case .indigo: return "Indigo"
        case .purple: return "Violett"
        case .pink: return "Pink"
        case .red: return "Rot"
        case .orange: return "Orange"
        case .yellow: return "Gelb"
        case .green: return "Grün"
        case .graphite: return "Graphit"
        }
    }
    /// `nil` steht für die systemweite Akzentfarbe.
    var hex: String? {
        switch self {
        case .system: return nil
        case .blue: return "#0A84FF"
        case .indigo: return "#5E5CE6"
        case .purple: return "#BF5AF2"
        case .pink: return "#FF375F"
        case .red: return "#FF453A"
        case .orange: return "#FF9F0A"
        case .yellow: return "#FFD60A"
        case .green: return "#30D158"
        case .graphite: return "#8E8E93"
        }
    }
}

enum DateFormatChoice: String, Codable, CaseIterable, Identifiable, Hashable {
    case ddMMyyyy, ddMMyy, longGerman, iso
    var id: String { rawValue }
    var title: String {
        switch self {
        case .ddMMyyyy: return "07.12.2026"
        case .ddMMyy: return "07.12.26"
        case .longGerman: return "7. Dezember 2026"
        case .iso: return "2026-12-07"
        }
    }
    var pattern: String {
        switch self {
        case .ddMMyyyy: return "dd.MM.yyyy"
        case .ddMMyy: return "dd.MM.yy"
        case .longGerman: return "d. MMMM yyyy"
        case .iso: return "yyyy-MM-dd"
        }
    }
}

enum GradeSystem: String, Codable, CaseIterable, Identifiable, Hashable {
    case german, points, percent
    var id: String { rawValue }
    var title: String {
        switch self {
        case .german: return "Deutsche Noten (1–6)"
        case .points: return "Punkte (0–15)"
        case .percent: return "Prozent (0–100 %)"
        }
    }
    var shortTitle: String {
        switch self {
        case .german: return "Noten"
        case .points: return "Punkte"
        case .percent: return "Prozent"
        }
    }
}

// MARK: - Kategorien

enum GradeKind: String, Codable, CaseIterable, Identifiable, Hashable {
    case written, exam, oral, test, project, presentation, other
    var id: String { rawValue }
    var title: String {
        switch self {
        case .written: return "Schriftlich"
        case .exam: return "Klassenarbeit"
        case .oral: return "Mündlich"
        case .test: return "Test"
        case .project: return "Projekt"
        case .presentation: return "Präsentation"
        case .other: return "Sonstiges"
        }
    }
    var symbol: String {
        switch self {
        case .written: return "square.and.pencil"
        case .exam: return "doc.text.fill"
        case .oral: return "person.wave.2"
        case .test: return "checklist"
        case .project: return "hammer"
        case .presentation: return "person.3.sequence.fill"
        case .other: return "ellipsis.circle"
        }
    }
}

enum LessonKind: String, Codable, CaseIterable, Identifiable, Hashable {
    case regular, block, substitution, cancelled, special
    var id: String { rawValue }
    var title: String {
        switch self {
        case .regular: return "Unterricht"
        case .block: return "Blockunterricht"
        case .substitution: return "Vertretung"
        case .cancelled: return "Entfall"
        case .special: return "Sondertermin"
        }
    }
    var symbol: String {
        switch self {
        case .regular: return "book.closed"
        case .block: return "square.stack.3d.up"
        case .substitution: return "arrow.triangle.swap"
        case .cancelled: return "xmark.octagon"
        case .special: return "star"
        }
    }
}

enum AttendanceStatus: String, Codable, CaseIterable, Identifiable, Hashable {
    case present, excused, unexcused, late, cancelled, released
    var id: String { rawValue }
    var title: String {
        switch self {
        case .present: return "Anwesend"
        case .excused: return "Entschuldigt"
        case .unexcused: return "Unentschuldigt"
        case .late: return "Verspätet"
        case .cancelled: return "Unterrichtsausfall"
        case .released: return "Freistellung"
        }
    }
    var shortTitle: String {
        switch self {
        case .present: return "Anwesend"
        case .excused: return "Entschuldigt"
        case .unexcused: return "Unentschuldigt"
        case .late: return "Verspätet"
        case .cancelled: return "Ausfall"
        case .released: return "Frei"
        }
    }
    var symbol: String {
        switch self {
        case .present: return "checkmark.circle.fill"
        case .excused: return "envelope.open.fill"
        case .unexcused: return "xmark.circle.fill"
        case .late: return "clock.badge.exclamationmark.fill"
        case .cancelled: return "minus.circle.fill"
        case .released: return "figure.walk"
        }
    }
    var countsForQuota: Bool { self == .present || self == .late }
}

enum TaskPriority: String, Codable, CaseIterable, Identifiable, Hashable {
    case low, medium, high
    var id: String { rawValue }
    var title: String {
        switch self {
        case .low: return "Niedrig"
        case .medium: return "Mittel"
        case .high: return "Hoch"
        }
    }
    var symbol: String {
        switch self {
        case .low: return "arrow.down"
        case .medium: return "equal"
        case .high: return "exclamationmark.2"
        }
    }
    var sortValue: Int {
        switch self {
        case .high: return 0
        case .medium: return 1
        case .low: return 2
        }
    }
}

enum TaskStatus: String, Codable, CaseIterable, Identifiable, Hashable {
    case open, inProgress, done
    var id: String { rawValue }
    var title: String {
        switch self {
        case .open: return "Offen"
        case .inProgress: return "In Arbeit"
        case .done: return "Erledigt"
        }
    }
    var symbol: String {
        switch self {
        case .open: return "circle"
        case .inProgress: return "circle.lefthalf.filled"
        case .done: return "checkmark.circle.fill"
        }
    }
}

enum AssignmentKind: String, Codable, CaseIterable, Identifiable, Hashable {
    case task, homework
    var id: String { rawValue }
    var title: String {
        switch self {
        case .task: return "Aufgabe"
        case .homework: return "Hausaufgabe"
        }
    }
}

/// Quelle für Berufsschultage. Bei verbundenem WebUntis ist der synchronisierte
/// Stundenplan maßgeblich; die manuelle Wochenstruktur bleibt als Rückfall und
/// für Nutzer ohne WebUntis erhalten.
enum SchoolDaySource: String, Codable, CaseIterable, Identifiable, Hashable {
    case webUntis, manual
    var id: String { rawValue }
    var title: String {
        switch self {
        case .webUntis: return "Automatisch aus WebUntis"
        case .manual: return "Manuelle Wochentage"
        }
    }
    var shortTitle: String {
        switch self {
        case .webUntis: return "WebUntis"
        case .manual: return "Manuell"
        }
    }
    var explanation: String {
        switch self {
        case .webUntis: return "Berufsschultage und Blockunterricht kommen aus dem synchronisierten Stundenplan. Tage ohne Unterricht zählen nicht."
        case .manual: return "Berufsschultage werden über feste Wochentage gepflegt. Das passt zu wöchentlichem Unterricht, nicht zu Blockunterricht."
        }
    }
}

enum Recurrence: String, Codable, CaseIterable, Identifiable, Hashable {
    case none, daily, weekly, biweekly, monthly
    var id: String { rawValue }
    var title: String {
        switch self {
        case .none: return "Keine Wiederholung"
        case .daily: return "Täglich"
        case .weekly: return "Wöchentlich"
        case .biweekly: return "Alle zwei Wochen"
        case .monthly: return "Monatlich"
        }
    }
    func nextDate(after date: Date) -> Date? {
        switch self {
        case .none: return nil
        case .daily: return DateKit.calendar.date(byAdding: .day, value: 1, to: date)
        case .weekly: return DateKit.calendar.date(byAdding: .day, value: 7, to: date)
        case .biweekly: return DateKit.calendar.date(byAdding: .day, value: 14, to: date)
        case .monthly: return DateKit.calendar.date(byAdding: .month, value: 1, to: date)
        }
    }
}

enum ExamKind: String, Codable, CaseIterable, Identifiable, Hashable {
    case classTest, exam, presentation, project
    var id: String { rawValue }
    var title: String {
        switch self {
        case .classTest: return "Klassenarbeit"
        case .exam: return "Prüfung"
        case .presentation: return "Präsentation"
        case .project: return "Projektarbeit"
        }
    }
    var symbol: String {
        switch self {
        case .classTest: return "doc.text.fill"
        case .exam: return "graduationcap.fill"
        case .presentation: return "person.3.sequence.fill"
        case .project: return "hammer.fill"
        }
    }
}

enum HolidayKind: String, Codable, CaseIterable, Identifiable, Hashable {
    case vacation, publicHoliday, movable, schoolFree
    var id: String { rawValue }
    var title: String {
        switch self {
        case .vacation: return "Schulferien"
        case .publicHoliday: return "Feiertag"
        case .movable: return "Beweglicher Ferientag"
        case .schoolFree: return "Schulfreier Tag"
        }
    }
    var symbol: String {
        switch self {
        case .vacation: return "sun.max.fill"
        case .publicHoliday: return "party.popper.fill"
        case .movable: return "calendar.badge.clock"
        case .schoolFree: return "calendar.badge.minus"
        }
    }
}

enum EventKind: String, Codable, CaseIterable, Identifiable, Hashable {
    case personal, exam, homework, training, other
    var id: String { rawValue }
    var title: String {
        switch self {
        case .personal: return "Persönlich"
        case .exam: return "Prüfung"
        case .homework: return "Abgabe"
        case .training: return "Ausbildung"
        case .other: return "Sonstiges"
        }
    }
    var symbol: String {
        switch self {
        case .personal: return "person.crop.circle"
        case .exam: return "doc.text.fill"
        case .homework: return "tray.and.arrow.up.fill"
        case .training: return "briefcase.fill"
        case .other: return "calendar"
        }
    }
}

enum DocumentKind: String, Codable, CaseIterable, Identifiable, Hashable {
    case pdf, image, text, office, presentation, other
    var id: String { rawValue }
    var title: String {
        switch self {
        case .pdf: return "PDF"
        case .image: return "Bild"
        case .text: return "Text"
        case .office: return "Dokument"
        case .presentation: return "Präsentation"
        case .other: return "Datei"
        }
    }
    var symbol: String {
        switch self {
        case .pdf: return "doc.richtext.fill"
        case .image: return "photo.fill"
        case .text: return "doc.plaintext.fill"
        case .office: return "doc.fill"
        case .presentation: return "rectangle.on.rectangle.angled"
        case .other: return "doc.questionmark.fill"
        }
    }
    static func detect(fileExtension ext: String) -> DocumentKind {
        switch ext.lowercased() {
        case "pdf": return .pdf
        case "png", "jpg", "jpeg", "heic", "gif", "tiff", "bmp", "webp": return .image
        case "txt", "md", "markdown", "rtf", "csv", "json", "swift", "py", "sh", "html", "xml", "log": return .text
        case "doc", "docx", "pages", "odt": return .office
        case "ppt", "pptx", "key", "odp": return .presentation
        default: return .other
        }
    }
}

enum DashboardWidgetID: String, Codable, CaseIterable, Identifiable, Hashable {
    case nextSchoolDay, webUntis, todaySchedule, upcomingExams, openTasks, gradeOverview, learningProgress, recentActivity, notices
    var id: String { rawValue }
    var title: String {
        switch self {
        case .nextSchoolDay: return "Nächster Berufsschultag"
        case .webUntis: return "WebUntis & Vertretungen"
        case .todaySchedule: return "Stundenplan"
        case .upcomingExams: return "Anstehende Prüfungen"
        case .openTasks: return "Offene Aufgaben"
        case .gradeOverview: return "Notenübersicht"
        case .learningProgress: return "Lernfortschritt"
        case .recentActivity: return "Letzte Aktivitäten"
        case .notices: return "Mitteilungen"
        }
    }
    var symbol: String {
        switch self {
        case .nextSchoolDay: return "calendar.badge.clock"
        case .webUntis: return "arrow.triangle.2.circlepath"
        case .todaySchedule: return "list.bullet.rectangle"
        case .upcomingExams: return "doc.text.fill"
        case .openTasks: return "checklist"
        case .gradeOverview: return "chart.bar.fill"
        case .learningProgress: return "brain.head.profile"
        case .recentActivity: return "clock.arrow.circlepath"
        case .notices: return "megaphone.fill"
        }
    }
}

enum TrainingMilestoneKind: String, Codable, CaseIterable, Identifiable, Hashable {
    case milestone, exam, report, other
    var id: String { rawValue }
    var title: String {
        switch self {
        case .milestone: return "Meilenstein"
        case .exam: return "Prüfung"
        case .report: return "Berichtsheft"
        case .other: return "Sonstiges"
        }
    }
    var symbol: String {
        switch self {
        case .milestone: return "flag.checkered"
        case .exam: return "graduationcap.fill"
        case .report: return "text.book.closed.fill"
        case .other: return "circle.dashed"
        }
    }
}

// MARK: - Einstellungen

struct DashboardWidgetConfig: Codable, Hashable, Identifiable {
    var id: DashboardWidgetID
    var isVisible: Bool = true
    var order: Int = 0
}

struct DashboardConfig: Codable, Hashable {
    static let preferredOrder: [DashboardWidgetID] = [
        .nextSchoolDay, .webUntis, .upcomingExams, .todaySchedule, .openTasks,
        .gradeOverview, .learningProgress, .recentActivity, .notices
    ]

    var widgets: [DashboardWidgetConfig] = DashboardConfig.preferredOrder.enumerated().map {
        DashboardWidgetConfig(id: $0.element, isVisible: true, order: $0.offset)
    }

    var visibleWidgets: [DashboardWidgetID] {
        widgets.sorted { $0.order < $1.order }.filter(\.isVisible).map(\.id)
    }

    func isVisible(_ id: DashboardWidgetID) -> Bool {
        widgets.first(where: { $0.id == id })?.isVisible ?? true
    }

    mutating func setVisible(_ visible: Bool, for id: DashboardWidgetID) {
        if let index = widgets.firstIndex(where: { $0.id == id }) {
            widgets[index].isVisible = visible
        } else {
            widgets.append(DashboardWidgetConfig(id: id, isVisible: visible, order: widgets.count))
        }
    }
}

/// Betriebsverhalten der App. Alle Felder sind optional dekodierbar, damit
/// ältere Sicherungen unverändert geladen werden können.
struct AppBehaviorSettings: Codable, Hashable {
    /// Nur Menüleiste statt Dock + Menüleiste.
    var backgroundMode = false
    /// Automatische WebUntis-Synchronisation auch ohne geöffnetes Hauptfenster.
    var backgroundSyncEnabled = true
    /// Synchronisationszustand in der Menüleiste anzeigen.
    var showSyncStatus = true
    /// Hauptfenster schließen beendet die App nicht.
    var keepInBackgroundOnClose = true

    init() {}

    private enum CodingKeys: String, CodingKey {
        case backgroundMode, backgroundSyncEnabled, showSyncStatus, keepInBackgroundOnClose
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        backgroundMode = try container.decodeIfPresent(Bool.self, forKey: .backgroundMode) ?? false
        backgroundSyncEnabled = try container.decodeIfPresent(Bool.self, forKey: .backgroundSyncEnabled) ?? true
        showSyncStatus = try container.decodeIfPresent(Bool.self, forKey: .showSyncStatus) ?? true
        keepInBackgroundOnClose = try container.decodeIfPresent(Bool.self, forKey: .keepInBackgroundOnClose) ?? true
    }
}

struct AppSettings: Codable, Hashable {
    var appearance: AppearanceMode = .system
    var accent: AccentChoice = .system
    var sidebarShowsBadges = true
    var usesLiquidGlass = true

    var weekStartsOnMonday = true
    var use24HourClock = true
    var dateFormat: DateFormatChoice = .ddMMyyyy

    var gradeSystem: GradeSystem = .german
    var weightingEnabled = true
    var showPercentGrades = true
    var passGrade = 4.0
    var defaultGradeWeight = 1.0
    var prognosisTarget = 2.0

    var schoolWeekdays: [Int] = [2, 4]
    /// Optionale Ergänzung: ältere Sicherungen kennen diesen Schlüssel nicht und
    /// verwenden automatisch den synchronisierten WebUntis-Stundenplan.
    var schoolDaySource: SchoolDaySource? = nil
    var schoolStartMinutes = 8 * 60
    var lessonLengthMinutes = 90
    var breakMinutes = 15
    var activeTermID: UUID?

    var notificationsEnabled = true
    /// Optional: ältere Sicherungen kennen den Unterrichtsassistenten nicht.
    var lessonNotifications: LessonNotificationSettings? = nil
    /// Optional: ältere Sicherungen kennen den Hintergrundmodus nicht.
    var appBehavior: AppBehaviorSettings? = nil
    var notifySchoolDayEvening = true
    var notifyExamDaysBefore = 2
    var notifyTaskDue = true
    var notifyOverdue = true
    var notificationHour = 18

    var autoBackupEnabled = true
    var autoBackupIntervalDays = 1
    var backupRetention = 12
    var lastBackupAt: Date?

    var hasCompletedOnboarding = false
    var dashboard = DashboardConfig()
    var showsDockBadge = true
    var studyBlockMinutes = 45
    var studentEmail = ""

    var weekStartIndex: Int { weekStartsOnMonday ? 2 : 1 }

    /// Berufsschultage stammen standardmäßig aus WebUntis, sobald ein
    /// synchronisierter Stundenplan vorliegt.
    var usesWebUntisSchoolDays: Bool { (schoolDaySource ?? .webUntis) == .webUntis }
    var effectiveSchoolDaySource: SchoolDaySource { schoolDaySource ?? .webUntis }
    var effectiveLessonNotifications: LessonNotificationSettings { lessonNotifications ?? LessonNotificationSettings() }
    var effectiveAppBehavior: AppBehaviorSettings { appBehavior ?? AppBehaviorSettings() }
}

// MARK: - Stammdaten

struct StudentProfile: Codable, Hashable {
    var firstName = ""
    var lastName = ""
    var schoolName = "Berufsschule"
    var className = ""
    var program = "Fachinformatiker für Systemintegration"
    var email = ""

    var displayName: String {
        let full = "\(firstName) \(lastName)".trimmingCharacters(in: .whitespaces)
        return full.isEmpty ? "Auszubildende:r" : full
    }

    var initials: String {
        let letters = [firstName, lastName].compactMap { $0.first.map(String.init) }
        return letters.isEmpty ? "SW" : letters.prefix(2).joined().uppercased()
    }
}

struct TrainingInfo: Codable, Hashable {
    var company = ""
    var startDate = Date()
    var endDate = Date()
    var notes = ""
    var reportBookLastEntry: Date?

    /// Vertraglich vereinbarte Ausbildungsdauer in Jahren. Optionale Ergänzung:
    /// ältere Sicherungen ohne diesen Schlüssel bleiben lesbar und werden als
    /// dreijährige Regelausbildung behandelt.
    var durationYears: Int? = nil

    /// Anzahl der Lehrjahre (mindestens 1, höchstens 5).
    var years: Int { min(5, max(1, durationYears ?? 3)) }

    var totalDays: Int { max(1, DateKit.daysBetween(startDate, endDate)) }

    func progress(on date: Date = Date()) -> Double {
        let elapsed = DateKit.daysBetween(startDate, min(date, endDate))
        return min(1, max(0, Double(elapsed) / Double(totalDays)))
    }

    func daysRemaining(from date: Date = Date()) -> Int {
        max(0, DateKit.daysBetween(date, endDate))
    }

    /// Beginnt ein Lehrjahr jeweils am Jahrestag des Ausbildungsbeginns.
    func yearStart(_ index: Int) -> Date {
        DateKit.adding(months: 12 * (max(1, index) - 1), to: DateKit.startOfDay(startDate))
    }

    /// Letzter Tag des Lehrjahres (Tag vor dem Jahrestag).
    func yearEnd(_ index: Int) -> Date {
        DateKit.adding(days: -1, to: yearStart(max(1, index) + 1))
    }

    /// 1-basiertes Lehrjahr für ein Datum, begrenzt auf die Ausbildungsdauer.
    func yearIndex(on date: Date = Date()) -> Int {
        let months = DateKit.calendar.dateComponents(
            [.month],
            from: DateKit.startOfDay(startDate),
            to: DateKit.startOfDay(date)
        ).month ?? 0
        guard months >= 0 else { return 1 }
        return min(years, months / 12 + 1)
    }

    func year(on date: Date = Date()) -> Int { yearIndex(on: date) }

    var trainingYears: [TrainingYear] {
        (1...years).map { index in
            TrainingYear(index: index, start: yearStart(index), end: yearEnd(index))
        }
    }
}

/// Ein automatisch aus dem Ausbildungsbeginn berechnetes Lehrjahr.
struct TrainingYear: Identifiable, Hashable {
    let index: Int
    let start: Date
    let end: Date

    var id: Int { index }
    var name: String { "\(index). Lehrjahr" }
    var shortName: String { "LJ \(index)" }

    func contains(_ date: Date) -> Bool {
        let day = DateKit.startOfDay(date)
        return day >= DateKit.startOfDay(start) && day <= DateKit.startOfDay(end)
    }

    func progress(on date: Date = Date()) -> Double {
        let startDay = DateKit.startOfDay(start)
        let endDay = DateKit.startOfDay(end)
        let today = DateKit.startOfDay(date)
        if today <= startDay { return 0 }
        if today >= endDay { return 1 }
        let total = max(1, DateKit.daysBetween(startDay, endDay))
        return min(1, max(0, Double(DateKit.daysBetween(startDay, today)) / Double(total)))
    }
}

/// Zusammenhängender Block Berufsschulunterricht (Blockunterricht).
struct SchoolBlock: Identifiable, Hashable {
    let days: [Date]
    let lessonCount: Int

    var id: Date { start }
    var start: Date { days.first ?? Date() }
    var end: Date { days.last ?? Date() }
    var dayCount: Int { days.count }

    func contains(_ date: Date) -> Bool {
        let day = DateKit.startOfDay(date)
        return day >= DateKit.startOfDay(start) && day <= DateKit.startOfDay(end)
    }
}

struct SchoolTerm: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var start: Date
    var end: Date
    var note: String = ""

    func contains(_ date: Date) -> Bool {
        let day = DateKit.startOfDay(date)
        return day >= DateKit.startOfDay(start) && day <= DateKit.startOfDay(end)
    }

    var dayCount: Int { DateKit.daysBetween(start, end) + 1 }
}

struct Subject: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var shortCode: String
    var teacherID: UUID?
    var colorHex: String
    var details: String = ""
    var topics: [String] = []
    var sortIndex: Int = 0
    var isArchived = false
    /// WebUntis-Fach-ID, falls das Fach aus WebUntis stammt.
    var externalID: String? = nil
    var lastSyncedAt: Date? = nil

    init(name: String, shortCode: String, teacherID: UUID? = nil, colorHex: String = SubjectPalette.colors[0], details: String = "", topics: [String] = [], sortIndex: Int = 0, isArchived: Bool = false) {
        self.name = name
        self.shortCode = shortCode
        self.teacherID = teacherID
        self.colorHex = colorHex
        self.details = details
        self.topics = topics
        self.sortIndex = sortIndex
        self.isArchived = isArchived
    }
}

enum SubjectPalette {
    static let colors: [String] = [
        "#5B8DEF", "#9B7BF0", "#E0709E", "#E8833A", "#D8A82A",
        "#48A97C", "#3FA8B0", "#7A8A9E", "#C0654F", "#6E8B3D"
    ]
    static func next(for index: Int) -> String { colors[abs(index) % colors.count] }
}

struct Teacher: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var shortCode: String = ""
    var email: String = ""
    var phone: String = ""
    var room: String = ""
    var notes: String = ""
    var subjectIDs: [UUID] = []
    /// WebUntis-Lehrkraft-ID, falls die Lehrkraft aus WebUntis stammt.
    var externalID: String? = nil
    var lastSyncedAt: Date? = nil
}

struct SchoolClass: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var schoolYear: String = ""
    var program: String = "Fachinformatiker für Systemintegration"
    var classTeacherID: UUID?
    var classmates: [String] = []
    var teacherIDs: [UUID] = []
    var room: String = ""
    var notes: String = ""
}

struct Lesson: Codable, Hashable, Identifiable {
    var id = UUID()
    var termID: UUID?
    var weekday: Int // 1 = Montag … 7 = Sonntag
    var startMinutes: Int
    var endMinutes: Int
    var subjectID: UUID
    var teacherID: UUID?
    var room: String = ""
    var kind: LessonKind = .regular
    var note: String = ""

    // MARK: Herkunft & WebUntis

    /// Konkretes Datum, wenn die Stunde nur an einem Tag gilt (WebUntis).
    /// `nil` bedeutet: wöchentlich wiederkehrende Stunde.
    var date: Date?
    var origin: EntryOrigin = .manual
    var externalID: String?
    var studentGroup: String = ""
    var className: String = ""
    var lastSyncedAt: Date?

    var duration: Int { max(0, endMinutes - startMinutes) }
    var timeRange: String {
        "\(DateKit.time(startMinutes, use24h: true)) – \(DateKit.time(endMinutes, use24h: true))"
    }
    var isExternal: Bool { origin == .webUntis }

    enum CodingKeys: String, CodingKey {
        case id, termID, weekday, startMinutes, endMinutes, subjectID, teacherID, room, kind, note
        case date, origin, externalID, studentGroup, className, lastSyncedAt
    }

    init(
        termID: UUID? = nil,
        weekday: Int,
        startMinutes: Int,
        endMinutes: Int,
        subjectID: UUID,
        teacherID: UUID? = nil,
        room: String = "",
        kind: LessonKind = .regular,
        note: String = "",
        date: Date? = nil,
        origin: EntryOrigin = .manual,
        externalID: String? = nil,
        studentGroup: String = "",
        className: String = "",
        lastSyncedAt: Date? = nil
    ) {
        self.termID = termID
        self.weekday = weekday
        self.startMinutes = startMinutes
        self.endMinutes = endMinutes
        self.subjectID = subjectID
        self.teacherID = teacherID
        self.room = room
        self.kind = kind
        self.note = note
        self.date = date
        self.origin = origin
        self.externalID = externalID
        self.studentGroup = studentGroup
        self.className = className
        self.lastSyncedAt = lastSyncedAt
    }

    /// Ältere Sicherungen kennen die WebUntis-Felder noch nicht – sie werden
    /// beim Laden mit neutralen Werten ergänzt.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        termID = try container.decodeIfPresent(UUID.self, forKey: .termID)
        weekday = try container.decode(Int.self, forKey: .weekday)
        startMinutes = try container.decode(Int.self, forKey: .startMinutes)
        endMinutes = try container.decode(Int.self, forKey: .endMinutes)
        subjectID = try container.decode(UUID.self, forKey: .subjectID)
        teacherID = try container.decodeIfPresent(UUID.self, forKey: .teacherID)
        room = try container.decodeIfPresent(String.self, forKey: .room) ?? ""
        kind = try container.decodeIfPresent(LessonKind.self, forKey: .kind) ?? .regular
        note = try container.decodeIfPresent(String.self, forKey: .note) ?? ""
        date = try container.decodeIfPresent(Date.self, forKey: .date)
        origin = try container.decodeIfPresent(EntryOrigin.self, forKey: .origin) ?? .manual
        externalID = try container.decodeIfPresent(String.self, forKey: .externalID)
        studentGroup = try container.decodeIfPresent(String.self, forKey: .studentGroup) ?? ""
        className = try container.decodeIfPresent(String.self, forKey: .className) ?? ""
        lastSyncedAt = try container.decodeIfPresent(Date.self, forKey: .lastSyncedAt)
    }
}
