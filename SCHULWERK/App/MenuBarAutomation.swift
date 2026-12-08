import AppKit
import SwiftUI

/// Kleine Testhilfe: findet das echte NSStatusItem des `MenuBarExtra` und
/// öffnet dessen Popup, ohne die Bedienungshilfen-Freigabe von macOS zu
/// benötigen. Wird ausschließlich über Startargumente verwendet.
@MainActor
enum MenuBarAutomation {
    static func openPopup() -> Bool {
        if let button = statusButton() {
            button.performClick(nil)
            return true
        }
        return false
    }

    static func statusButton() -> NSStatusBarButton? {
        for window in NSApp.windows {
            if let button = findStatusButton(in: window.contentView) {
                return button
            }
            if window.className.localizedCaseInsensitiveContains("StatusBar"),
               let button = findStatusButton(in: window.contentView) {
                return button
            }
        }
        return nil
    }

    static func pressButton(titled title: String) -> Bool {
        for window in allWindows() where window.isVisible {
            if let button = findButton(titled: title, in: window.contentView) {
                button.performClick(nil)
                return true
            }
        }
        // SwiftUI zeichnet Buttons im MenuBarExtra nicht zwingend als NSButton.
        for window in allWindows() where window.isVisible {
            if pressAccessibilityElement(titled: title, in: window.contentView, depth: 0) {
                return true
            }
        }
        return false
    }

    private static func pressAccessibilityElement(titled title: String, in object: Any?, depth: Int) -> Bool {
        guard let object, depth < 14 else { return false }
        if let element = object as? NSAccessibilityElement {
            if element.accessibilityLabel() == title, element.accessibilityPerformPress() {
                return true
            }
            for child in element.accessibilityChildren() ?? [] {
                if pressAccessibilityElement(titled: title, in: child, depth: depth + 1) { return true }
            }
        }
        if let view = object as? NSView {
            if view.accessibilityLabel() == title, view.accessibilityPerformPress() {
                return true
            }
            for child in view.accessibilityChildren() ?? [] {
                if pressAccessibilityElement(titled: title, in: child, depth: depth + 1) { return true }
            }
        }
        return false
    }

    static func allWindows() -> [NSWindow] {
        var result = NSApp.windows
        var index = 0
        while index < result.count {
            result.append(contentsOf: result[index].childWindows ?? [])
            index += 1
        }
        return result
    }

    static func dumpWindows() {
        log("SWWINDOW key=\(NSApp.keyWindow?.className ?? "-") main=\(NSApp.mainWindow?.className ?? "-")")
        for window in allWindows() {
            log("SWWINDOW class=\(window.className) title=\(window.title) visible=\(window.isVisible) frame=\(window.frame)")
            dumpViews(window.contentView, depth: 0)
        }
    }

    static func log(_ message: String) {
        FileHandle.standardError.write(Data((message + "\n").utf8))
    }

    private static func findStatusButton(in view: NSView?) -> NSStatusBarButton? {
        guard let view else { return nil }
        if let button = view as? NSStatusBarButton { return button }
        for subview in view.subviews {
            if let button = findStatusButton(in: subview) { return button }
        }
        return nil
    }

    private static func findButton(titled title: String, in view: NSView?) -> NSButton? {
        guard let view else { return nil }
        if let button = view as? NSButton, button.title == title, button.isEnabled {
            return button
        }
        for subview in view.subviews {
            if let button = findButton(titled: title, in: subview) { return button }
        }
        return nil
    }

    private static func dumpViews(_ view: NSView?, depth: Int) {
        guard let view, depth < 6 else { return }
        log("SWVIEW depth=\(depth) class=\(type(of: view)) frame=\(view.frame)")
        for subview in view.subviews {
            dumpViews(subview, depth: depth + 1)
        }
    }
}

extension Notification.Name {
    /// Testhook: löst denselben Speicherpfad aus wie der „Anlegen“-Button.
    static let swTestCommitMenuBar = Notification.Name("SWTestCommitMenuBar")
    /// Testhook: löst denselben Pfad aus wie „SCHULWERK öffnen“.
    static let swTestOpenMain = Notification.Name("SWTestOpenMain")
}

