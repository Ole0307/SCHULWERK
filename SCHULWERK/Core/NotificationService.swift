import Foundation
import UserNotifications
import Observation

@Observable
final class NotificationCenterService: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationCenterService()

    var authorizationStatus: UNAuthorizationStatus = .notDetermined
    var lastError: String?
    var pendingCount = 0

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

        // Abend vor dem nächsten Berufsschultag
        if settings.notifySchoolDayEvening,
           let nextDay = DateKit.nextSchoolDay(after: now, weekdays: store.schoolWeekdays, holidays: store.data.holidays, includeToday: false) {
            let evening = DateKit.adding(days: -1, to: nextDay)
            var components = DateKit.calendar.dateComponents([.year, .month, .day], from: evening)
            components.hour = settings.notificationHour
            if let fire = DateKit.calendar.date(from: components), fire > now {
                let lessons = store.lessons(on: nextDay)
                let first = lessons.first.map { store.subjectName($0.subjectID) } ?? "Unterricht"
                let content = UNMutableNotificationContent()
                content.title = "Morgen ist Berufsschule"
                content.body = lessons.isEmpty
                    ? "Der Stundenplan für morgen enthält keine eingetragenen Stunden."
                    : "\(lessons.count) Stunden ab \(first)."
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
}
