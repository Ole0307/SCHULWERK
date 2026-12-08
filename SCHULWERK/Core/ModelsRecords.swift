import Foundation

// MARK: - Noten & Prüfungen

struct Grade: Codable, Hashable, Identifiable {
    var id = UUID()
    var subjectID: UUID
    var title: String
    var value: Double // Deutsche Note 1,0 … 6,0
    var weight: Double = 1.0
    var date: Date = Date()
    var kind: GradeKind = .written
    var note: String = ""
    var percent: Double?
    var countsTowardAverage = true
    var examID: UUID?
}

struct Exam: Codable, Hashable, Identifiable {
    var id = UUID()
    var title: String
    var subjectID: UUID
    var date: Date
    var kind: ExamKind = .classTest
    var topics: String = ""
    var preparation: String = ""
    var resultGrade: Double?
    var weight: Double = 1.0
    var reminderEnabled = true
    var notes: String = ""

    // MARK: Herkunft & WebUntis

    var room: String = ""
    var className: String = ""
    var startMinutes: Int?
    var endMinutes: Int?
    var origin: EntryOrigin = .manual
    var externalID: String?
    var lastSyncedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id, title, subjectID, date, kind, topics, preparation, resultGrade, weight, reminderEnabled, notes
        case room, className, startMinutes, endMinutes, origin, externalID, lastSyncedAt
    }

    init(
        id: UUID = UUID(),
        title: String,
        subjectID: UUID,
        date: Date,
        kind: ExamKind = .classTest,
        topics: String = "",
        preparation: String = "",
        resultGrade: Double? = nil,
        weight: Double = 1.0,
        reminderEnabled: Bool = true,
        notes: String = "",
        room: String = "",
        className: String = "",
        startMinutes: Int? = nil,
        endMinutes: Int? = nil,
        origin: EntryOrigin = .manual,
        externalID: String? = nil,
        lastSyncedAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.subjectID = subjectID
        self.date = date
        self.kind = kind
        self.topics = topics
        self.preparation = preparation
        self.resultGrade = resultGrade
        self.weight = weight
        self.reminderEnabled = reminderEnabled
        self.notes = notes
        self.room = room
        self.className = className
        self.startMinutes = startMinutes
        self.endMinutes = endMinutes
        self.origin = origin
        self.externalID = externalID
        self.lastSyncedAt = lastSyncedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try container.decode(String.self, forKey: .title)
        subjectID = try container.decode(UUID.self, forKey: .subjectID)
        date = try container.decode(Date.self, forKey: .date)
        kind = try container.decodeIfPresent(ExamKind.self, forKey: .kind) ?? .classTest
        topics = try container.decodeIfPresent(String.self, forKey: .topics) ?? ""
        preparation = try container.decodeIfPresent(String.self, forKey: .preparation) ?? ""
        resultGrade = try container.decodeIfPresent(Double.self, forKey: .resultGrade)
        weight = try container.decodeIfPresent(Double.self, forKey: .weight) ?? 1
        reminderEnabled = try container.decodeIfPresent(Bool.self, forKey: .reminderEnabled) ?? true
        notes = try container.decodeIfPresent(String.self, forKey: .notes) ?? ""
        room = try container.decodeIfPresent(String.self, forKey: .room) ?? ""
        className = try container.decodeIfPresent(String.self, forKey: .className) ?? ""
        startMinutes = try container.decodeIfPresent(Int.self, forKey: .startMinutes)
        endMinutes = try container.decodeIfPresent(Int.self, forKey: .endMinutes)
        origin = try container.decodeIfPresent(EntryOrigin.self, forKey: .origin) ?? .manual
        externalID = try container.decodeIfPresent(String.self, forKey: .externalID)
        lastSyncedAt = try container.decodeIfPresent(Date.self, forKey: .lastSyncedAt)
    }

    var isPast: Bool { date < DateKit.startOfDay(Date()) }
    var daysUntil: Int { DateKit.daysBetween(Date(), date) }
    var isExternal: Bool { origin == .webUntis }
    var timeRange: String? {
        guard let startMinutes, let endMinutes else { return nil }
        return "\(DateKit.time(startMinutes)) – \(DateKit.time(endMinutes))"
    }
}

// MARK: - Aufgaben

struct ChecklistItem: Codable, Hashable, Identifiable {
    var id = UUID()
    var title: String
    var isDone = false
}

struct Attachment: Codable, Hashable, Identifiable {
    var id = UUID()
    var fileName: String
    var originalName: String
    var addedAt: Date = Date()
    var byteSize: Int64 = 0
}