#if DEBUG
/// Reproduzierbare visuelle und funktionale Prüfung des echten
/// Menüleisten-Popups sowie des App-Verhaltens. Wird nur über
/// Startargumente aktiviert und läuft unabhängig vom Hauptfenster.
@MainActor
enum AppTestHooks {
    static func runIfRequested() {
        let args = ProcessInfo.processInfo.arguments
        guard args.contains(where: { $0.hasPrefix("--test-") }) else { return }
        Task { @MainActor in
            if args.contains("--test-list-windows") {
                await wait(2)
                MenuBarAutomation.dumpWindows()
            }
            if args.contains("--test-menubar") {
                await runMenuBar(args)
            }
            if args.contains("--test-behavior-cycle") {
                await runBehaviorCycle()
            }
            if args.contains("--test-background-window") {
                await runBackgroundWindow()
            }
            if args.contains("--test-autostart") {
                runAutostartCheck()
            }
            if args.contains("--test-services") {
                await runServiceCheck()
            }
            if args.contains("--test-background-popup") {
                await runBackgroundPopup()
            }
            if args.contains("--test-homework") {
                await runHomework(args)
            }
            if args.contains("--test-settings") {
                await wait(2)
                NSApp.activate(ignoringOtherApps: true)
                let shown = NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
                    || NSApp.sendAction(Selector(("showPreferencesWindow:")), to: nil, from: nil)
                await wait(1.2)
                for window in NSApp.windows {
                    MenuBarAutomation.log("SWSET window=\(window.title) frame=\(window.frame) visible=\(window.isVisible)")
                    if window.frame.width >= 800 && window.frame.width <= 980 && window.frame.height >= 500 {
                        window.makeKeyAndOrderFront(nil)
                    }
                }
                MenuBarAutomation.log("SWSW settings shown=\(shown)")
            }
            if args.contains("--test-quit") {
                await wait(3)
                MenuBarAutomation.log("SWSW terminate")
                NSApp.terminate(nil)
            }
        }
    }

    private static func runMenuBar(_ args: [String]) async {
        guard let store = AppRuntime.shared.store, let app = AppRuntime.shared.appState else {
            MenuBarAutomation.log("SWSW menu bar runtime missing")
            return
        }
        let seed = argument(after: "--test-menubar", in: args) ?? "Prüfung 11.02.2027"
        await wait(2)
        app.menuBarInputSeed = seed
        await wait(0.8)
        NSApp.activate(ignoringOtherApps: true)
        let opened = MenuBarAutomation.openPopup()
        MenuBarAutomation.log("SWSW popup opened=\(opened) seed=\(seed) background=\(AppRuntime.shared.isBackgroundMode)")
        await wait(1.2)
        if opened { MenuBarAutomation.dumpWindows() }

        guard args.contains("--test-menubar-save") else { return }
        NotificationCenter.default.post(name: .swTestCommitMenuBar, object: nil)
        MenuBarAutomation.log("SWSW save posted")
        await wait(1.2)
        MenuBarAutomation.log("SWSW counts exams=\(store.data.exams.count) tasks=\(store.data.assignments.count) notes=\(store.data.notes.count) events=\(store.data.events.count)")
    }

    private static func runBehaviorCycle() async {
        guard let store = AppRuntime.shared.store else { return }
        await wait(3)
        setBackground(true, store: store)
        await wait(2)
        MenuBarAutomation.log("SWSW policy background=\(NSApp.activationPolicy().rawValue) visibleMain=\(visibleMainWindowCount())")
        setBackground(false, store: store)
        await wait(2)
        MenuBarAutomation.log("SWSW policy regular=\(NSApp.activationPolicy().rawValue) visibleMain=\(visibleMainWindowCount())")
    }

    private static func runBackgroundWindow() async {
        await wait(3)
        MenuBarAutomation.log("SWSW bg policy=\(NSApp.activationPolicy().rawValue) visibleMain=\(visibleMainWindowCount())")
        NSApp.activate(ignoringOtherApps: true)
        let popup = MenuBarAutomation.openPopup()
        MenuBarAutomation.log("SWSW bg popup=\(popup) bridge=\(WindowBridge.shared.openMainWindow != nil)")
        await wait(1.2)
        NotificationCenter.default.post(name: .swTestOpenMain, object: nil)
        await wait(2)
        MenuBarAutomation.log("SWSW bg opened visibleMain=\(visibleMainWindowCount())")
        if let window = mainWindow() {
            window.performClose(nil)
        }
        await wait(2)
        MenuBarAutomation.log("SWSW bg closed visibleMain=\(visibleMainWindowCount()) running=true")
        WindowBridge.shared.openMainWindow?()
        await wait(2)
        MenuBarAutomation.log("SWSW bg reopened visibleMain=\(visibleMainWindowCount())")
    }

