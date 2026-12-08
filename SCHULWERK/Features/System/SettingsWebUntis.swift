import SwiftUI

// MARK: - Integrationen

struct SettingsIntegrationsSection: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app
    @Environment(WebUntisCoordinator.self) private var webUntis

    @State private var password = ""
    @State private var schoolQuery = ""
    @State private var showSchoolResults = false
    @State private var confirmDisconnect = false
    @State private var confirmRemoveData = false

    private var state: WebUntisState { webUntis.state }

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.lg) {
            connectionCard

            if webUntis.showsConnectionDetails {
                syncOptionsCard
                automationCard
                statusCard
                dataCard
            }

            SettingsExplanation(
                symbol: "lock.shield.fill",
                text: "Das Passwort liegt ausschließlich im macOS-Schlüsselbund und wird weder in SCHULWERK-Dateien noch in Sicherungen geschrieben. Die Verbindung nutzt HTTPS und die offizielle WebUntis-JSON-RPC-Schnittstelle. Ohne Internet bleiben alle bereits synchronisierten Daten verfügbar.",
                tint: .green
            )

            SettingsExplanation(
                symbol: "info.circle.fill",
                text: "WebUntis gibt den offiziellen Vertretungsplan nicht für jedes Konto frei. Ist er gesperrt, übernimmt SCHULWERK Ausfälle und Vertretungstexte aus dem Stundenplan. Die mobile WebUntis-App nutzt eine separate, nicht dokumentierte Schnittstelle – SCHULWERK verwendet sie bewusst nicht.",
                tint: .orange
            )
        }
        .onAppear { webUntis.refreshStoredPasswordState() }
        .confirmationDialog("WebUntis-Verbindung trennen?", isPresented: $confirmDisconnect) {
            Button("Verbindung trennen", role: .destructive) {
                webUntis.disconnect()
                password = ""
                app.showToast("WebUntis getrennt", symbol: "link.badge.minus")
            }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Das Passwort wird aus dem Schlüsselbund gelöscht. Bereits synchronisierte Stunden bleiben lokal erhalten.")
        }
        .confirmationDialog("Synchronisierte WebUntis-Daten entfernen?", isPresented: $confirmRemoveData) {
            Button("Daten entfernen", role: .destructive) {
                webUntis.removeSyncedData()
                app.showToast("WebUntis-Daten entfernt", symbol: "trash")
            }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Entfernt nur aus WebUntis importierte Stunden und Vertretungen. Manuelle Einträge, Noten und alle anderen Bereiche bleiben unverändert.")
        }
    }

    // MARK: - Verbindung

    private var connectionCard: some View {
        SWCard("WebUntis", symbol: "arrow.triangle.2.circlepath", tint: .indigo) {
            VStack(alignment: .leading, spacing: SWSpacing.md) {
                HStack(alignment: .top, spacing: SWSpacing.sm) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.indigo.opacity(0.12))
                        Image(systemName: "building.2.crop.circle.fill")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(.indigo)
                    }
                    .frame(width: 44, height: 44)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(state.schoolDisplayName.isEmpty ? (state.school.isEmpty ? "WebUntis" : state.school) : state.schoolDisplayName)
                            .font(SWFont.bodyStrong)
                        Text(webUntis.isConnected
                             ? "\(state.school) · \(state.serverHost) · \(state.personRoleLabel)"
                             : "Stundenplan und Vertretungen automatisch synchronisieren")
                            .font(SWFont.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: SWSpacing.sm)
                    statusBadge
                }

                if webUntis.showsConnectionDetails {
                    connectedDetails
                } else {
                    connectionForm
                }
            }
        }
    }

    /// „Verbunden“ nur bei tatsächlich funktionierender Verbindung. Ein
    /// fehlgeschlagener Lauf hat immer Vorrang vor dem grünen Badge.
    private var statusBadge: some View {
        let badge = state.badge(isSyncing: webUntis.isSyncing)
        switch badge {
        case .syncing:
            return SWBadge(text: badge.title, tint: .indigo, symbol: "arrow.triangle.2.circlepath")
        case .failed:
            return SWBadge(text: badge.title, tint: .red, symbol: "exclamationmark.triangle.fill")
        case .connected:
            return SWBadge(text: badge.title, tint: .green, symbol: "checkmark.circle.fill")
        case .disconnected:
            return SWBadge(text: badge.title, tint: .secondary, symbol: "circle.dashed")
        }
    }

    private var connectedDetails: some View {
        VStack(alignment: .leading, spacing: SWSpacing.sm) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: SWSpacing.xs)], alignment: .leading, spacing: SWSpacing.xs) {
                integrationTile("Schule", state.school, symbol: "building.columns")
                integrationTile("Server", state.serverHost, symbol: "server.rack")
                integrationTile("Benutzer", state.username, symbol: "person.crop.circle")
                integrationTile("Rolle", state.personRoleLabel, symbol: "person.text.rectangle")
                integrationTile("Letzte Synchronisation", lastSyncLabel, symbol: "clock.arrow.circlepath")
                integrationTile("Nächste Synchronisation", nextSyncLabel, symbol: "clock.badge.checkmark")
            }

            connectionDiagnostics

            if let error = state.lastError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(SWFont.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
            }

            if let notes = state.permissionNotes ?? state.permissionNote.map({ [$0] }), !notes.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(Array(notes.enumerated()), id: \.offset) { _, note in
                        Label(note, systemImage: "lock.slash.fill")
                            .font(SWFont.caption)
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            if let warnings = state.syncWarnings, !warnings.isEmpty, state.lastError == nil {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(Array(warnings.enumerated()), id: \.offset) { _, warning in
                        Label(warning, systemImage: "info.circle.fill")
                            .font(SWFont.tiny)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            HStack(spacing: SWSpacing.xs) {
                Button {
                    Task {
                        let success = await webUntis.syncNow(manual: true)
                        if success {
                            app.showToast("WebUntis synchronisiert", symbol: "arrow.triangle.2.circlepath")
                        } else if webUntis.lastActionFailed {
                            app.showToast("Synchronisation fehlgeschlagen", symbol: "exclamationmark.triangle.fill")
                        }
                    }
                } label: {
                    Label(webUntis.isSyncing ? "Synchronisiert …" : "Jetzt synchronisieren", systemImage: "arrow.triangle.2.circlepath")
                }
                .buttonStyle(SWPrimaryButtonStyle(tint: .indigo))
                .disabled(webUntis.isSyncing)

                Button("Verbindung testen") {
                    Task {
                        let ok = await webUntis.testConnection(password: password)
                        app.showToast(
                            ok ? "Verbindung erfolgreich" : "Verbindung fehlgeschlagen",
                            symbol: ok ? "checkmark.circle.fill" : "xmark.circle.fill"
                        )
                    }
                }
                .buttonStyle(SWSecondaryButtonStyle())
                .disabled(webUntis.isTesting)

                Button("Trennen") { confirmDisconnect = true }
                    .buttonStyle(SWSecondaryButtonStyle())

                Spacer()
            }

            if let info = webUntis.testInfo {
                testResult(info)
            } else if let error = webUntis.testError {
                Label(error, systemImage: "xmark.octagon.fill")
                    .font(SWFont.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var connectionForm: some View {
        VStack(alignment: .leading, spacing: SWSpacing.sm) {
            schoolSearch

            Divider().opacity(0.5)

            SettingsFieldRow("Schule", note: "Loginname der Schule in WebUntis (z. B. „mese“).") {
                TextField("Loginname", text: binding(\.school))
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { webUntis.refreshStoredPasswordState() }
            }
            Divider().opacity(0.5)
            SettingsFieldRow("Server oder Schul-URL", note: "z. B. mese.webuntis.com – HTTPS wird erzwungen.") {
                TextField("mese.webuntis.com", text: binding(\.server))
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { webUntis.refreshStoredPasswordState() }
            }
            Divider().opacity(0.5)
            SettingsFieldRow("Benutzername", note: "Dein WebUntis-Benutzername.") {
                TextField("Benutzername", text: binding(\.username))
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { webUntis.refreshStoredPasswordState() }
            }
            Divider().opacity(0.5)
            SettingsFieldRow("Passwort", note: "Wird sicher im macOS-Schlüsselbund gespeichert.") {
                SecureField(webUntis.hasStoredPassword ? "Im Schlüsselbund gespeichert" : "Passwort", text: $password)
                    .textFieldStyle(.roundedBorder)
            }

            if webUntis.hasStoredPassword {
                HStack(spacing: 5) {
                    Image(systemName: "key.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(.green)
                    Text("Ein Passwort ist für diese Zugangsdaten bereits im Schlüsselbund gespeichert.")
                        .font(SWFont.tiny)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Entfernen") {
                        webUntis.removeStoredPassword()
                        app.showToast("Passwort entfernt", symbol: "key.slash")
                    }
                    .buttonStyle(.link)
                    .font(SWFont.caption)
                }
            }

            HStack(spacing: SWSpacing.xs) {
                Button {
                    Task {
                        let ok = await webUntis.testConnection(password: password)
                        app.showToast(
                            ok ? "Verbindung erfolgreich" : "Verbindung fehlgeschlagen",
                            symbol: ok ? "checkmark.circle.fill" : "xmark.circle.fill"
                        )
                    }
                } label: {
                    Label(webUntis.isTesting ? "Prüft …" : "Verbindung testen", systemImage: "checkmark.shield")
                }
                .buttonStyle(SWSecondaryButtonStyle())
                .disabled(!canSubmit || webUntis.isTesting || webUntis.isSyncing)

                Button {
                    Task {
                        let ok = await webUntis.connect(password: password)
                        if ok {
                            password = ""
                            app.showToast("WebUntis verbunden", symbol: "link.circle.fill")
                        } else {
                            app.showToast("Verbindung fehlgeschlagen", symbol: "xmark.circle.fill")
                        }
                    }
                } label: {
                    Label(webUntis.isSyncing ? "Verbinde …" : "Verbinden", systemImage: "link")
                }
                .buttonStyle(SWPrimaryButtonStyle(tint: .indigo))
                .disabled(!canSubmit || webUntis.isSyncing || webUntis.isTesting)

                Spacer()
            }

            if let error = webUntis.testError {
                Label(error, systemImage: "xmark.octagon.fill")
                    .font(SWFont.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            } else if let info = webUntis.testInfo {
                testResult(info)
            } else if let error = state.lastError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(SWFont.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var schoolSearch: some View {
        VStack(alignment: .leading, spacing: SWSpacing.xs) {
            Text("Schule finden")
                .font(SWFont.bodyStrong)
            Text("Schulname eingeben und die passende Instanz übernehmen – Server und Loginname werden automatisch gefüllt.")
                .font(SWFont.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: SWSpacing.xs) {
                TextField("z. B. Berufsschule Mitte", text: $schoolQuery)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { searchSchools() }
                Button {
                    searchSchools()
                } label: {
                    Label(webUntis.isSearchingSchools ? "Sucht …" : "Suchen", systemImage: "magnifyingglass")
                }
                .buttonStyle(SWSecondaryButtonStyle())
                .disabled(schoolQuery.trimmingCharacters(in: .whitespaces).count < 2 || webUntis.isSearchingSchools)

                if !webUntis.schoolSearchResults.isEmpty {
                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) { showSchoolResults.toggle() }
                    } label: {
                        Image(systemName: showSchoolResults ? "chevron.up" : "chevron.down")
                    }
                    .buttonStyle(.borderless)
                    .help(showSchoolResults ? "Treffer ausblenden" : "Treffer anzeigen")
                }
            }

            if let error = webUntis.schoolSearchError {
                Text(error)
                    .font(SWFont.tiny)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if showSchoolResults {
                VStack(spacing: 0) {
                    ForEach(webUntis.schoolSearchResults.prefix(8)) { hit in
                        Button {
                            webUntis.apply(hit)
                            showSchoolResults = false
                            app.showToast("Schule übernommen", symbol: "building.columns.fill")
                        } label: {
                            HStack(spacing: SWSpacing.xs) {
                                Image(systemName: "building.columns.fill")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.indigo)
                                    .frame(width: 16)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(hit.name)
                                        .font(SWFont.body)
                                        .lineLimit(1)
                                    Text([hit.address, hit.server, hit.schoolType].filter { !$0.isEmpty }.joined(separator: " · "))
                                        .font(SWFont.tiny)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Image(systemName: "arrow.down.left.circle")
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, SWSpacing.sm)
                            .padding(.vertical, 6)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        if hit.id != webUntis.schoolSearchResults.prefix(8).last?.id {
                            Divider().opacity(0.4)
                        }
                    }
                }
                .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous).strokeBorder(Color.swStroke))
            }
        }
    }

    // MARK: - Automatik

    private var syncOptionsCard: some View {
        SWCard("Synchronisationsbereiche", symbol: "square.stack.3d.up.fill", tint: .indigo) {
            VStack(spacing: SWSpacing.sm) {
                SettingsFieldRow("Stundenplan", note: "Regelstunden, Blockunterricht und tagesaktuelle Vertretungen.") {
                    Toggle("", isOn: boolBinding(\.syncTimetableEnabled, set: { state, value in state.timetableSyncSetting = value }))
                        .labelsHidden()
                        .toggleStyle(.switch)
                }
                Divider().opacity(0.5)
                SettingsFieldRow("Vertretungsplan", note: "Offizielle Meldungen, sofern der Zugang sie freigibt. Sonst werden Ausfälle aus dem Stundenplan abgeleitet.") {
                    Toggle("", isOn: boolBinding(\.syncSubstitutionsEnabled, set: { state, value in state.substitutionsSyncSetting = value }))
                        .labelsHidden()
                        .toggleStyle(.switch)
                }
                Divider().opacity(0.5)
                SettingsFieldRow("Prüfungen", note: "Benötigt das WebUntis-Recht „Prüfungen lesen“. Nicht freigegebene Prüfungen bleiben unverändert.") {
                    Toggle("", isOn: boolBinding(\.syncExamsEnabled, set: { state, value in state.examsSyncSetting = value }))
                        .labelsHidden()
                        .toggleStyle(.switch)
                }
                Divider().opacity(0.5)
                SettingsFieldRow("Abwesenheiten", note: "Optional und ausschließlich lesend. Benötigt das Recht „Schülerabwesenheiten“.") {
                    Toggle("", isOn: boolBinding(\.syncAbsencesEnabled, set: { state, value in state.absencesSyncSetting = value }))
                        .labelsHidden()
                        .toggleStyle(.switch)
                }

                Label("Nicht verfügbare Bereiche werden übersprungen und im Status ausgewiesen; vorhandene lokale Daten bleiben erhalten.", systemImage: "info.circle.fill")
                    .font(SWFont.tiny)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var automationCard: some View {
        SWCard("Automatische Synchronisation", symbol: "clock.arrow.circlepath", tint: .teal) {
            VStack(spacing: SWSpacing.sm) {
                SettingsFieldRow("Beim App-Start synchronisieren", note: "SCHULWERK gleicht die Daten direkt nach dem Öffnen ab.") {
                    Toggle("", isOn: binding(\.syncOnLaunch))
                        .labelsHidden()
                        .toggleStyle(.switch)
                }
                Divider().opacity(0.5)
                SettingsFieldRow("Im Hintergrund synchronisieren", note: "Läuft, solange SCHULWERK geöffnet ist – macOS hält die App nicht dauerhaft im Hintergrund.") {
                    Toggle("", isOn: binding(\.autoSyncEnabled))
                        .labelsHidden()
                        .toggleStyle(.switch)
                }
                Divider().opacity(0.5)
                SettingsFieldRow("Intervall", note: "WebUntis wird nicht unnötig belastet; mindestens 5 Minuten.") {
                    Picker("Intervall", selection: binding(\.syncIntervalMinutes)) {
                        ForEach([5, 10, 15, 30, 60, 120], id: \.self) { minutes in
                            Text("\(minutes) Minuten").tag(minutes)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 150)
                }
                Divider().opacity(0.5)
                SettingsFieldRow("Status", note: "Letzte und nächste Synchronisation.") {
                    HStack(spacing: SWSpacing.xs) {
                        SWBadge(
                            text: webUntis.isBackgroundLoopRunning ? "Aktiv" : "Inaktiv",
                            tint: webUntis.isBackgroundLoopRunning ? .green : .secondary,
                            symbol: "circle.fill"
                        )
                        Text("\(lastSyncLabel) → \(nextSyncLabel)")
                            .font(SWFont.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    // MARK: - Status

    private var statusCard: some View {
        SWCard("Synchronisationsstatus", symbol: "arrow.triangle.2.circlepath", tint: .blue) {
            VStack(alignment: .leading, spacing: SWSpacing.sm) {
                if let summary = state.lastSummary {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: SWSpacing.xs)], spacing: SWSpacing.xs) {
                        integrationMetric("Stunden", "\(summary.lessonsImported)", symbol: "tablecells")
                        integrationMetric("Änderungen", "\(summary.changesFound)", symbol: "arrow.triangle.swap")
                        integrationMetric("Neu", "\(summary.newChanges)", symbol: "sparkles")
                        integrationMetric("Prüfungen", "\(summary.examsImported ?? 0)", symbol: "doc.text")
                        integrationMetric("Abwesenheiten", "\(summary.absencesImported ?? 0)", symbol: "person.badge.clock")
                        integrationMetric("Dauer", String(format: "%.1f s", summary.durationSeconds), symbol: "timer")
                    }
                    Text("Quelle der Vertretungen: \(summary.changesSource.title) · übersprungen wegen manueller Stunde: \(summary.lessonsSkippedAsDuplicates)")
                        .font(SWFont.tiny)
                        .foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("Noch keine Synchronisation abgeschlossen.")
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                }

                if state.changesSource == .timetable {
                    Label("Der offizielle Vertretungsplan ist nicht freigegeben. Ausfälle werden aus dem Stundenplan abgeleitet.", systemImage: "info.circle.fill")
                        .font(SWFont.caption)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if !state.syncHistory.isEmpty {
                    Divider().opacity(0.5)
                    Text("Verlauf")
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                    VStack(spacing: 0) {
                        ForEach(state.syncHistory.prefix(6)) { entry in
                            HStack(spacing: SWSpacing.xs) {
                                Image(systemName: entry.isSuccess ? "checkmark.circle.fill" : "xmark.octagon.fill")
                                    .font(.system(size: 10))
                                    .foregroundStyle(entry.isSuccess ? Color.green : Color.red)
                                    .frame(width: 14)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(entry.message)
                                        .font(SWFont.caption)
                                        .lineLimit(2)
                                    Text(syncStamp(entry.date))
                                        .font(SWFont.tiny)
                                        .foregroundStyle(.tertiary)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.vertical, 4)
                            if entry.id != state.syncHistory.prefix(6).last?.id {
                                Divider().opacity(0.35)
                            }
                        }
                    }
                }
            }
        }
    }

    private var dataCard: some View {
        SWCard("Synchronisierte Daten", symbol: "externaldrive.badge.arrow.triangle.2.circlepath", tint: .purple) {
            VStack(alignment: .leading, spacing: SWSpacing.sm) {
                HStack(spacing: SWSpacing.lg) {
                    labeledCount("Importierte Stunden", store.webUntisImportedLessonCount, symbol: "tablecells")
                    labeledCount("Vertretungen", state.changes.count, symbol: "arrow.triangle.swap")
                    labeledCount("Prüfungen", store.data.exams.filter { $0.isExternal }.count, symbol: "doc.text")
                    labeledCount("Abwesenheiten", store.data.attendance.filter { $0.isExternal }.count, symbol: "person.badge.clock")
                    labeledCount("Fächer aus WebUntis", store.data.subjects.filter { $0.externalID != nil }.count, symbol: "book.closed")
                    Spacer()
                }
                Text("Importierte Einträge sind als WebUntis gekennzeichnet. Manuelle Stunden werden bei der Synchronisation weder gelöscht noch überschrieben.")
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Synchronisierte Daten entfernen") { confirmRemoveData = true }
                        .buttonStyle(SWSecondaryButtonStyle())
                    Spacer()
                    Text("Lokal verfügbar, auch offline")
                        .font(SWFont.tiny)
                        .foregroundStyle(.tertiary)
                }
            }
        }
    }

    // MARK: - Bausteine

    /// Trennt bewusst: Zugangsdaten, Anmeldung, Sitzung, letzter Sync und
    /// Bereichsberechtigungen. Ein gesperrter Vertretungsplan kann so nicht als
    /// abgelaufene Sitzung erscheinen (und umgekehrt).
    private var connectionDiagnostics: some View {
        let permissionNotes = state.permissionNotes ?? state.permissionNote.map { [$0] } ?? []
        return VStack(alignment: .leading, spacing: 3) {
            diagnosticRow(
                symbol: state.hasStoredCredentials ? "key.fill" : "key.slash",
                tint: state.hasStoredCredentials ? .green : .orange,
                text: state.hasStoredCredentials ? "Zugangsdaten hinterlegt" : "Keine Zugangsdaten hinterlegt"
            )
            diagnosticRow(
                symbol: state.authenticatedAt == nil ? "person.crop.circle.badge.questionmark" : "person.badge.key.fill",
                tint: state.authenticatedAt == nil ? .secondary : .green,
                text: state.authenticatedAt.map { "Anmeldung erfolgreich · \(syncStamp($0))" } ?? "Noch keine erfolgreiche Anmeldung"
            )
            diagnosticRow(
                symbol: state.isConnected ? "checkmark.shield.fill" : "shield.slash.fill",
                tint: state.isConnected ? .green : .orange,
                text: state.isConnected ? "Sitzung aktiv (wird bei jedem Lauf erneuert)" : "Sitzung nicht aktiv"
            )
            diagnosticRow(
                symbol: state.lastError == nil ? "clock.badge.checkmark" : "clock.badge.exclamationmark",
                tint: state.lastError == nil ? .green : .red,
                text: lastRunLabel
            )
            diagnosticRow(
                symbol: permissionNotes.isEmpty ? "checkmark.seal.fill" : "lock.slash.fill",
                tint: permissionNotes.isEmpty ? .green : .orange,
                text: permissionNotes.isEmpty ? "Berechtigungen: keine Einschränkungen gemeldet" : "Berechtigungen: eingeschränkt"
            )
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.swInset, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
    }

    private var lastRunLabel: String {
        if let errorAt = state.lastErrorAt {
            return "Letzte Synchronisation fehlgeschlagen · \(syncStamp(errorAt))"
        }
        if let success = state.lastSuccessfulSyncAt {
            return "Letzte Synchronisation erfolgreich · \(syncStamp(success))"
        }
        return "Noch keine Synchronisation"
    }

    private func diagnosticRow(symbol: String, tint: Color, text: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 14)
            Text(text)
                .font(SWFont.tiny)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    private func binding<T>(_ keyPath: WritableKeyPath<WebUntisState, T>) -> Binding<T> {
        Binding(
            get: { webUntis.state[keyPath: keyPath] },
            set: { newValue in webUntis.updateState { $0[keyPath: keyPath] = newValue } }
        )
    }

    private func boolBinding(
        _ get: KeyPath<WebUntisState, Bool>,
        set: @escaping (inout WebUntisState, Bool) -> Void
    ) -> Binding<Bool> {
        Binding(
            get: { webUntis.state[keyPath: get] },
            set: { value in webUntis.updateState { set(&$0, value) } }
        )
    }

    private var canSubmit: Bool {
        state.isConfigured && (!password.isEmpty || webUntis.hasStoredPassword)
    }

    private var lastSyncLabel: String {
        guard let date = state.lastSuccessfulSyncAt ?? state.lastSyncAt else { return "Noch nie" }
        return syncStamp(date)
    }

    private var nextSyncLabel: String {
        guard state.autoSyncEnabled, let date = state.nextSyncAt else { return "Manuell" }
        if date <= Date() { return "Bei nächster Gelegenheit" }
        return syncStamp(date)
    }

    private func syncStamp(_ date: Date) -> String {
        let day: String
        if DateKit.isToday(date) {
            day = "Heute"
        } else if DateKit.isSameDay(date, DateKit.adding(days: 1, to: Date())) {
            day = "Morgen"
        } else {
            day = DateKit.format(date, choice: store.data.settings.dateFormat)
        }
        return "\(day), \(DateKit.time(DateKit.minutesOfDay(date)))"
    }

    private func integrationTile(_ label: String, _ value: String, symbol: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 14)
            VStack(alignment: .leading, spacing: 1) {
                Text(label)
                    .font(SWFont.tiny)
                    .foregroundStyle(.tertiary)
                Text(value.isEmpty ? "–" : value)
                    .font(SWFont.caption)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(Color.swInset, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
    }

    private func integrationMetric(_ label: String, _ value: String, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                Text(label)
                    .font(SWFont.tiny)
                    .foregroundStyle(.secondary)
            }
            Text(value)
                .font(SWFont.number)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.swInset, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
    }

    private func labeledCount(_ label: String, _ value: Int, symbol: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 0) {
                Text("\(value)")
                    .font(SWFont.number)
                Text(label)
                    .font(SWFont.tiny)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func testResult(_ info: WebUntisConnectionInfo) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Label("Anmeldung erfolgreich", systemImage: "checkmark.seal.fill")
                .font(SWFont.caption)
                .foregroundStyle(.green)
            Text("\(info.schoolDisplayName.isEmpty ? info.school : info.schoolDisplayName) · \(info.server) · \(info.personRole)")
                .font(SWFont.tiny)
                .foregroundStyle(.secondary)
            if let count = info.lessonsToday {
                Text("\(count) \(count == 1 ? "Stunde" : "Stunden") heute abrufbar")
                    .font(SWFont.tiny)
                    .foregroundStyle(.secondary)
            }
            if let warning = info.warning {
                Text(warning)
                    .font(SWFont.tiny)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.green.opacity(0.07), in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
    }

    private func searchSchools() {
        showSchoolResults = true
        Task { await webUntis.searchSchools(schoolQuery) }
    }
}