struct Assignment: Codable, Hashable, Identifiable {
    var id = UUID()
    var title: String
    var details: String = ""
    var kind: AssignmentKind = .task
    var subjectID: UUID?
    var dueDate: Date?
    var priority: TaskPriority = .medium
    var status: TaskStatus = .open
    var createdAt: Date = Date()
    var completedAt: Date?
    var checklist: [ChecklistItem] = []
    var recurrence: Recurrence = .none
    var reminderEnabled = true
    var attachments: [Attachment] = []
    var submissionNote: String = ""
    var estimatedMinutes: Int = 0

    var isOverdue: Bool {
        guard status != .done, let dueDate else { return false }
        return dueDate < DateKit.startOfDay(Date())
    }

    var isDueToday: Bool {
        guard status != .done, let dueDate else { return false }
        return DateKit.isSameDay(dueDate, Date())
    }

    var checklistProgress: Double {
        guard !checklist.isEmpty else { return status == .done ? 1 : 0 }
        return Double(checklist.filter(\.isDone).count) / Double(checklist.count)
    }

    var isHomework: Bool { kind == .homework }
}

// MARK: - Notizen & Klassenheft

/// Inhaltliche Einordnung einer Notiz. Bewusst nur eine Erweiterung des
/// bestehenden Notizsystems – keine zweite Notizendatenbank.
enum NoteCategory: String, Codable, CaseIterable, Identifiable, Hashable {
    case note, transcript, content, task, examPreparation, hint

    var id: String { rawValue }

    var title: String {
        switch self {
        case .note: return "Notiz"
        case .transcript: return "Mitschrift"
        case .content: return "Unterrichtsinhalt"
        case .task: return "Aufgabe"
        case .examPreparation: return "Prüfungsvorbereitung"
        case .hint: return "Eigener Hinweis"
        }
    }

    var symbol: String {
        switch self {
        case .note: return "note.text"
        case .transcript: return "pencil.line"
        case .content: return "book.pages"
        case .task: return "checklist"
        case .examPreparation: return "doc.text.magnifyingglass"
        case .hint: return "lightbulb"
        }
    }
}

struct Note: Codable, Hashable, Identifiable {
    var id = UUID()
    var title: String
    var body: String = ""
    var folder: String = "Allgemein"
    var tags: [String] = []
    var isPinned = false
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var subjectID: UUID?
    var attachments: [Attachment] = []
    /// Optionales Bezugsdatum, z. B. für Schnellnotizen aus der Menüleiste.
    var date: Date?
    /// Inhaltliche Einordnung – gruppiert die Notizen eines Fachs.
    var category: NoteCategory = .note
    /// Konkrete Unterrichtsstunde, aus der die Notiz entstanden ist.
    var lessonID: UUID?
    /// Lesbarer Stundenkontext („LF 8-1 · Raum 3.01 · 10:35 – 11:20“).
    /// Bleibt erhalten, auch wenn der Stundenplan später neu synchronisiert wird.
    var lessonContext: String = ""

    var preview: String {
        let plain = body
            .replacingOccurrences(of: "#", with: "")
            .replacingOccurrences(of: "*", with: "")
            .replacingOccurrences(of: "`", with: "")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return String(plain.prefix(180))
    }

    enum CodingKeys: String, CodingKey {
        case id, title, body, folder, tags, isPinned, createdAt, updatedAt
        case subjectID, attachments, date, category, lessonID, lessonContext
    }
}

// In einer Erweiterung, damit der Memberwise-Initialisierer erhalten bleibt.
extension Note {
    /// Ältere Sicherungen kennen Kategorie und Stundenbezug noch nicht.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        body = try container.decodeIfPresent(String.self, forKey: .body) ?? ""
        folder = try container.decodeIfPresent(String.self, forKey: .folder) ?? "Allgemein"
        tags = try container.decodeIfPresent([String].self, forKey: .tags) ?? []
        isPinned = try container.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? createdAt
        subjectID = try container.decodeIfPresent(UUID.self, forKey: .subjectID)
        attachments = try container.decodeIfPresent([Attachment].self, forKey: .attachments) ?? []
        date = try container.decodeIfPresent(Date.self, forKey: .date)
        category = try container.decodeIfPresent(NoteCategory.self, forKey: .category) ?? .note
        lessonID = try container.decodeIfPresent(UUID.self, forKey: .lessonID)
        lessonContext = try container.decodeIfPresent(String.self, forKey: .lessonContext) ?? ""
    }
}