    private static func runAutostartCheck() {
        let controller = AppBehaviorController.shared
        controller.refreshLaunchAtLogin()
        MenuBarAutomation.log("SWSW autostart before=\(controller.launchAtLoginStatusText)")
        controller.setLaunchAtLogin(true)
        MenuBarAutomation.log("SWSW autostart enabled=\(controller.launchAtLoginStatusText) error=\(controller.lastError ?? "-")")
        controller.setLaunchAtLogin(false)
        MenuBarAutomation.log("SWSW autostart disabled=\(controller.launchAtLoginStatusText) error=\(controller.lastError ?? "-")")
    }

    private static func runServiceCheck() async {
        guard let webUntis = AppRuntime.shared.webUntis,
              let lessonEvents = AppRuntime.shared.lessonEvents else { return }
        await wait(3)
        MenuBarAutomation.log("SWSW services webuntis=\(webUntis.isBackgroundLoopRunning) scheduler=\(lessonEvents.isSchedulerRunning)")
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.didWakeNotification, object: nil)
        await wait(1)
        MenuBarAutomation.log("SWSW wake delivered")
    }

    /// Öffnet die echte Hausaufgabenansicht mit einem reproduzierbaren
    /// Datensatz. Nur für die visuelle Prüfung in einem temporären Datenordner.
    private static func runHomework(_ args: [String]) async {
        // Niemals Testdaten in den echten Anwendungsordner schreiben.
        guard ProcessInfo.processInfo.environment["SCHULWERK_DATA_DIR"] != nil else {
            MenuBarAutomation.log("SWSW homework blocked: SCHULWERK_DATA_DIR missing")
            return
        }
        guard let store = AppRuntime.shared.store, let app = AppRuntime.shared.appState else {
            MenuBarAutomation.log("SWSW homework runtime missing")
            return
        }
        await wait(3)
        let subjectID = store.sortedSubjects.first?.id
        var task = Assignment(
            title: "Binomialverteilung – Seite 42",
            details: "Aufgaben 3 bis 7 bearbeiten und den Rechenweg dokumentieren.",
            kind: .homework,
            subjectID: subjectID,
            dueDate: DateKit.adding(days: 2, to: DateKit.startOfDay(Date())),
            priority: .high
        )
        task.submissionNote = "Auf Papier abgegeben"
        if args.contains("--test-homework-submitted")
            || args.contains("--test-homework-editor")
            || args.contains("--test-homework-unsubmit") {
            task = HomeworkWorkflow.submitted(task)
        }
        if args.contains("--test-homework-unsubmit") {
            task = HomeworkWorkflow.reopened(task)
        }
        store.upsert(task, in: \.assignments)
        store.saveImmediately()
        app.section = .homework
        WindowBridge.shared.openMainWindow?()
        await wait(1.2)
        NSApp.activate(ignoringOtherApps: true)
        if args.contains("--test-homework-editor") {
            app.selectedTaskID = task.id
        }
        MenuBarAutomation.log(
            "SWSW homework title=\(task.title) status=\(task.status.rawValue) completed=\(task.completedAt != nil) editor=\(args.contains("--test-homework-editor"))"
        )
    }

    private static func runBackgroundPopup() async {
        guard let store = AppRuntime.shared.store else { return }
        await wait(3)
        setBackground(true, store: store)
        await wait(2)
        NSApp.activate(ignoringOtherApps: true)
        let opened = MenuBarAutomation.openPopup()
        MenuBarAutomation.log("SWSW background popup=\(opened) policy=\(NSApp.activationPolicy().rawValue)")
    }

    private static func setBackground(_ enabled: Bool, store: SchoolStore) {
        var behavior = store.effectiveAppBehavior
        behavior.backgroundMode = enabled
        store.data.settings.appBehavior = behavior
        AppBehaviorController.shared.apply(store: store)
    }

    private static func mainWindow() -> NSWindow? {
        NSApp.windows.first { $0.frame.width > 800 && $0.frame.height > 600 }
    }

    private static func visibleMainWindowCount() -> Int {
        NSApp.windows.filter { $0.isVisible && $0.frame.width > 800 && $0.frame.height > 600 }.count
    }

    private static func argument(after flag: String, in args: [String]) -> String? {
        guard let index = args.firstIndex(of: flag), args.indices.contains(index + 1) else { return nil }
        return args[index + 1]
    }

    private static func wait(_ seconds: Double) async {
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }
}
#endif
