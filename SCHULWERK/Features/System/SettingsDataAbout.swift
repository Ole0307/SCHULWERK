import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - Daten

struct SettingsDataSection: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app

    @State private var importMode: ImportMode = .replace
    @State private var pendingImportURL: URL?
    @State private var csvSummary: SettingsCSVSummary?
    @State private var message: String?
    @State private var messageIsError = false
    @State private var showResetFirst = false
    @State private var showResetSecond = false
    @State private var showSampleConfirm = false
    @State private var showOnboardingConfirm = false

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.lg) {
            SWCard("Datenbestand", symbol: "internaldrive.fill", tint: .blue) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: SWSpacing.xs)], spacing: SWSpacing.xs) {
                    SettingsCountTile(label: "Fächer", value: store.data.subjects.count, symbol: "book.closed.fill")
                    SettingsCountTile(label: "Noten", value: store.data.grades.count, symbol: "chart.bar.fill")
                    SettingsCountTile(label: "Aufgaben", value: store.data.assignments.count, symbol: "checklist")
                    SettingsCountTile(label: "Notizen", value: store.data.notes.count, symbol: "note.text")
                    SettingsCountTile(label: "Dokumente", value: store.data.documents.count, symbol: "doc.fill")
                    SettingsCountTile(label: "Karten", value: store.data.decks.reduce(0) { $0 + $1.cards.count }, symbol: "rectangle.on.rectangle.angled")
                }
            }

            SWCard("Vollständige Sicherung (JSON)", symbol: "curlybraces.square.fill", tint: .teal) {
                VStack(alignment: .leading, spacing: SWSpacing.sm) {
                    Text("Exportiert alle Fächer, Noten, Aufgaben, Notizen, Dokumentverweise und Einstellungen in eine Datei.")
                        .font(SWFont.secondary)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: SWSpacing.xs) {
                        Button("JSON exportieren …") { exportJSON() }
                            .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
                        Button("JSON importieren …") { chooseJSON() }
                            .buttonStyle(SWSecondaryButtonStyle())
                        Spacer()
                    }
                    Divider().opacity(0.5)
                    HStack {
                        Text("Importmodus")
                            .font(SWFont.body)
                        Spacer()
                        Picker("Importmodus", selection: $importMode) {
                            ForEach(ImportMode.allCases) { mode in
                                Text(mode.title).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 230)
                    }
                    Text(importMode == .replace
                         ? "Ersetzen überschreibt alle aktuellen Daten. Vorher wird automatisch eine Sicherung angelegt."
                         : "Zusammenführen ergänzt fehlende Einträge und lässt vorhandene Daten unverändert.")
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            SWCard("CSV", symbol: "tablecells", tint: .orange) {
                VStack(alignment: .leading, spacing: SWSpacing.sm) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Noten importieren")
                                .font(SWFont.body)
                            Text("Kopfzeile: \(CSVService.gradeHeader)")
                                .font(SWFont.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                        Spacer()
                        Button("CSV wählen …") { importGradesCSV() }
                            .buttonStyle(SWSecondaryButtonStyle())
                    }
                    Divider().opacity(0.5)
                    Text("Export")
                        .font(SWFont.body)
                    HStack(spacing: SWSpacing.xs) {
                        Button("Noten") { exportCSV(.grades) }
                            .buttonStyle(SWSecondaryButtonStyle())
                        Button("Aufgaben") { exportCSV(.tasks) }
                            .buttonStyle(SWSecondaryButtonStyle())
                        Button("Anwesenheit") { exportCSV(.attendance) }
                            .buttonStyle(SWSecondaryButtonStyle())
                        Spacer()
                    }
                }
            }

            SWCard("Speicherort", symbol: "folder.fill", tint: .indigo) {
                VStack(alignment: .leading, spacing: SWSpacing.sm) {
                    HStack(alignment: .top, spacing: SWSpacing.sm) {
                        Image(systemName: "externaldrive.fill")
                            .foregroundStyle(.secondary)
                            .font(.system(size: 13))
                            .padding(.top, 2)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(store.rootDirectory.path)
                                .font(SWFont.monoSmall)
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                                .lineLimit(2)
                            Text("Daten, Sicherungen, Dokumente und Anhänge liegen ausschließlich hier.")
                                .font(SWFont.caption)
                                .foregroundStyle(.tertiary)
                        }
                        Spacer()
                    }
                    HStack(spacing: SWSpacing.xs) {
                        Button("Im Finder zeigen") {
                            store.ensureDirectories()
                            NSWorkspace.shared.activateFileViewerSelecting([store.rootDirectory])
                        }
                        .buttonStyle(SWSecondaryButtonStyle())
                        Button("Sicherungsordner") {
                            store.ensureDirectories()
                            NSWorkspace.shared.activateFileViewerSelecting([store.backupsDirectory])
                        }
                        .buttonStyle(SWSecondaryButtonStyle())
                        Spacer()
                    }
                }
            }

            SWCard("Beispieldaten & Zurücksetzen", symbol: "exclamationmark.triangle.fill", tint: .red) {
                VStack(alignment: .leading, spacing: SWSpacing.sm) {
                    SettingsFieldRow("Beispieldaten laden", note: "Ersetzt alle Daten durch klar gekennzeichnete Beispieldaten.") {
                        Button("Laden …") { showSampleConfirm = true }
                            .buttonStyle(SWSecondaryButtonStyle())
                    }
                    Divider().opacity(0.5)
                    SettingsFieldRow("Einführung erneut starten", note: "Öffnet beim nächsten Start die Einrichtung.") {
                        Button("Starten") { showOnboardingConfirm = true }
                            .buttonStyle(SWSecondaryButtonStyle())
                    }
                    Divider().opacity(0.5)
                    SettingsFieldRow("Alle Daten löschen", note: "Setzt SCHULWERK auf einen leeren Zustand zurück.") {
                        Button("Zurücksetzen …") { showResetFirst = true }
                            .buttonStyle(.bordered)
                            .tint(.red)
                    }
                }
            }

            if let message {
                Label(message, systemImage: messageIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                    .font(SWFont.caption)
                    .foregroundStyle(messageIsError ? Color.red : Color.green)
            }
        }
        .sheet(item: $csvSummary) { summary in
            SettingsCSVSummaryView(summary: summary)
        }
        .confirmationDialog(
            "JSON-Import ersetzen?",
            isPresented: Binding(
                get: { pendingImportURL != nil },
                set: { if !$0 { pendingImportURL = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Daten ersetzen", role: .destructive) { performJSONImport() }
            Button("Abbrechen", role: .cancel) { pendingImportURL = nil }
        } message: {
            Text("Der aktuelle Datenstand wird vorher automatisch gesichert.")
        }
        .alert("Alle Daten löschen?", isPresented: $showResetFirst) {
            Button("Weiter", role: .destructive) { showResetSecond = true }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Schulprofil, Fächer, Noten, Aufgaben und alle anderen Inhalte werden entfernt. Eine Sicherung des aktuellen Stands wird automatisch angelegt.")
        }
        .alert("Wirklich endgültig löschen?", isPresented: $showResetSecond) {
            Button("Endgültig löschen", role: .destructive) { resetAll() }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Dieser Schritt kann nur über eine Sicherung rückgängig gemacht werden.")
        }
        .confirmationDialog(
            "Beispieldaten laden?",
            isPresented: $showSampleConfirm,
            titleVisibility: .visible
        ) {
            Button("Beispieldaten laden", role: .destructive) { loadSampleData() }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Alle aktuellen Inhalte werden ersetzt. Vorher wird automatisch eine Sicherung angelegt.")
        }
        .alert("Einführung erneut starten?", isPresented: $showOnboardingConfirm) {
            Button("Starten") { restartOnboarding() }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Beim nächsten Start des Hauptfensters öffnet sich die Einrichtung erneut. Deine Daten bleiben erhalten.")
        }
    }

    // MARK: Aktionen

    private func exportJSON() {
        let panel = NSSavePanel()
        panel.title = "SCHULWERK-Daten exportieren"
        panel.nameFieldStringValue = "SCHULWERK-Export-\(DateKit.format(Date(), choice: .iso)).json"
        panel.allowedContentTypes = [.json]
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try store.exportJSON(to: url)
            app.showToast("JSON exportiert", symbol: "square.and.arrow.up")
            setMessage("Export gespeichert: \(url.lastPathComponent)", isError: false)
        } catch {
            setMessage("Export fehlgeschlagen: \(error.localizedDescription)", isError: true)
        }
    }

    private func chooseJSON() {
        let panel = NSOpenPanel()
        panel.title = "SCHULWERK-Sicherung auswählen"
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if importMode == .merge {
            performImport(url)
        } else {
            pendingImportURL = url
        }
    }

    private func performJSONImport() {
        guard let url = pendingImportURL else { return }
        pendingImportURL = nil
        performImport(url)
    }

    private func performImport(_ url: URL) {
        do {
            let raw = try Data(contentsOf: url)
            try store.importJSON(raw, mode: importMode)
            app.showToast("Daten importiert", symbol: "square.and.arrow.down")
            setMessage("Import abgeschlossen: \(url.lastPathComponent)", isError: false)
        } catch {
            setMessage("Import fehlgeschlagen: \(error.localizedDescription)", isError: true)
        }
    }

    private func importGradesCSV() {
        let panel = NSOpenPanel()
        panel.title = "Noten-CSV auswählen"
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.commaSeparatedText, .plainText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let raw = try Data(contentsOf: url)
            let text = String(data: raw, encoding: .utf8)
                ?? String(data: raw, encoding: .isoLatin1)
                ?? ""
            guard !text.isEmpty else {
                setMessage("Die Datei ist leer oder nicht lesbar.", isError: true)
                return
            }
            let result = CSVService.importGrades(text: text, store: store)
            csvSummary = SettingsCSVSummary(result: result, fileName: url.lastPathComponent)
            if result.imported > 0 {
                app.showToast("\(result.imported) Noten importiert", symbol: "tablecells")
            }
        } catch {
            setMessage("CSV-Import fehlgeschlagen: \(error.localizedDescription)", isError: true)
        }
    }

    private enum CSVKind {
        case grades, tasks, attendance
    }

    private func exportCSV(_ kind: CSVKind) {
        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        panel.allowedContentTypes = [.commaSeparatedText]
        switch kind {
        case .grades:
            panel.title = "Noten als CSV exportieren"
            panel.nameFieldStringValue = "SCHULWERK-Noten.csv"
        case .tasks:
            panel.title = "Aufgaben als CSV exportieren"
            panel.nameFieldStringValue = "SCHULWERK-Aufgaben.csv"
        case .attendance:
            panel.title = "Anwesenheit als CSV exportieren"
            panel.nameFieldStringValue = "SCHULWERK-Anwesenheit.csv"
        }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let text: String
            switch kind {
            case .grades: text = try CSVService.exportGrades(store: store)
            case .tasks: text = try CSVService.exportTasks(store: store)
            case .attendance: text = try CSVService.exportAttendance(store: store)
            }
            try text.write(to: url, atomically: true, encoding: .utf8)
            app.showToast("CSV exportiert", symbol: "tablecells")
            setMessage("CSV gespeichert: \(url.lastPathComponent)", isError: false)
        } catch {
            setMessage("CSV-Export fehlgeschlagen: \(error.localizedDescription)", isError: true)
        }
    }

    private func resetAll() {
        let backup = store.createBackup(label: "Vor-Reset")
        store.resetAll()
        app.showToast("Daten zurückgesetzt", symbol: "arrow.counterclockwise")
        setMessage(backup == nil
                   ? "Alle Daten wurden zurückgesetzt."
                   : "Alle Daten wurden zurückgesetzt. Sicherung: \(backup?.lastPathComponent ?? "")",
                   isError: false)
    }

    private func loadSampleData() {
        var sample = SampleData.make(
            student: store.data.student,
            training: store.data.training,
            weekdays: store.schoolWeekdays.isEmpty ? [2, 4] : store.schoolWeekdays,
            subjectSeeds: DefaultCatalog.fisSubjects
        )
        var settings = store.data.settings
        settings.hasCompletedOnboarding = true
        sample.settings = settings
        sample.student = store.data.student
        sample.training = store.data.training
        if sample.student.className.isEmpty {
            sample.student.className = "FISI 1"
        }
        store.data = sample
        store.saveImmediately()
        app.showToast("Beispieldaten geladen", symbol: "sparkles")
        setMessage("Beispieldaten geladen. Alle Inhalte sind als Beispiel gekennzeichnet.", isError: false)
    }

    private func restartOnboarding() {
        store.data.settings.hasCompletedOnboarding = false
        store.saveImmediately()
        app.section = .dashboard
        app.showToast("Einführung wird beim nächsten Öffnen angezeigt", symbol: "sparkles")
    }

    private func setMessage(_ text: String, isError: Bool) {
        message = text
        messageIsError = isError
    }
}

