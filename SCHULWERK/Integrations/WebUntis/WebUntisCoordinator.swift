import Foundation
import Observation

typealias WebUntisAPIFactory = @MainActor (WebUntisCredentials) throws -> any WebUntisAPI

/// Verbindet die WebUntis-Integration mit dem Store: Anmeldung, sichere
/// Passwortablage, manuelle und automatische Synchronisation.
@Observable
@MainActor
final class WebUntisCoordinator {
    private let store: SchoolStore
    private let secrets: any SecretStoring
    private let apiFactory: WebUntisAPIFactory

    private(set) var isSyncing = false
    /// Startzeit des laufenden Laufs – damit der Ladeindikator nicht durch
    /// einen festhängenden Status dauerhaft sichtbar bleibt.
    private(set) var syncStartedAt: Date?
    private(set) var isTesting = false
    private(set) var isSearchingSchools = false
    private(set) var hasStoredPassword = false
    private(set) var isBackgroundLoopRunning = false
    private(set) var lastActionMessage: String?
    private(set) var lastActionFailed = false
    private(set) var testInfo: WebUntisConnectionInfo?
    private(set) var testError: String?

    var schoolSearchResults: [WebUntisSchoolHit] = []
    var schoolSearchError: String?

    @ObservationIgnored private var api: (any WebUntisAPI)?
    @ObservationIgnored private var activeCredentials: WebUntisCredentials?
    @ObservationIgnored private var loopTask: Task<Void, Never>?
    @ObservationIgnored private var lastManualAttemptAt: Date?
    @ObservationIgnored private var lastTickAt: Date?

    init(
        store: SchoolStore,
        secrets: any SecretStoring = KeychainSecretStore(),
        apiFactory: @escaping WebUntisAPIFactory = { try WebUntisClient(credentials: $0) }
    ) {
        self.store = store
        self.secrets = secrets
        self.apiFactory = apiFactory
        refreshStoredPasswordState()
    }

    // MARK: - Zustand

    var state: WebUntisState { store.data.webUntis ?? WebUntisState() }

    var isConnected: Bool { state.isConnected && state.isConfigured }

    /// Zugangsdaten sind vollständig eingetragen – unabhängig davon, ob die
    /// letzte Anmeldung geklappt hat.
    var hasCredentials: Bool { state.isConfigured }

    /// Solange Zugangsdaten hinterlegt sind, bleiben die Verbindungsdetails
    /// sichtbar – auch nach einem fehlgeschlagenen Lauf.
    var showsConnectionDetails: Bool { state.hasStoredCredentials || isConnected }

    func updateState(_ mutate: (inout WebUntisState) -> Void) {
        var current = store.data.webUntis ?? WebUntisState()
        mutate(&current)
        store.update { $0.webUntis = current }
    }

    private var currentSecretKey: String {
        WebUntisCredentials(server: state.server, school: state.school, username: state.username, password: "").secretKey
    }

    /// Für die laufende Verbindung gilt der beim Verbinden gespeicherte
    /// Schlüssel – auch wenn Formularfelder danach verändert werden.
    private var connectionSecretKey: String {
        state.credentialKey ?? currentSecretKey
    }

    /// Automatische Läufe nur, wenn wirklich Zugangsdaten hinterlegt sind.
    /// Sonst würde die App bei fehlendem Schlüsselbund-Eintrag endlos
    /// fehlschlagen, statt den Nutzer einmalig zum Verbinden aufzufordern.
    private var canSyncAutomatically: Bool {
        state.isConfigured && (state.credentialKey != nil || state.isConnected)
    }

