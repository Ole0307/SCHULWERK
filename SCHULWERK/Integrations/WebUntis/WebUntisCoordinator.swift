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

    func refreshStoredPasswordState() {
        hasStoredPassword = secrets.secret(for: currentSecretKey) != nil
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
            if self.state.isConnected, self.state.syncOnLaunch {
                _ = await self.syncNow(manual: false)
            }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 45_000_000_000)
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
        guard isConnected, state.autoSyncEnabled else { return }
        defer { lastTickAt = Date() }
        if let lastTickAt, Date().timeIntervalSince(lastTickAt) < 60 { return }
        if let next = state.nextSyncAt, next > Date() { return }
        Task { _ = await syncNow(manual: false) }
    }

    private func tick() async {
        guard isConnected, state.autoSyncEnabled, !isSyncing else { return }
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
            let credentials = try makeCredentials(password: password)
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
            var credentials = try makeCredentials(password: password)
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
                try secrets.set(credentials.password, for: credentials.secretKey)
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
                state.lastError = nil
                state.lastErrorAt = nil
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
            state.permissionNote = nil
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
        guard state.isConnected else {
            if manual {
                lastActionMessage = "WebUntis ist nicht verbunden."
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
        let client: any WebUntisAPI
        do {
            credentials = try makeCredentials(password: nil)
            client = try apiFactory(credentials)
        } catch let error as WebUntisError {
            registerFailure(error)
            return false
        } catch {
            registerFailure(.server(error.localizedDescription))
            return false
        }

        isSyncing = true
        updateState { $0.status = .syncing }
        defer { isSyncing = false }

        do {
            let session = try await client.authenticate()
            let engine = WebUntisSyncEngine(api: client, store: store)
            let outcome = try await engine.sync(session: session, now: Date())
            await client.logout()
            activeCredentials = credentials
            api = client

            updateState { state in
                state.isConnected = true
                state.status = .ready
                state.lastError = nil
                state.lastErrorAt = nil
                if session.personID > 0 { state.personID = session.personID }
                if session.personType > 0 { state.personType = session.personType }
                if let classID = session.classID { state.classID = classID }
            }

            var message = "\(outcome.lessonsImported) Stunden · \(outcome.summary.changesFound) Änderungen"
            if outcome.summary.newChanges > 0 {
                message += " · \(outcome.summary.newChanges) neu"
            }
            lastActionMessage = message
            lastActionFailed = false
            return true
        } catch let error as WebUntisError {
            await client.logout()
            registerFailure(error)
            return false
        } catch {
            await client.logout()
            registerFailure(.server(error.localizedDescription))
            return false
        }
    }

    /// Entfernt ausschließlich synchronisierte Stundendaten. Manuelle Einträge,
    /// Fächer, Noten und alle übrigen Bereiche bleiben unangetastet.
    func removeSyncedData() {
        store.update { data in
            data.lessons.removeAll { $0.origin == .webUntis }
            var state = data.webUntis ?? WebUntisState()
            state.changes = []
            state.changesSource = .notFetched
            state.changesFetchedAt = nil
            state.lastSummary = nil
            state.lastSuccessfulSyncAt = nil
            state.lastSyncAt = nil
            state.lastError = nil
            state.lastErrorAt = nil
            state.status = state.isConnected ? .ready : .notConfigured
            state.timetableWindowStart = nil
            state.timetableWindowEnd = nil
            state.timetableUpdatedAt = nil
            data.webUntis = state
        }
        lastActionMessage = "Synchronisierte Stunden entfernt"
        lastActionFailed = false
    }

    // MARK: - Hilfen

    private func makeCredentials(password explicitPassword: String?) throws -> WebUntisCredentials {
        let current = state
        guard current.isConfigured else { throw WebUntisError.notConfigured }
        guard let baseURL = WebUntisServer.normalizedBaseURL(from: current.server) else {
            throw WebUntisError.invalidServer
        }
        let password: String
        if let explicitPassword, !explicitPassword.isEmpty {
            password = explicitPassword
        } else if let stored = secrets.secret(for: connectionSecretKey) {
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

    private func registerFailure(_ error: WebUntisError) {
        let message = [error.errorDescription, error.recoverySuggestion]
            .compactMap { $0 }
            .joined(separator: " ")
        let now = Date()
        updateState { state in
            state.status = .failed
            state.lastError = message
            state.lastErrorAt = now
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
