import Foundation
import UserNotifications
import Observation

@Observable
final class NotificationCenterService: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationCenterService()

    var authorizationStatus: UNAuthorizationStatus = .notDetermined
    var lastError: String?
    var pendingCount = 0
    /// Wird beim Antippen einer Mitteilung aufgerufen (z. B. Stundenplan öffnen).
    var handleOpen: (([AnyHashable: Any]) -> Void)?

    private override init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    func refreshAuthorizationStatus() {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            DispatchQueue.main.async {
                self.authorizationStatus = settings.authorizationStatus
            }
        }
    }

    @discardableResult
    func requestAuthorization() async -> Bool {
        do {
            let granted = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
            await MainActor.run {
                self.authorizationStatus = granted ? .authorized : .denied
            }
            return granted
        } catch {
            await MainActor.run {
                self.lastError = error.localizedDescription
            }
            return false
        }
    }

    func clearPending() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        pendingCount = 0
    }

    func reschedule(store: SchoolStore) {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        guard store.data.settings.notificationsEnabled else {
            pendingCount = 0
            return
        }
        center.getNotificationSettings { settings in
            guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else {
                return
            }
            let requests = Self.buildRequests(store: store)
            for request in requests {
                center.add(request) { error in
                    if let error {
                        DispatchQueue.main.async { self.lastError = error.localizedDescription }
                    }
                }
            }
            DispatchQueue.main.async { self.pendingCount = requests.count }
        }
    }

    static func buildRequests(store: SchoolStore, now: Date = Date()) -> [UNNotificationRequest] {
        let settings = store.data.settings
        var requests: [UNNotificationRequest] = []

        // Abend vor dem nächsten tatsächlichen Berufsschultag. Bei verbundenem
        // WebUntis zählt nur ein Tag mit Unterricht – kein leerer Tag aus einer
        // manuell gepflegten Wochenstruktur.
        if settings.notifySchoolDayEvening,
           let nextDay = store.nextSchoolDayForReminder(after: now) {
            let evening = DateKit.adding(days: -1, to: nextDay)
            var components = DateKit.calendar.dateComponents([.year, .month, .day], from: evening)
            components.hour = settings.notificationHour
            if let fire = DateKit.calendar.date(from: components), fire > now {
                let lessons = store.lessons(on: nextDay).filter { $0.kind != .cancelled }
                let first = lessons.first.map { store.subjectName($0.subjectID) } ?? "Unterricht"
                let block = store.usesSyncedTimetable ? store.schoolBlock(containing: nextDay) : nil
                let content = UNMutableNotificationContent()
                content.title = (block?.dayCount ?? 0) > 1 ? "Morgen: Berufsschulblock" : "Morgen ist Berufsschule"
                let hoursText = lessons.count == 1 ? "1 Stunde" : "\(lessons.count) Stunden"
                if lessons.isEmpty {
                    content.body = "Der Stundenplan für morgen enthält keine eingetragenen Stunden."
                } else if let block, block.dayCount > 1 {
                    let dayNumber = DateKit.daysBetween(block.start, nextDay) + 1
                    content.body = "Tag \(dayNumber) von \(block.dayCount) · \(hoursText) ab \(first)."
                } else {
                    content.body = "\(hoursText) ab \(first)."
                }
                content.sound = .default
                let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
                requests.append(UNNotificationRequest(identifier: "schulwerk.schoolday.\(components.day ?? 0)", content: content, trigger: trigger))
            }
        }

        // Prüfungen
        if settings.notifyExamDaysBefore > 0 {
            for exam in store.upcomingExams where exam.reminderEnabled {
                guard let fireDay = DateKit.calendar.date(byAdding: .day, value: -settings.notifyExamDaysBefore, to: DateKit.startOfDay(exam.date)) else { continue }
                var components = DateKit.calendar.dateComponents([.year, .month, .day], from: fireDay)
                components.hour = 9
                guard let fire = DateKit.calendar.date(from: components), fire > now else { continue }
                let content = UNMutableNotificationContent()
                content.title = "Prüfung in \(settings.notifyExamDaysBefore) Tagen"
                content.body = "\(exam.title) · \(store.subjectName(exam.subjectID)) am \(DateKit.format(exam.date, choice: settings.dateFormat))."
                content.sound = .default
                requests.append(UNNotificationRequest(
                    identifier: "schulwerk.exam.\(exam.id.uuidString)",
                    content: content,
                    trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
                ))
            }
        }

        // Fällige Aufgaben
        if settings.notifyTaskDue {
            for task in store.openAssignments {
                guard let due = task.dueDate, task.reminderEnabled else { continue }
                var components = DateKit.calendar.dateComponents([.year, .month, .day], from: due)
                components.hour = 9
                guard let fire = DateKit.calendar.date(from: components), fire > now else { continue }
                let content = UNMutableNotificationContent()
                content.title = task.kind == .homework ? "Hausaufgabe fällig" : "Aufgabe fällig"
                content.body = task.title
                content.sound = .default
                requests.append(UNNotificationRequest(
                    identifier: "schulwerk.task.\(task.id.uuidString)",
                    content: content,
                    trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
                ))
            }
        }

        // Überfällige Aufgaben am nächsten Morgen
        if settings.notifyOverdue && !store.overdueAssignments.isEmpty {
            let tomorrow = DateKit.adding(days: 1, to: now)
            var components = DateKit.calendar.dateComponents([.year, .month, .day], from: tomorrow)
            components.hour = 8
            if let fire = DateKit.calendar.date(from: components), fire > now {
                let content = UNMutableNotificationContent()
                content.title = "\(store.overdueAssignments.count) überfällige Aufgaben"
                content.body = "Öffne SCHULWERK, um deine offenen Aufgaben zu prüfen."
                content.sound = .default
                requests.append(UNNotificationRequest(
                    identifier: "schulwerk.overdue",
                    content: content,
                    trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
                ))
            }
        }

        return requests
    }

    /// Nur wenn macOS Mitteilungen wirklich zustellt – sonst bleibt die
    /// Einblendung in der App die einzige Darstellung.
    var canDeliver: Bool {
        authorizationStatus == .authorized || authorizationStatus == .provisional
    }

    /// Unterrichtswechsel als native Mitteilung (Hintergrund, Sperrbildschirm).
    /// Die Ereignis-ID dient als Identifier – macOS ersetzt sie statt sie zu
    /// verdoppeln.
    func deliverLessonEvent(_ event: LessonEvent) async {
        guard canDeliver else { return }
        let content = UNMutableNotificationContent()
        content.title = event.nativeTitle
        content.body = event.nativeBody
        content.sound = .default
        content.userInfo = ["schulwerk.section": "schedule"]
        try? await UNUserNotificationCenter.current().add(
            UNNotificationRequest(
                identifier: "schulwerk.lesson.\(event.id)",
                content: content,
                trigger: nil
            )
        )
    }

    func sendTestNotification() async {
        if authorizationStatus != .authorized {
            _ = await requestAuthorization()
        }
        let content = UNMutableNotificationContent()
        content.title = "SCHULWERK funktioniert"
        content.body = "Benachrichtigungen sind eingerichtet."
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)
        try? await UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: "schulwerk.test", content: content, trigger: trigger)
        )
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        Task { @MainActor in
            NotificationCenterService.shared.handleOpen?(userInfo)
        }
        completionHandler()
    }
}