    func refreshStoredPasswordState() {
        // Ohne eingerichtete Verbindung gibt es nichts nachzuschlagen – und
        // ohne diesen Guard würde der Schlüsselbund beim Start unnötig
        // abgefragt (und könnte einen Systemdialog auslösen).
        guard state.isConfigured else {
            hasStoredPassword = false
            return
        }
        let key = connectionSecretKey
        let secrets = self.secrets
        // Der Schlüsselbund kann bei gesperrtem Bildschirm blockieren. Die
        // Abfrage darf deshalb niemals den App-Start oder die Oberfläche
        // anhalten.
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let stored = secrets.secret(for: key) != nil
            DispatchQueue.main.async {
                self?.hasStoredPassword = stored
            }
        }
    }

    // MARK: - Lebenszyklus

    /// Startet die Hintergrundsynchronisation. Sie läuft, solange SCHULWERK
    /// geöffnet ist – macOS beendet die App nicht im Hintergrund weiter.
    func start() {
        guard loopTask == nil else { return }
        refreshStoredPasswordState()
        isBackgroundLoopRunning = true
        loopTask = Task { [weak self] in
            guard let self else { return }
            if self.canSyncAutomatically, self.state.syncOnLaunch {
                _ = await self.syncNow(manual: false)
            }
            // Bewusst ruhiger als die reine Anzeigeaktualisierung: Ein Lauf
            // alle paar Minuten genügt für den Stundenplan. Häufigere Läufe
            // ließen den Ladeindikator fast permanent sichtbar werden.
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 300_000_000_000)
                guard !Task.isCancelled else { break }
                await self.tick()
            }
        }
    }

    func stop() {
        loopTask?.cancel()
        loopTask = nil
        isBackgroundLoopRunning = false
    }

    func appDidBecomeActive() {
        guard canSyncAutomatically, state.autoSyncEnabled else { return }
        defer { lastTickAt = Date() }
        if let lastTickAt, Date().timeIntervalSince(lastTickAt) < 60 { return }
        if let next = state.nextSyncAt, next > Date() { return }
        Task { _ = await syncNow(manual: false) }
    }

    private func tick() async {
        guard canSyncAutomatically, state.autoSyncEnabled, !isSyncing else { return }
        if let last = state.lastSyncAt, Date().timeIntervalSince(last) < 60 { return }
        if let next = state.nextSyncAt, next > Date() { return }
        _ = await syncNow(manual: false)
    }

    // MARK: - Schulsuche

    func searchSchools(_ query: String) async {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard term.count >= 2 else {
            schoolSearchResults = []
            schoolSearchError = "Bitte mindestens zwei Zeichen eingeben."
            return
        }
        isSearchingSchools = true
        schoolSearchError = nil
        defer { isSearchingSchools = false }
        do {
            schoolSearchResults = try await WebUntisDiscovery.search(term)
            if schoolSearchResults.isEmpty {
                schoolSearchError = "Keine Schule gefunden. Server und Loginname können auch manuell eingetragen werden."
            }
        } catch let error as WebUntisError {
            schoolSearchError = error.errorDescription
        } catch {
            schoolSearchError = error.localizedDescription
        }
    }

    func apply(_ hit: WebUntisSchoolHit) {
        updateState { state in
            state.server = hit.serverURL
            state.school = hit.loginName
            state.schoolDisplayName = hit.name
        }
        refreshStoredPasswordState()
    }

    // MARK: - Verbindung

    /// Prüft die Zugangsdaten, ohne sie zu speichern. Zusätzlich wird ein
    /// kleiner Stundenplanabruf ausgeführt, damit auch die Berechtigungen
    /// geprüft werden.
    @discardableResult
    func testConnection(password: String) async -> Bool {
        isTesting = true
        testInfo = nil
        testError = nil
        defer { isTesting = false }

        do {
            let credentials = try await makeCredentials(password: password)
            let client = try apiFactory(credentials)
            let session = try await client.authenticate()

            var info = WebUntisConnectionInfo(
                server: credentials.normalizedServer,
                school: credentials.school,
                schoolDisplayName: state.schoolDisplayName,
                personRole: roleLabel(for: session.personType),
                personID: session.personID,
                classID: session.classID,
                lessonsToday: nil,
                warning: nil
            )

            if let element = WebUntisSyncEngine.timetableElement(for: session) {
                let today = Date()
                do {
                    let periods = try await client.timetable(
                        elementID: element.id,
                        elementType: element.type,
                        start: today,
                        end: today
                    )
                    info.lessonsToday = periods.count
                } catch let error as WebUntisError {
                    info.warning = "Anmeldung erfolgreich, Stundenplan aber nicht abrufbar: \(error.errorDescription ?? "")"
                }
            } else {
                info.warning = "Die Anmeldung funktioniert, dem Konto ist aber keine Klasse zugeordnet."
            }

            await client.logout()
            testInfo = info
            return true
        } catch let error as WebUntisError {
            testError = error.errorDescription
            return false
        } catch {
            testError = error.localizedDescription
            return false
        }
    }

    /// Speichert das Passwort im Schlüsselbund und synchronisiert anschließend.
    @discardableResult
    func connect(password: String) async -> Bool {
        guard !isSyncing else { return false }
        do {
            var credentials = try await makeCredentials(password: password)
            guard let normalized = WebUntisServer.normalizedBaseURL(from: credentials.server) else {
                throw WebUntisError.invalidServer
            }
            credentials.server = normalized.absoluteString
            credentials.school = credentials.school.trimmingCharacters(in: .whitespacesAndNewlines)
            credentials.username = credentials.username.trimmingCharacters(in: .whitespacesAndNewlines)

            updateState { state in
                state.server = credentials.server
                state.school = credentials.school
                state.username = credentials.username
                state.status = .syncing
                state.lastError = nil
                state.lastErrorAt = nil
            }

            let client = try apiFactory(credentials)
            let session: WebUntisSession
            do {
                session = try await client.authenticate()
            } catch {
                await client.logout()
                throw error
            }
            await client.logout()

            do {
                try await storeSecret(credentials.password, for: credentials.secretKey)
            } catch {
                throw WebUntisError.server(error.localizedDescription)
            }

            hasStoredPassword = true
            activeCredentials = credentials
            api = client
            updateState { state in
                state.isConnected = true
                state.credentialKey = credentials.secretKey
                state.personID = session.personID
                state.personType = session.personType
                state.classID = session.classID
                state.status = .ready
                state.authenticatedAt = Date()
                state.lastError = nil
                state.lastErrorAt = nil
                state.permissionNote = nil
                state.permissionNotes = nil
                state.syncWarnings = nil
            }

            let success = await syncNow(manual: true, force: true)
            if success {
                lastActionMessage = "Verbindung hergestellt"
                lastActionFailed = false
            }
            return true
        } catch let error as WebUntisError {
            registerFailure(error)
            updateState { $0.isConnected = false }
            return false
        } catch {
            registerFailure(.server(error.localizedDescription))
            updateState { $0.isConnected = false }
            return false
        }
    }

    func disconnect() {
        let key = connectionSecretKey
        let client = api
        api = nil
        activeCredentials = nil
        if let client {
            Task { await client.logout() }
        }
        secrets.removeSecret(for: key)
        hasStoredPassword = false
        schoolSearchResults = []
        testInfo = nil
        testError = nil
        updateState { state in
            state.isConnected = false
            state.status = .notConfigured
            state.personID = nil
            state.personType = nil
            state.classID = nil
            state.credentialKey = nil
            state.lastError = nil
            state.lastErrorAt = nil
            state.authenticatedAt = nil
            state.permissionNote = nil
            state.permissionNotes = nil
            state.syncWarnings = nil
        }
        lastActionMessage = "Verbindung getrennt"
        lastActionFailed = false
    }

    func removeStoredPassword() {
        secrets.removeSecret(for: currentSecretKey)
        if let key = state.credentialKey, key != currentSecretKey {
            secrets.removeSecret(for: key)
        }
        updateState { $0.credentialKey = nil }
        hasStoredPassword = false
    }

    // MARK: - Synchronisation

    @discardableResult
    func syncNow(manual: Bool, force: Bool = false) async -> Bool {
        // Bewusst `isConfigured` statt `isConnected`: Nach einer abgelaufenen
        // Sitzung muss ein erneuter Versuch möglich sein, ohne Passwort neu
        // einzugeben. Hinterlegte Zugangsdaten genügen.
        guard state.isConfigured else {
            if manual {
                lastActionMessage = "WebUntis ist nicht eingerichtet."
                lastActionFailed = true
            }
            return false
        }
        guard !isSyncing else { return false }
        if manual, !force, let last = lastManualAttemptAt, Date().timeIntervalSince(last) < 8 {
            return false
        }
        lastManualAttemptAt = Date()

        let credentials: WebUntisCredentials
        do {
            credentials = try await makeCredentials(password: nil)
        } catch let error as WebUntisError {
            registerFailure(error)
            return false
        } catch {
            registerFailure(.server(error.localizedDescription))
            return false
        }

        isSyncing = true
        syncStartedAt = Date()
        updateState { $0.status = .syncing }
        defer {
            isSyncing = false
            syncStartedAt = nil
        }

        // Läuft die Sitzung mitten im Lauf ab, wird die komplette
        // Synchronisation mit einem frischen Client und einer neuen Anmeldung
        // genau einmal wiederholt. Einzelne Anfragen wiederholt bereits der
        // Client selbst.
        for attempt in 0...1 {
            var client: (any WebUntisAPI)?
            WebUntisDiagnostics.log("sync → Lauf \(attempt + 1)/2")
            do {
                let newClient = try apiFactory(credentials)
                client = newClient
                let session = try await newClient.authenticate()
                let engine = WebUntisSyncEngine(api: newClient, store: store)
                let outcome = try await engine.sync(session: session, now: Date())
                await newClient.logout()
                activeCredentials = credentials
                api = newClient

                let now = Date()
                updateState { state in
                    state.isConnected = true
                    state.status = .ready
                    state.authenticatedAt = now
                    state.lastError = nil
                    state.lastErrorAt = nil
                    if session.personID > 0 { state.personID = session.personID }
                    if session.personType > 0 { state.personType = session.personType }
                    if let classID = session.classID { state.classID = classID }
                }

                var message = "\(outcome.lessonsImported) Stunden · \(outcome.summary.changesFound) Änderungen"
                if let exams = outcome.summary.examsImported {
                    message += " · \(exams) Prüfungen"
                }
                if let absences = outcome.summary.absencesImported, absences > 0 {
                    message += " · \(absences) Abwesenheiten"
                }
                if outcome.summary.newChanges > 0 {
                    message += " · \(outcome.summary.newChanges) neu"
                }
                WebUntisDiagnostics.log("sync ✓ \(message)")
                lastActionMessage = message
                lastActionFailed = false
                return true
            } catch let error as WebUntisError {
                WebUntisDiagnostics.log("sync ✕ Lauf \(attempt + 1): \(error.diagnosticName)")
                await client?.logout()
                if error.isSessionExpired, attempt == 0 {
                    lastActionMessage = "Sitzung abgelaufen – neue Anmeldung läuft …"
                    lastActionFailed = false
                    continue
                }
                registerFailure(error)
                return false
            } catch {
                WebUntisDiagnostics.log("sync ✕ Lauf \(attempt + 1): \(error.localizedDescription)")
                await client?.logout()
                registerFailure(.server(error.localizedDescription))
                return false
            }
        }
        return false
    }

    /// Entfernt ausschließlich synchronisierte Stundendaten. Manuelle Einträge,
    /// Fächer, Noten und alle übrigen Bereiche bleiben unangetastet.
    func removeSyncedData() {
        store.update { data in
            data.lessons.removeAll { $0.origin == .webUntis }
            data.exams.removeAll { $0.origin == .webUntis }
            data.attendance.removeAll { $0.origin == .webUntis }
            var state = data.webUntis ?? WebUntisState()
            state.changes = []
            state.changesSource = .notFetched
            state.changesFetchedAt = nil
            state.lastSummary = nil
            state.lastSuccessfulSyncAt = nil
            state.lastSyncAt = nil
            state.lastError = nil
            state.lastErrorAt = nil
            state.permissionNote = nil
            state.permissionNotes = nil
            state.syncWarnings = nil
            state.status = state.isConnected ? .ready : .notConfigured
            state.timetableWindowStart = nil
            state.timetableWindowEnd = nil
            state.timetableUpdatedAt = nil
            state.examsUpdatedAt = nil
            state.absencesUpdatedAt = nil
            data.webUntis = state
        }
        lastActionMessage = "Synchronisierte Daten entfernt"
        lastActionFailed = false
    }

    /// Nur ein echter, nicht festhängender Lauf darf den Ladeindikator zeigen.
    func syncIndicatorVisible(now: Date = Date()) -> Bool {
        guard isSyncing else { return false }
        guard let syncStartedAt else { return true }
        return now.timeIntervalSince(syncStartedAt) < 180
    }

    // MARK: - Hilfen

    private func makeCredentials(password explicitPassword: String?) async throws -> WebUntisCredentials {
        let current = state
        guard current.isConfigured else { throw WebUntisError.notConfigured }
        guard let baseURL = WebUntisServer.normalizedBaseURL(from: current.server) else {
            throw WebUntisError.invalidServer
        }
        let password: String
        if let explicitPassword, !explicitPassword.isEmpty {
            password = explicitPassword
        } else if let stored = await storedSecret(for: connectionSecretKey) {
            password = stored
        } else {
            throw WebUntisError.missingPassword
        }
        return WebUntisCredentials(
            server: baseURL.absoluteString,
            school: current.school.trimmingCharacters(in: .whitespacesAndNewlines),
            username: current.username.trimmingCharacters(in: .whitespacesAndNewlines),
            password: password
        )
    }

    /// Schlüsselbundzugriffe können bei gesperrtem Schlüsselbund blockieren.
    /// Deshalb laufen sie nie auf dem Main-Thread.
    private func storedSecret(for key: String) async -> String? {
        let secrets = self.secrets
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(returning: secrets.secret(for: key))
            }
        }
    }

    private func storeSecret(_ value: String, for key: String) async throws {
        let secrets = self.secrets
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try secrets.set(value, for: key)
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func registerFailure(_ error: WebUntisError) {
        let message = [error.errorDescription, error.recoverySuggestion]
            .compactMap { $0 }
            .joined(separator: " ")
        let now = Date()
        let requiresNewLogin = error.isSessionIssue
        updateState { state in
            state.status = .failed
            state.lastError = message
            state.lastErrorAt = now
            // Eine abgelaufene bzw. abgelehnte Sitzung bedeutet: Der Status ist
            // nicht mehr „verbunden“, bis die Anmeldung wieder klappt.
            if requiresNewLogin { state.isConnected = false }
            if case .missingPassword = error {
                state.credentialKey = nil
                state.isConnected = false
            }
            state.syncHistory.insert(
                WebUntisSyncLogEntry(
                    date: now,
                    isSuccess: false,
                    lessons: 0,
                    changes: 0,
                    newChanges: 0,
                    message: message
                ),
                at: 0
            )
            if state.syncHistory.count > 30 {
                state.syncHistory.removeLast(state.syncHistory.count - 30)
            }
        }
        lastActionMessage = message
        lastActionFailed = true
    }

    private func roleLabel(for personType: Int) -> String {
        switch personType {
        case 5: return "Schüler:in"
        case 2: return "Lehrkraft"
        case 1: return "Verwaltung"
        default: return "WebUntis-Konto"
        }
    }
}
