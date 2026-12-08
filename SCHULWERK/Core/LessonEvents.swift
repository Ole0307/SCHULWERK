import Foundation
import AppKit
import Observation

// MARK: - Ereignisse

/// Ein konkreter, zeitlich punktueller Anlass für eine Unterrichts-Einblendung.
/// Die `id` ist über Neuberechnungen und Neustarts hinweg stabil.
enum LessonEventKind: String, Codable, CaseIterable, Hashable, Identifiable {
    case lessonStart
    case lessonEnd
    case breakStart
    case nextLesson
    case cancelled
    case roomChange
    case teacherChange

    var id: String { rawValue }

    /// Überschrift in der Einblendung.
    var label: String {
        switch self {
        case .lessonStart: return "UNTERRICHT BEGINNT"
        case .lessonEnd: return "UNTERRICHT ENDET"
        case .breakStart: return "PAUSE"
        case .nextLesson: return "NÄCHSTE STUNDE"
        case .cancelled: return "UNTERRICHT FÄLLT AUS"
        case .roomChange: return "RAUMÄNDERUNG"
        case .teacherChange: return "VERTRETUNG"
        }
    }

    /// Kürzere Form für native Mitteilungen.
    var shortLabel: String {
        switch self {
        case .lessonStart: return "Unterricht beginnt"
        case .lessonEnd: return "Unterricht endet"
        case .breakStart: return "Pause"
        case .nextLesson: return "Nächste Stunde"
        case .cancelled: return "Unterrichtsausfall"
        case .roomChange: return "Raumänderung"
        case .teacherChange: return "Vertretung"
        }
    }

    var symbol: String {
        switch self {
        case .lessonStart: return "play.circle.fill"
        case .lessonEnd: return "checkmark.circle.fill"
        case .breakStart: return "cup.and.saucer.fill"
        case .nextLesson: return "arrow.right.circle.fill"
        case .cancelled: return "xmark.circle.fill"
        case .roomChange: return "arrow.left.arrow.right.circle.fill"
        case .teacherChange: return "person.2.circle.fill"
        }
    }
}

struct LessonEvent: Identifiable, Equatable {
    var id: String
    var kind: LessonEventKind
    var fireAt: Date

    var subjectID: UUID?
    var subject: String
    var room: String = ""
    var previousRoom: String = ""
    var teacher: String = ""
    var previousTeacher: String = ""
    var startMinutes: Int = 0
    var endMinutes: Int = 0
    var nextSubject: String?
    var nextRoom: String?
    var nextStartMinutes: Int?
    var breakMinutes: Int?
    var note: String = ""

    var timeRange: String {
        "\(DateKit.time(startMinutes)) – \(DateKit.time(endMinutes))"
    }

    var headline: String {
        switch kind {
        case .breakStart:
            let minutes = breakMinutes ?? 0
            return minutes > 0 ? "\(minutes) Minuten Pause" : "Kurze Pause"
        case .nextLesson:
            return nextSubject ?? subject
        default:
            return subject
        }
    }

