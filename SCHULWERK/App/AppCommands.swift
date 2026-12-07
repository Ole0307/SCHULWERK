import SwiftUI

import AppKit

struct AppCommands: Commands {
    let store: SchoolStore
    let state: AppState

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Neue Aufgabe") {
                state.section = .tasks
                state.pendingNewAssignment += 1
            }
            .keyboardShortcut("n", modifiers: .command)

            Button("Neue Notiz") {
                state.section = .notes
            }
            .keyboardShortcut("n", modifiers: [.command, .shift])

            Divider()

            Button("Schnelleingabe …") {
                NSApp.activate(ignoringOtherApps: true)
                WindowBridge.shared.openQuickEntry?()
            }
            .keyboardShortcut("n", modifiers: [.command, .option])
        }

        CommandGroup(after: .importExport) {
            Divider()
            Button("JSON exportieren …") {
                AppFileActions.exportJSON(store: store, state: state)
            }
            Button("Noten als CSV exportieren …") {
                AppFileActions.exportCSV(store: store, state: state)
            }
            Button("Sicherung importieren …") {
                AppFileActions.importJSON(store: store, state: state)
            }
            Divider()
            Button("Sicherung jetzt erstellen") {
                AppFileActions.createBackup(store: store, state: state)
            }
            .keyboardShortcut("b", modifiers: [.command, .shift])
        }

        CommandGroup(after: .sidebar) {
            Button("Globale Suche …") {
                state.searchPresented = true
            }
            .keyboardShortcut("k", modifiers: .command)

            Button("Dashboard") {
                state.section = .dashboard
            }
            .keyboardShortcut("0", modifiers: .command)
        }

        CommandMenu("Gehe zu") {
            ForEach(Array(AppSection.allCases.prefix(9).enumerated()), id: \.element) { index, section in
                Button(section.title) {
                    state.section = section
                }
                .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
            }
            Divider()
            Button("Einstellungen") { state.section = .settings }
                .keyboardShortcut(",", modifiers: .command)
        }

        CommandGroup(replacing: .help) {
            Button("SCHULWERK-Hilfe") {
                state.section = .settings
            }
            Divider()
            Button("Über SCHULWERK") {
                NSApp.orderFrontStandardAboutPanel(nil)
            }
        }
    }
}
