import SwiftUI
import AppKit

@main
struct SchulwerkApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var store: SchoolStore
    @State private var appState = AppState()
    @State private var webUntis: WebUntisCoordinator

    init() {
        let store = SchoolStore()
        _store = State(initialValue: store)
        _webUntis = State(initialValue: WebUntisCoordinator(store: store))
    }

    var body: some Scene {
        WindowGroup("SCHULWERK", id: "main") {
            RootView()
                .environment(store)
                .environment(appState)
                .environment(webUntis)
                .frame(minWidth: 1060, minHeight: 680)
        }
        .defaultSize(width: 1340, height: 880)
        .commands {
            AppCommands(store: store, state: appState)
        }

        Window("Schnelleingabe", id: "quickEntry") {
            QuickEntryView()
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
            Label("SCHULWERK", systemImage: "graduationcap.fill")
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .environment(store)
                .environment(appState)
                .environment(webUntis)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        GlobalHotKeyCenter.shared.install {
            NSApp.activate(ignoringOtherApps: true)
            WindowBridge.shared.openQuickEntry?()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationWillTerminate(_ notification: Notification) {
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
        var hotKeyID = EventHotKeyID(signature: OSType(0x53434C57), id: 1)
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