    /// Zeilen unter der Überschrift – bewusst kurz und hierarchisch.
    var detailLines: [String] {
        switch kind {
        case .lessonStart:
            var lines: [String] = []
            if !room.isEmpty { lines.append("Raum \(room)") }
            if !teacher.isEmpty, teacher != "–" { lines.append(teacher) }
            return lines

        case .lessonEnd:
            if let nextSubject {
                var lines: [String] = []
                if let breakMinutes, breakMinutes > 0 {
                    lines.append("Pause: \(breakMinutes) Minuten")
                }
                var next = "Danach: \(nextSubject)"
                if let nextRoom, !nextRoom.isEmpty { next += " · Raum \(nextRoom)" }
                if let nextStartMinutes { next += " · \(DateKit.time(nextStartMinutes))" }
                lines.append(next)
                return lines
            }
            return ["Für heute beendet."]

        case .breakStart:
            var lines: [String] = []
            if let nextSubject {
                var next = "Danach: \(nextSubject)"
                if let nextRoom, !nextRoom.isEmpty { next += " · Raum \(nextRoom)" }
                lines.append(next)
            }
            if let nextStartMinutes {
                lines.append("Beginn: \(DateKit.time(nextStartMinutes))")
            }
            if !teacher.isEmpty, teacher != "–" {
                lines.append(teacher)
            }
            return lines

        case .nextLesson:
            var lines: [String] = []
            if let nextStartMinutes { lines.append("Beginnt um \(DateKit.time(nextStartMinutes))") }
            if !room.isEmpty { lines.append("Raum \(room)") }
            if !teacher.isEmpty, teacher != "–" { lines.append(teacher) }
            return lines

        case .cancelled:
            var lines = ["Ausgefallen: \(timeRange)"]
            if let nextSubject {
                var next = "Nächste Stunde: \(nextSubject)"
                if let nextRoom, !nextRoom.isEmpty { next += " · Raum \(nextRoom)" }
                if let nextStartMinutes { next += " · \(DateKit.time(nextStartMinutes))" }
                lines.append(next)
            } else {
                lines.append("Danach kein Unterricht mehr.")
            }
            return lines

        case .roomChange:
            var lines = ["Raum \(previousRoom.isEmpty ? "–" : previousRoom) → \(room.isEmpty ? "–" : room)"]
            if !note.isEmpty { lines.append(note) }
            return lines

        case .teacherChange:
            var lines = ["Lehrkraft: \(previousTeacher.isEmpty ? "–" : previousTeacher) → \(teacher.isEmpty ? "–" : teacher)"]
            if !note.isEmpty { lines.append(note) }
            return lines
        }
    }

    var nativeTitle: String { "\(kind.shortLabel): \(headline)" }
    var nativeBody: String { detailLines.joined(separator: " · ") }
}

// MARK: - Einstellungen

/// Eigener Bereich für Unterrichts-Einblendungen. Alle Felder haben Defaults,
/// damit ältere Sicherungen ohne diesen Schlüssel unverändert laden.
struct LessonNotificationSettings: Codable, Hashable {
    var enabled = true
    var showLessonStart = true
    var showLessonEnd = true
    var showBreak = true
    var showRoomChange = true
    var showTeacherChange = true
    var showCancellation = true
    var showNextLesson = false
    var nativeNotificationsInBackground = true
    var animationsEnabled = true
    var hudDuration: Double = 7
    var quietHoursEnabled = false
    var quietFromHour = 22
    var quietToHour = 6

    init() {}

    enum CodingKeys: String, CodingKey {
        case enabled, showLessonStart, showLessonEnd, showBreak, showRoomChange
        case showTeacherChange, showCancellation, showNextLesson
        case nativeNotificationsInBackground, animationsEnabled, hudDuration
        case quietHoursEnabled, quietFromHour, quietToHour
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        showLessonStart = try container.decodeIfPresent(Bool.self, forKey: .showLessonStart) ?? true
        showLessonEnd = try container.decodeIfPresent(Bool.self, forKey: .showLessonEnd) ?? true
        showBreak = try container.decodeIfPresent(Bool.self, forKey: .showBreak) ?? true
        showRoomChange = try container.decodeIfPresent(Bool.self, forKey: .showRoomChange) ?? true
        showTeacherChange = try container.decodeIfPresent(Bool.self, forKey: .showTeacherChange) ?? true
        showCancellation = try container.decodeIfPresent(Bool.self, forKey: .showCancellation) ?? true
        showNextLesson = try container.decodeIfPresent(Bool.self, forKey: .showNextLesson) ?? false
        nativeNotificationsInBackground = try container.decodeIfPresent(Bool.self, forKey: .nativeNotificationsInBackground) ?? true
        animationsEnabled = try container.decodeIfPresent(Bool.self, forKey: .animationsEnabled) ?? true
        hudDuration = try container.decodeIfPresent(Double.self, forKey: .hudDuration) ?? 7
        quietHoursEnabled = try container.decodeIfPresent(Bool.self, forKey: .quietHoursEnabled) ?? false
        quietFromHour = try container.decodeIfPresent(Int.self, forKey: .quietFromHour) ?? 22
        quietToHour = try container.decodeIfPresent(Int.self, forKey: .quietToHour) ?? 6
    }

    func allows(_ kind: LessonEventKind) -> Bool {
        switch kind {
        case .lessonStart: return showLessonStart
        case .lessonEnd: return showLessonEnd
        case .breakStart: return showBreak
        case .nextLesson: return showNextLesson
        case .cancelled: return showCancellation
        case .roomChange: return showRoomChange
        case .teacherChange: return showTeacherChange
        }
    }