struct ClassBookEntry: Codable, Hashable, Identifiable {
    var id = UUID()
    var date: Date
    var lessonNumbers: String = "1–2"
    var subjectID: UUID
    var topics: String = ""
    var exercises: String = ""
    var homework: String = ""
    var specialEvents: String = ""
    var missedContent: String = ""
    var teacherID: UUID?
}

// MARK: - Anwesenheit

struct AttendanceRecord: Codable, Hashable, Identifiable {
    var id = UUID()
    var date: Date
    var lessonSlot: String = ""
    var subjectID: UUID?
    var status: AttendanceStatus = .present
    var note: String = ""

    // MARK: Herkunft & WebUntis

    var startMinutes: Int?
    var endMinutes: Int?
    var origin: EntryOrigin = .manual
    var externalID: String?
    var lastSyncedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id, date, lessonSlot, subjectID, status, note
        case startMinutes, endMinutes, origin, externalID, lastSyncedAt
    }

    init(
        id: UUID = UUID(),
        date: Date,
        lessonSlot: String = "",
        subjectID: UUID? = nil,
        status: AttendanceStatus = .present,
        note: String = "",
        startMinutes: Int? = nil,
        endMinutes: Int? = nil,
        origin: EntryOrigin = .manual,
        externalID: String? = nil,
        lastSyncedAt: Date? = nil
    ) {
        self.id = id
        self.date = date
        self.lessonSlot = lessonSlot
        self.subjectID = subjectID
        self.status = status
        self.note = note
        self.startMinutes = startMinutes
        self.endMinutes = endMinutes
        self.origin = origin
        self.externalID = externalID
        self.lastSyncedAt = lastSyncedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        date = try container.decode(Date.self, forKey: .date)
        lessonSlot = try container.decodeIfPresent(String.self, forKey: .lessonSlot) ?? ""
        subjectID = try container.decodeIfPresent(UUID.self, forKey: .subjectID)
        status = try container.decodeIfPresent(AttendanceStatus.self, forKey: .status) ?? .present
        note = try container.decodeIfPresent(String.self, forKey: .note) ?? ""
        startMinutes = try container.decodeIfPresent(Int.self, forKey: .startMinutes)
        endMinutes = try container.decodeIfPresent(Int.self, forKey: .endMinutes)
        origin = try container.decodeIfPresent(EntryOrigin.self, forKey: .origin) ?? .manual
        externalID = try container.decodeIfPresent(String.self, forKey: .externalID)
        lastSyncedAt = try container.decodeIfPresent(Date.self, forKey: .lastSyncedAt)
    }

    var isExternal: Bool { origin == .webUntis }
}

struct AttendanceSummary {
    var present = 0
    var late = 0
    var excused = 0
    var unexcused = 0
    var cancelled = 0
    var released = 0

    var total: Int { present + late + excused + unexcused + cancelled + released }
    var relevant: Int { present + late + excused + unexcused }

    var quota: Double {
        guard relevant > 0 else { return 1 }
        return Double(present + late) / Double(relevant)
    }

    var missedHours: Int { excused + unexcused }
}

// MARK: - Lernen

struct StudyBlock: Codable, Hashable, Identifiable {
    var id = UUID()
    var date: Date
    var minutes: Int = 45
    var topic: String = ""
    var isDone = false
}

struct StudyPlan: Codable, Hashable, Identifiable {
    var id = UUID()
    var title: String
    var subjectID: UUID?
    var examID: UUID?
    var startDate: Date
    var endDate: Date
    var createdAt: Date = Date()
    var blocks: [StudyBlock] = []
    var isAutoGenerated = false

    var completedMinutes: Int { blocks.filter(\.isDone).reduce(0) { $0 + $1.minutes } }
    var totalMinutes: Int { blocks.reduce(0) { $0 + $1.minutes } }
    var progress: Double {
        guard totalMinutes > 0 else { return 0 }
        return Double(completedMinutes) / Double(totalMinutes)
    }
}

struct LearningSession: Codable, Hashable, Identifiable {
    var id = UUID()
    var date: Date = Date()
    var minutes: Int = 30
    var subjectID: UUID?
    var note: String = ""
    var source: String = "Manuell"
}

struct Flashcard: Codable, Hashable, Identifiable {
    var id = UUID()
    var front: String
    var back: String
    var easeFactor: Double = 2.5
    var intervalDays: Int = 0
    var repetitions: Int = 0
    var lapses: Int = 0
    var dueDate: Date = Date()
    var lastReviewed: Date?
    var imageName: String?

    var isNew: Bool { repetitions == 0 }