struct SettingsCSVSummary: Identifiable {
    let id = UUID()
    let imported: Int
    let errors: [String]
    let fileName: String

    init(result: CSVImportResult, fileName: String) {
        imported = result.imported
        errors = result.errors
        self.fileName = fileName
    }
}

private struct SettingsCSVSummaryView: View {
    @Environment(\.dismiss) private var dismiss
    let summary: SettingsCSVSummary

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.md) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("CSV-Import")
                        .font(SWFont.sectionTitle)
                    Text(summary.fileName)
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                SWBadge(
                    text: "\(summary.imported) übernommen",
                    tint: summary.imported > 0 ? .green : .secondary,
                    symbol: "checkmark"
                )
            }

            if summary.errors.isEmpty {
                Label("Alle Zeilen wurden erfolgreich importiert.", systemImage: "checkmark.circle.fill")
                    .font(SWFont.body)
                    .foregroundStyle(.green)
                    .padding(.vertical, SWSpacing.sm)
            } else {
                Label("\(summary.errors.count) Zeile(n) konnten nicht übernommen werden.", systemImage: "exclamationmark.triangle.fill")
                    .font(SWFont.bodyStrong)
                    .foregroundStyle(.orange)

                ScrollView {
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(Array(summary.errors.enumerated()), id: \.offset) { _, error in
                            HStack(alignment: .top, spacing: 6) {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 9))
                                    .foregroundStyle(.red)
                                    .padding(.top, 1)
                                Text(error)
                                    .font(SWFont.caption)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 0)
                            }
                        }
                    }
                    .padding(9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.swInset, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
                }
                .frame(maxHeight: 260)
            }

            HStack {
                Spacer()
                Button("Fertig") { dismiss() }
                    .buttonStyle(SWPrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(SWSpacing.lg)
        .frame(width: 520)
        .background(Color.swCanvas)
    }
}