    /// Ruhezeiten dürfen über Mitternacht laufen (z. B. 22 bis 6 Uhr).
    func isQuiet(at date: Date) -> Bool {
        guard quietHoursEnabled else { return false }
        let hour = DateKit.calendar.component(.hour, from: date)
        let from = ((quietFromHour % 24) + 24) % 24
        let to = ((quietToHour % 24) + 24) % 24
        if from == to { return true }
        if from < to { return hour >= from && hour < to }
        return hour >= from || hour < to
    }
}

/// Persistierter Dedupe-Status: einmal verarbeitete Ereignisse werden nie
/// erneut angezeigt – auch nicht nach einem Neustart.
struct LessonNotificationState: Codable, Hashable {
    var processedEventIDs: [String] = []
}

// MARK: - Planung

enum LessonEventEngine {
    /// Alle Ereignisse eines Tages, chronologisch sortiert.
    static func events(
        on day: Date,
        lessons: [Lesson],
        changes: [WebUntisChange] = [],
        subjectName: (UUID) -> String,
        teacherName: (UUID?) -> String
    ) -> [LessonEvent] {
        let ordered = merged(lessons)
        guard !ordered.isEmpty else { return [] }

        let active = ordered.filter { $0.kind != .cancelled }
        var events: [LessonEvent] = []
        let dateKey = DateKit.format(day, choice: .iso)

        for lesson in ordered {
            let subject = subjectName(lesson.subjectID)
            let teacher = teacherName(lesson.teacherID)
            let key = lessonKey(lesson, dateKey: dateKey)
            let startAt = DateKit.date(on: day, minutes: lesson.startMinutes)
            let endAt = DateKit.date(on: day, minutes: lesson.endMinutes)
            let next = active.first { $0.startMinutes >= lesson.endMinutes && $0.id != lesson.id }
                ?? active.first { $0.startMinutes > lesson.startMinutes }

            if lesson.kind == .cancelled {
                events.append(
                    LessonEvent(
                        id: "cancelled:\(key)",
                        kind: .cancelled,
                        fireAt: startAt,
                        subjectID: lesson.subjectID,
                        subject: subject,
                        room: lesson.room,
                        teacher: teacher,
                        startMinutes: lesson.startMinutes,
                        endMinutes: lesson.endMinutes,
                        nextSubject: next.map { subjectName($0.subjectID) },
                        nextRoom: next?.room,
                        nextStartMinutes: next?.startMinutes,
                        note: changeNote(for: lesson, kind: .cancelled, changes: changes)
                    )
                )
                continue
            }

            // Raum- und Lehrkraftwechsel ersetzen den Beginn-Popup am selben
            // Zeitpunkt – so entstehen nie zwei Einblendungen gleichzeitig.
            if let change = matchingChange(lesson, kind: .roomChange, changes: changes),
               !change.originalRoom.isEmpty,
               change.originalRoom != lesson.room {
                events.append(
                    LessonEvent(
                        id: "roomChange:\(key)",
                        kind: .roomChange,
                        fireAt: startAt,
                        subjectID: lesson.subjectID,
                        subject: subject,
                        room: lesson.room,
                        previousRoom: change.originalRoom,
                        teacher: teacher,
                        startMinutes: lesson.startMinutes,
                        endMinutes: lesson.endMinutes,
                        note: change.text
                    )
                )
            } else if let change = matchingChange(lesson, kind: .teacherChange, changes: changes),
                      !change.originalTeacher.isEmpty,
                      change.originalTeacher != teacher {
                events.append(
                    LessonEvent(
                        id: "teacherChange:\(key)",
                        kind: .teacherChange,
                        fireAt: startAt,
                        subjectID: lesson.subjectID,
                        subject: subject,
                        room: lesson.room,
                        teacher: teacher,
                        previousTeacher: change.originalTeacher,
                        startMinutes: lesson.startMinutes,
                        endMinutes: lesson.endMinutes,
                        note: change.text
                    )
                )
            } else {
                events.append(
                    LessonEvent(
                        id: "lessonStart:\(key)",
                        kind: .lessonStart,
                        fireAt: startAt,
                        subjectID: lesson.subjectID,
                        subject: subject,
                        room: lesson.room,
                        teacher: teacher,
                        startMinutes: lesson.startMinutes,
                        endMinutes: lesson.endMinutes,
                        nextSubject: next.map { subjectName($0.subjectID) },
                        nextRoom: next?.room,
                        nextStartMinutes: next?.startMinutes
                    )
                )
            }

            // Ende bzw. Pause – genau ein Ereignis pro Grenze.
            let gap = next.map { $0.startMinutes - lesson.endMinutes } ?? 0
            if let next, gap >= 5 {
                events.append(
                    LessonEvent(
                        id: "breakStart:\(key)",
                        kind: .breakStart,
                        fireAt: endAt,
                        subjectID: lesson.subjectID,
                        subject: subject,
                        room: lesson.room,
                        teacher: teacherName(next.teacherID),
                        startMinutes: lesson.startMinutes,
                        endMinutes: lesson.endMinutes,
                        nextSubject: subjectName(next.subjectID),
                        nextRoom: next.room,
                        nextStartMinutes: next.startMinutes,
                        breakMinutes: gap
                    )
                )
            } else {
                events.append(
                    LessonEvent(
                        id: "lessonEnd:\(key)",
                        kind: .lessonEnd,
                        fireAt: endAt,
                        subjectID: lesson.subjectID,
                        subject: subject,
                        room: lesson.room,
                        teacher: teacher,
                        startMinutes: lesson.startMinutes,
                        endMinutes: lesson.endMinutes,
                        nextSubject: next.map { subjectName($0.subjectID) },
                        nextRoom: next?.room,
                        nextStartMinutes: next?.startMinutes,
                        breakMinutes: next == nil ? nil : max(0, gap)
                    )
                )
            }

            // Optionale Vorschau für lange Pausen – bewusst nicht bei jeder
            // kleinen Lücke, damit es nicht wie ein Dauerfeuer wirkt.
            if let next, gap >= 30 {
                let previewAt = DateKit.date(on: day, minutes: next.startMinutes - 10)
                if previewAt > endAt {
                    events.append(
                        LessonEvent(
                            id: "nextLesson:\(key)",
                            kind: .nextLesson,
                            fireAt: previewAt,
                            subjectID: next.subjectID,
                            subject: subjectName(next.subjectID),
                            room: next.room,
                            teacher: teacherName(next.teacherID),
                            startMinutes: next.startMinutes,
                            endMinutes: next.endMinutes,
                            nextSubject: subjectName(next.subjectID),
                            nextRoom: next.room,
                            nextStartMinutes: next.startMinutes
                        )
                    )
                }
            }
        }

        return events.sorted { ($0.fireAt, $0.id) < ($1.fireAt, $1.id) }
    }

