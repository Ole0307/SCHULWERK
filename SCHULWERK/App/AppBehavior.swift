import AppKit
import Observation
import ServiceManagement
import SwiftUI

extension SchoolStore {
    var effectiveAppBehavior: AppBehaviorSettings { data.settings.effectiveAppBehavior }
}

/// Steuert das Betriebsverhalten (Dock/Menüleiste) und den Login-Start.
/// Eine einzige Instanz, damit AppDelegate, Einstellungen und Menüleiste
/// denselben Zustand sehen.
@MainActor
@Observable
final class AppBehaviorController {
    static let shared = AppBehaviorController()

    private(set) var launchAtLoginStatus: SMAppService.Status = SMAppService.mainApp.status
    private(set) var launchAtLoginEnabled = SMAppService.mainApp.status == .enabled
    var lastError: String?

    private init() {}

    var launchAtLoginStatusText: String {
        switch launchAtLoginStatus {
        case .enabled: return "Aktiv – SCHULWERK startet beim Anmelden."
        case .requiresApproval: return "Freigabe in den Systemeinstellungen erforderlich."
        case .notRegistered: return "Nicht registriert."
        case .notFound: return "App für den Login-Start nicht gefunden."
        @unknown default: return "Status unbekannt."
        }
    }

    /// Wendet die Aktivierungsrichtlinie sofort an. `hideWindows` schließt beim
    /// Wechsel in den Hintergrund ein sichtbares Hauptfenster, damit wirklich
    /// kein Fenster offen bleibt; das Menüleistensymbol bleibt unberührt.
    func apply(store: SchoolStore, hideWindows: Bool = true) {
        let background = AppRuntime.isBackgroundLaunch(store: store)
        let policy: NSApplication.ActivationPolicy = background ? .accessory : .regular
        if NSApp.activationPolicy() != policy {
            NSApp.setActivationPolicy(policy)
        }
        if background, hideWindows {
            hideMainWindows()
        }
    }

    func hideMainWindows() {
        for window in NSApp.windows where window.isVisible && window.canBecomeMain {
            // SwiftUI setzt bei diesem Fenster keinen Titel; die Größe trennt
            // es zuverlässig vom Menüleisten-Popup und von Einstellungen.
            let isMainWindow = window.frame.width >= 900 && window.frame.height >= 650
                || window.identifier?.rawValue.localizedCaseInsensitiveContains("main") == true
            guard isMainWindow else { continue }
            window.orderOut(nil)
        }
    }

    func refreshLaunchAtLogin() {
        launchAtLoginStatus = SMAppService.mainApp.status
        launchAtLoginEnabled = launchAtLoginStatus == .enabled
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        lastError = nil
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            lastError = error.localizedDescription
        }
        refreshLaunchAtLogin()
    }

    func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}

/// Hält die zentralen Objekte für den AppDelegate. SwiftUI erzeugt sie im
/// `App`-Init; der Delegate startet damit Scheduler und Synchronisation auch,
/// wenn nie ein Hauptfenster geöffnet wurde.
@MainActor
final class AppRuntime {
    static let shared = AppRuntime()

    private(set) var store: SchoolStore?
    private(set) var appState: AppState?
    private(set) var webUntis: WebUntisCoordinator?
    private(set) var lessonEvents: LessonEventScheduler?
    /// Testhook: Menüleisten-Eingabe vorbelegen, ohne echte Tastatureingaben.
    var menuBarInputSeed: String?
    private var wakeObserver: NSObjectProtocol?
    private var didStart = false
    private var didRetry = false

    private init() {}

    static func isBackgroundLaunch(store: SchoolStore?) -> Bool {
        if ProcessInfo.processInfo.arguments.contains("--background") { return true }
        return store?.effectiveAppBehavior.backgroundMode ?? false
    }

    var isBackgroundMode: Bool { Self.isBackgroundLaunch(store: store) }

    func configure(
        store: SchoolStore,
        appState: AppState,
        webUntis: WebUntisCoordinator,
        lessonEvents: LessonEventScheduler
    ) {
        self.store = store
        self.appState = appState
        self.webUntis = webUntis
        self.lessonEvents = lessonEvents
    }

    /// Startet alles, was ohne Hauptfenster weiterlaufen muss. Idempotent, weil
    /// die RootView bei geöffnetem Fenster dieselben Starts erneut anstößt.
    func startBackgroundServices() {
        guard let store, let webUntis, let lessonEvents else {
            guard !didRetry else { return }
            didRetry = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                self?.startBackgroundServices()
            }
            return
        }

        store.ensureDirectories()
        _ = store.maybeCreateAutomaticBackup()
        DockBadge.update(store: store)

        let behavior = store.effectiveAppBehavior
        if !isBackgroundMode || behavior.backgroundSyncEnabled {
            webUntis.start()
        }
        lessonEvents.start()

        NotificationCenterService.shared.refreshAuthorizationStatus()
        NotificationCenterService.shared.reschedule(store: store)
        AppBehaviorController.shared.refreshLaunchAtLogin()
        AppBehaviorController.shared.apply(store: store)
        if isBackgroundMode {
            // SwiftUI legt das Fenster erst nach `didFinishLaunching` an.
            for delay in [0.2, 0.8, 1.6] {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                    AppBehaviorController.shared.hideMainWindows()
                }
            }
        }
        observeWake()

        didStart = true
    }

    /// Reagiert auf Änderungen der Hintergrundsynchronisation in den
    /// Einstellungen, ohne einen Neustart zu verlangen.
    func applyBackgroundSyncPreference() {
        guard let store, let webUntis else { return }
        if isBackgroundMode && !store.effectiveAppBehavior.backgroundSyncEnabled {
            webUntis.stop()
        } else {
            webUntis.start()
        }
    }

    private func observeWake() {
        guard wakeObserver == nil else { return }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.handleWake() }
        }
    }

    /// Nach dem Aufwachen wird der Stundenplan neu bewertet, verpasste
    /// Ereignisse werden über die stabile Ereignis-ID genau einmal gemeldet
    /// und Erinnerungen neu berechnet. Timer laufen im Ruhezustand nicht
    /// sekundengenau weiter – deshalb der explizite Tick.
    private func handleWake() {
        lessonEvents?.tick()
        if let store {
            NotificationCenterService.shared.reschedule(store: store)
            DockBadge.update(store: store)
        }
        if let webUntis, webUntis.isConnected {
            Task { _ = await webUntis.syncNow(manual: false) }
        }
    }

    func stop() {
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
            self.wakeObserver = nil
        }
    }
}