struct SettingsCountTile: View {
    var label: String
    var value: Int
    var symbol: String

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 16)
            VStack(alignment: .leading, spacing: 0) {
                Text("\(value)")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                Text(label)
                    .font(SWFont.tiny)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, SWSpacing.xs)
        .padding(.vertical, 7)
        .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
    }
}

// MARK: - Über

struct SettingsAboutSection: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app

    private var version: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "2"
        return "Version \(short) (\(build))"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.lg) {
            SWCard {
                HStack(alignment: .center, spacing: SWSpacing.md) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color(hex: "#1E2A5A"), Color(hex: "#5B8DEF")],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                        Image(systemName: "graduationcap.fill")
                            .font(.system(size: 26, weight: .medium))
                            .foregroundStyle(.white)
                    }
                    .frame(width: 64, height: 64)
                    .shadow(color: store.accentColor.opacity(0.25), radius: 10, y: 4)

                    VStack(alignment: .leading, spacing: 3) {
                        Text("SCHULWERK")
                            .font(.system(size: 21, weight: .bold))
                            .tracking(1.2)
                        Text("Die Berufsschulzentrale für Fachinformatiker")
                            .font(SWFont.secondary)
                            .foregroundStyle(.secondary)
                        Text(version)
                            .font(SWFont.caption)
                            .foregroundStyle(.tertiary)
                    }
                    Spacer()
                }
            }

            SWCard("Über die App", symbol: "info.circle.fill", tint: .blue) {
                VStack(alignment: .leading, spacing: SWSpacing.sm) {
                    Text("SCHULWERK bündelt Stundenplan, Noten, Prüfungen, Aufgaben, Klassenheft, Lernplaner, Karteikarten, Dokumente und IT-Werkzeuge in einer einzigen nativen macOS-App – vollständig offline.")
                        .font(SWFont.secondary)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Divider().opacity(0.5)
                    aboutFeature("calendar", "Stundenplan, Schulwochen und Ferien")
                    aboutFeature("checklist", "Aufgaben, Hausaufgaben und Prüfungen")
                    aboutFeature("chart.bar.fill", "Noten, Prognosen und Statistiken")
                    aboutFeature("rectangle.on.rectangle.angled", "Karteikarten mit SM-2 und Lernplaner")
                    aboutFeature("books.vertical.fill", "Wissensdatenbank für Systemintegration")
                    aboutFeature("wrench.and.screwdriver.fill", "Subnetting-Rechner und IT-Werkzeuge")
                }
            }

            SWCard("Deine Daten", symbol: "lock.shield.fill", tint: .green) {
                VStack(alignment: .leading, spacing: SWSpacing.sm) {
                    Text("Alle Inhalte werden lokal als JSON-Datei gespeichert. Es gibt keine Cloud-Anbindung, keine Konten und keine externen APIs. Sicherungen kannst du jederzeit selbst erstellen.")
                        .font(SWFont.secondary)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: SWSpacing.xs) {
                        Button("App-Ordner öffnen") {
                            store.ensureDirectories()
                            NSWorkspace.shared.activateFileViewerSelecting([store.rootDirectory])
                        }
                        .buttonStyle(SWSecondaryButtonStyle())
                        Button("Sicherungsordner öffnen") {
                            store.ensureDirectories()
                            NSWorkspace.shared.activateFileViewerSelecting([store.backupsDirectory])
                        }
                        .buttonStyle(SWSecondaryButtonStyle())
                        Spacer()
                    }
                    Text(store.rootDirectory.path)
                        .font(SWFont.monoSmall)
                        .foregroundStyle(.tertiary)
                        .textSelection(.enabled)
                        .lineLimit(2)
                }
            }

            SWCard("Tastenkürzel", symbol: "keyboard.fill", tint: .purple) {
                VStack(spacing: 6) {
                    shortcut("⌘K", "Globale Suche")
                    shortcut("⌥⌘N", "Schnelleingabe")
                    shortcut("⌘N", "Neue Aufgabe")
                    shortcut("⇧⌘B", "Sicherung erstellen")
                    shortcut("⌘,", "Einstellungen")
                }
            }

            HStack {
                Text("© 2026 SCHULWERK · Entwickelt für den Berufsschulalltag")
                    .font(SWFont.tiny)
                    .foregroundStyle(.tertiary)
                Spacer()
            }
        }
    }

    private func aboutFeature(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 15)
            Text(text)
                .font(SWFont.caption)
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
    }

    private func shortcut(_ keys: String, _ label: String) -> some View {
        HStack {
            Text(label)
                .font(SWFont.body)
            Spacer()
            Text(keys)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(Color.swStroke, lineWidth: 1))
        }
    }
}