    static func events(store: SchoolStore, now: Date = Date()) -> [LessonEvent] {
        let day = DateKit.startOfDay(now)
        return events(
            on: day,
            lessons: store.lessons(on: day),
            changes: store.webUntisChanges(on: day),
            subjectName: { store.subjectName($0) },
            teacherName: { store.teacherName($0) }
        )
    }

    // MARK: - Hilfen

    /// Stabile Identität: WebUntis-IDs überleben eine Neusynchronisation,
    /// lokale UUIDs werden nur als Rückfall verwendet.
    static func lessonKey(_ lesson: Lesson, dateKey: String) -> String {
        let identity = (lesson.externalID?.isEmpty == false ? lesson.externalID! : lesson.id.uuidString)
        return "\(dateKey)-\(identity)-\(lesson.startMinutes)"
    }

    /// Aufeinanderfolgende Stunden desselben Fachs im selben Raum werden als
    /// ein Block behandelt – sonst gäbe es alle 45 Minuten Start und Ende.
    private static func merged(_ lessons: [Lesson]) -> [Lesson] {
        let sorted = lessons.sorted { ($0.startMinutes, $0.endMinutes) < ($1.startMinutes, $1.endMinutes) }
        var result: [Lesson] = []
        for lesson in sorted {
            if var last = result.last,
               last.kind != .cancelled,
               lesson.kind != .cancelled,
               last.subjectID == lesson.subjectID,
               last.room == lesson.room,
               last.teacherID == lesson.teacherID,
               last.endMinutes == lesson.startMinutes {
                last.endMinutes = lesson.endMinutes
                result[result.count - 1] = last
            } else {
                result.append(lesson)
            }
        }
        return result
    }

