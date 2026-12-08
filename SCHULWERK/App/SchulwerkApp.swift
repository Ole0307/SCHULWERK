import SwiftUI
import AppKit

@main
struct SchulwerkApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var store: SchoolStore
    @State private var appState: AppState
    @State private var webUntis: WebUntisCoordinator
    @State private var lessonEvents: LessonEventScheduler

    init() {
        let store = SchoolStore()
        let appState = AppState()
        _store = State(initialValue: store)
        _appState = State(initialValue: appState)
        _webUntis = State(initialValue: WebUntisCoordinator(store: store))
        _lessonEvents = State(initialValue: LessonEventScheduler(store: store, appState: appState))
        AppRuntime.shared.configure(
            store: store,
            appState: appState,
            webUntis: _webUntis.wrappedValue,
            lessonEvents: _lessonEvents.wrappedValue
        )
    }

    var body: some Scene {
        Window("SCHULWERK", id: "main") {
            RootView()
                .environment(store)
                .environment(appState)
                .environment(webUntis)
                .environment(lessonEvents)
                .frame(minWidth: 1060, minHeight: 680)
        }
        .defaultSize(width: 1340, height: 880)
        // Beim Start im Hintergrundmodus entsteht kein unnötiges Hauptfenster.
        // Das Menüleistensymbol ist eine eigene Szene und bleibt verfügbar.
        .defaultLaunchBehavior(AppRuntime.isBackgroundLaunch(store: store) ? .suppressed : .presented)
        .commands {
            AppCommands(store: store, state: appState)
        }

        Window("Schnelleingabe", id: "quickEntry") {
            SmartQuickEntryView()
                .environment(store)
                .environment(appState)
                .environment(webUntis)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .defaultSize(width: 600, height: 520)

        MenuBarExtra {
            MenuBarView()
                .environment(store)
                .environment(appState)
                .environment(webUntis)
        } label: {
            MenuBarLabel()
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .environment(store)
                .environment(appState)
                .environment(webUntis)
                .environment(lessonEvents)
        }
    }
}

/// Das Label erscheint beim Start auch ohne Hauptfenster und setzt deshalb die
/// Fensterbrücken – so funktionieren globaler Hotkey und Menüleisten-Aktionen
/// ebenfalls im Hintergrundmodus.
private struct MenuBarLabel: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Label("SCHULWERK", systemImage: "graduationcap.fill")
            .onAppear {
                WindowBridge.shared.openQuickEntry = { openWindow(id: "quickEntry") }
                WindowBridge.shared.openMainWindow = { openWindow(id: "main") }
                NotificationCenterService.shared.handleOpen = { _ in
                    AppRuntime.shared.appState?.section = .schedule
                    NSApp.activate(ignoringOtherApps: true)
                    openWindow(id: "main")
                }
            }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        if let store = AppRuntime.shared.store {
            AppBehaviorController.shared.apply(store: store, hideWindows: false)
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        AppRuntime.shared.startBackgroundServices()
#if DEBUG
        AppTestHooks.runIfRequested()
#endif
        GlobalHotKeyCenter.shared.install {
            NSApp.activate(ignoringOtherApps: true)
            if let openQuickEntry = WindowBridge.shared.openQuickEntry {
                openQuickEntry()
            } else {
                WindowBridge.shared.openMainWindow?()
            }
        }
#if DEBUG
        // Reproduzierbarer Test der Benachrichtigungsidentität:
        // open dist/SCHULWERK.app --args --test-notification
        if ProcessInfo.processInfo.arguments.contains("--test-notification") {
            Task {
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                await NotificationCenterService.shared.sendTestNotification()
            }
        }
#endif
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        guard let store = AppRuntime.shared.store else { return false }
        if AppRuntime.shared.isBackgroundMode { return false }
        return !store.effectiveAppBehavior.keepInBackgroundOnClose
    }

    func applicationWillTerminate(_ notification: Notification) {
        AppRuntime.shared.stop()
        NotificationCenterService.shared.clearPending()
    }
}

enum AppFileActions {
    @MainActor
    static func createBackup(store: SchoolStore, state: AppState) {
        if store.createBackup(label: "Manuell") != nil {
            state.showToast("Sicherung erstellt")
            store.statusMessage = "Sicherung erstellt"
        } else {
            store.errorMessage = "Die Sicherung konnte nicht erstellt werden."
        }
    }

    @MainActor
    static func exportJSON(store: SchoolStore, state: AppState) {
        let panel = NSSavePanel()
        panel.title = "SCHULWERK-Daten exportieren"
        panel.nameFieldStringValue = "SCHULWERK-Export-\(DateKit.format(Date(), choice: .iso)).json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try store.exportJSON(to: url)
            state.showToast("Export gespeichert")
        } catch {
            store.errorMessage = error.localizedDescription
        }
    }

    @MainActor
    static func importJSON(store: SchoolStore, state: AppState) {
        let panel = NSOpenPanel()
        panel.title = "SCHULWERK-Sicherung auswählen"
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let raw = try Data(contentsOf: url)
            try store.importJSON(raw, mode: .replace)
            state.showToast("Daten importiert", symbol: "square.and.arrow.down")
        } catch {
            store.errorMessage = error.localizedDescription
        }
    }

    @MainActor
    static func exportCSV(store: SchoolStore, state: AppState) {
        let panel = NSSavePanel()
        panel.title = "Noten als CSV exportieren"
        panel.nameFieldStringValue = "SCHULWERK-Noten.csv"
        panel.allowedContentTypes = [.commaSeparatedText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let csv = try CSVService.exportGrades(store: store)
            try csv.write(to: url, atomically: true, encoding: .utf8)
            state.showToast("CSV exportiert")
        } catch {
            store.errorMessage = error.localizedDescription
        }
    }
}

import Carbon.HIToolbox

/// Globaler Hotkey (⌥⌘N) ohne Bedienungshilfen-Berechtigung.
final class GlobalHotKeyCenter {
    static let shared = GlobalHotKeyCenter()
    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private var action: (() -> Void)?

    private init() {}

    func install(action: @escaping () -> Void) {
        self.action = action
        guard handlerRef == nil else { return }
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let pointer = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, userData -> OSStatus in
                guard let userData else { return noErr }
                let center = Unmanaged<GlobalHotKeyCenter>.fromOpaque(userData).takeUnretainedValue()
                DispatchQueue.main.async { center.action?() }
                return noErr
            },
            1,
            &eventType,
            pointer,
            &handlerRef
        )
        let hotKeyID = EventHotKeyID(signature: OSType(0x53434C57), id: 1)
        RegisterEventHotKey(
            UInt32(kVK_ANSI_N),
            UInt32(cmdKey | optionKey),
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
    }
}