    var mastery: Double {
        guard repetitions > 0 else { return 0 }
        let intervalScore = min(1.0, Double(intervalDays) / 30.0)
        let repetitionScore = min(1.0, Double(repetitions) / 5.0)
        return intervalScore * 0.6 + repetitionScore * 0.4
    }
}

struct FlashcardDeck: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var subjectID: UUID?
    var createdAt: Date = Date()
    var cards: [Flashcard] = []

    var dueCards: [Flashcard] { cards.filter { $0.dueDate <= Date() } }
    var progress: Double {
        guard !cards.isEmpty else { return 0 }
        return cards.reduce(0) { $0 + $1.mastery } / Double(cards.count)
    }
}

// MARK: - Dokumente

struct PDFBookmark: Codable, Hashable, Identifiable {
    var id = UUID()
    var label: String
    var pageIndex: Int
    var createdAt: Date = Date()
}

struct DocumentRecord: Codable, Hashable, Identifiable {
    var id = UUID()
    var title: String
    var fileName: String
    var originalName: String
    var kind: DocumentKind
    var category: String = "Allgemein"
    var subjectID: UUID?
    var tags: [String] = []
    var isFavorite = false
    var importedAt: Date = Date()
    var byteSize: Int64 = 0
    var extractedText: String = ""
    var lastOpened: Date?
    var bookmarks: [PDFBookmark] = []
}

// MARK: - Kalender

struct PersonalEvent: Codable, Hashable, Identifiable {
    var id = UUID()
    var title: String
    var date: Date
    var endDate: Date?
    var isAllDay = true
    var kind: EventKind = .personal
    var subjectID: UUID?
    var note: String = ""
}

struct SchoolHoliday: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var start: Date
    var end: Date
    var kind: HolidayKind = .vacation
    var note: String = ""

    func contains(_ date: Date) -> Bool {
        let day = DateKit.startOfDay(date)
        return day >= DateKit.startOfDay(start) && day <= DateKit.startOfDay(end)
    }

    var dayCount: Int { DateKit.daysBetween(start, end) + 1 }
}

// MARK: - Ausbildung & Wissen

struct Milestone: Codable, Hashable, Identifiable {
    var id = UUID()
    var title: String
    var date: Date
    var kind: TrainingMilestoneKind = .milestone
    var isDone = false
    var note: String = ""
}

struct KnowledgeCategory: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var symbol: String = "book.closed"
    var colorHex: String = SubjectPalette.colors[0]
    var sortIndex: Int = 0
}

struct KnowledgeArticle: Codable, Hashable, Identifiable {
    var id = UUID()
    var title: String
    var categoryID: UUID?
    var subjectID: UUID?
    var body: String = ""
    var tags: [String] = []
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var isFavorite = false
}

struct Notice: Codable, Hashable, Identifiable {
    var id = UUID()
    var title: String
    var body: String = ""
    var date: Date = Date()
    var isPinned = false
    var isRead = false
}

struct Activity: Codable, Hashable, Identifiable {
    var id = UUID()
    var date: Date = Date()
    var text: String
    var symbol: String = "sparkles"
}

// MARK: - Datenwurzel

struct SchoolData: Codable {
    var schemaVersion = 1
    var settings = AppSettings()
    var student = StudentProfile()
    var training = TrainingInfo()
    var activeClass: SchoolClass?
    var terms: [SchoolTerm] = []
    var subjects: [Subject] = []
    var teachers: [Teacher] = []
    var lessons: [Lesson] = []
    var grades: [Grade] = []
    var exams: [Exam] = []
    var assignments: [Assignment] = []
    var notes: [Note] = []
    var classBook: [ClassBookEntry] = []
    var attendance: [AttendanceRecord] = []
    var studyPlans: [StudyPlan] = []
    var decks: [FlashcardDeck] = []
    var learningSessions: [LearningSession] = []
    var documents: [DocumentRecord] = []
    var events: [PersonalEvent] = []
    var holidays: [SchoolHoliday] = []
    var milestones: [Milestone] = []
    var knowledgeCategories: [KnowledgeCategory] = []
    var knowledgeArticles: [KnowledgeArticle] = []
    var notices: [Notice] = []
    var activities: [Activity] = []
    /// Optionale WebUntis-Integration. Ältere Sicherungen ohne diesen Schlüssel
    /// bleiben vollständig lesbar.
    var webUntis: WebUntisState?
    /// Dedupe-Status der Unterrichts-Einblendungen.
    var lessonNotificationState: LessonNotificationState?
}