    private static func matchingChange(
        _ lesson: Lesson,
        kind: WebUntisChangeKind,
        changes: [WebUntisChange]
    ) -> WebUntisChange? {
        changes.first { change in
            guard change.kind == kind else { return false }
            let overlaps = lesson.startMinutes < change.endMinutes && lesson.endMinutes > change.startMinutes
            let sameStart = lesson.startMinutes == change.startMinutes
            return overlaps || sameStart
        }
    }

    private static func changeNote(
        for lesson: Lesson,
        kind: WebUntisChangeKind,
        changes: [WebUntisChange]
    ) -> String {
        matchingChange(lesson, kind: kind, changes: changes)?.text ?? ""
    }
}

extension SchoolStore {
    var effectiveLessonNotifications: LessonNotificationSettings {
        data.settings.effectiveLessonNotifications
    }
}

// MARK: - Auslösung

/// Prüft den Stundenplan in kurzen Abständen, löst aber jedes Ereignis genau
/// einmal aus. Verarbeitete Ereignisse werden im Store persistiert.
@MainActor
@Observable
final class LessonEventScheduler {
    /// Ereignisse, die älter sind, gelten als verpasst (App-Start, Ruhezustand)
    /// und werden still als verarbeitet markiert.
    static let pastGrace: TimeInterval = 90

    private let store: SchoolStore
    private let appState: AppState
    private var timer: Timer?
    private var wakeObserver: NSObjectProtocol?
    private var isRunning = false

    /// Test- und Vorschau-Hook; in der App nil.
    var onDeliver: ((LessonEvent, LessonNotificationSettings) -> Void)?

    /// Für Statusanzeige und Tests: läuft der 15-Sekunden-Takt?
    var isSchedulerRunning: Bool { isRunning }

    init(store: SchoolStore, appState: AppState) {
        self.store = store
        self.appState = appState
    }

    func start() {
        guard !isRunning else { return }
        isRunning = true
        tick()
        let timer = Timer(timeInterval: 15, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
        }
        wakeObserver = nil
        isRunning = false
    }

    /// Ein Durchlauf: verpasste Ereignisse markieren, fällige genau einmal
    /// ausliefern. Mehrere gleichzeitig fällige Ereignisse werden auf das
    /// jüngste reduziert, damit nie ein Schwall entsteht.
    func tick(now: Date = Date()) {
        let settings = store.effectiveLessonNotifications
        var state = store.data.lessonNotificationState ?? LessonNotificationState()
        guard settings.enabled else { return }

        let events = LessonEventEngine.events(store: store, now: now)
        var processed = Set(state.processedEventIDs)
        var due: [LessonEvent] = []
        var changed = false

        for event in events {
            if processed.contains(event.id) { continue }
            let age = now.timeIntervalSince(event.fireAt)
            if age < -1 { continue }
            processed.insert(event.id)
            changed = true
            if age > Self.pastGrace { continue }
            guard settings.allows(event.kind), !settings.isQuiet(at: now) else { continue }
            due.append(event)
        }

        if changed {
            state.processedEventIDs = Array(processed).sorted()
            if state.processedEventIDs.count > 400 {
                state.processedEventIDs.removeFirst(state.processedEventIDs.count - 300)
            }
            store.update { data in
                data.lessonNotificationState = state
            }
        }

        guard let newest = due.max(by: { $0.fireAt < $1.fireAt }) else { return }
        deliver(newest, settings: settings)
    }

    private func deliver(_ event: LessonEvent, settings: LessonNotificationSettings) {
        if let onDeliver {
            onDeliver(event, settings)
            return
        }

        let locked = Self.isScreenLocked
        let active = NSApp.isActive

        if locked {
            Task { await NotificationCenterService.shared.deliverLessonEvent(event) }
            return
        }

        if active {
            LessonHUDController.shared.show(event, store: store, appState: appState, settings: settings)
            return
        }

        guard settings.nativeNotificationsInBackground,
              NotificationCenterService.shared.canDeliver else { return }
        Task { await NotificationCenterService.shared.deliverLessonEvent(event) }
    }

    private static var isScreenLocked: Bool {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        return session?["CGSSessionScreenIsLocked"] as? Bool ?? false
    }
}
