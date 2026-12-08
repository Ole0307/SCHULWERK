import Foundation
import Observation

struct BackupInfo: Identifiable, Hashable {
    var id: URL { url }
    let url: URL
    let date: Date
    let byteSize: Int64
    let label: String
}

enum StoreError: LocalizedError {
    case unreadableFile
    case invalidFormat
    case newerSchema
    case writeFailed(String)

    var errorDescription: String? {
        switch self {
        case .unreadableFile: return "Die Datei konnte nicht gelesen werden."
        case .invalidFormat: return "Die Datei enthält keine gültigen SCHULWERK-Daten."
        case .newerSchema: return "Die Datei wurde mit einer neueren Version von SCHULWERK erstellt."
        case .writeFailed(let reason): return "Speichern fehlgeschlagen: \(reason)"
        }
    }
}

/// Zentraler, beobachtbarer Datenspeicher. Alle Daten liegen lokal in einer
/// JSON-Datei; Schreibvorgänge sind atomar und werden kurz entprellt.
@Observable
final class SchoolStore {
    var data: SchoolData {
        didSet {
            guard !suppressAutosave else { return }
            scheduleSave()
        }
    }

    let rootDirectory: URL
    var lastSavedAt: Date?
    var errorMessage: String?
    var statusMessage: String?

    @ObservationIgnored private var saveWorkItem: DispatchWorkItem?
    @ObservationIgnored private var suppressAutosave = false

    static var defaultDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("SCHULWERK", isDirectory: true)
    }

    init(directory: URL? = nil) {
        var resolved = directory
        if resolved == nil,
           let custom = ProcessInfo.processInfo.environment["SCHULWERK_DATA_DIR"],
           !custom.trimmingCharacters(in: .whitespaces).isEmpty {
            resolved = URL(fileURLWithPath: (custom as NSString).expandingTildeInPath, isDirectory: true)
        }
        let directory = resolved ?? Self.defaultDirectory
        rootDirectory = directory
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let fileURL = directory.appendingPathComponent("schulwerk.json")
        var seededDemo = false
        if let loaded = Self.decode(contentsOf: fileURL) {
            data = loaded
        } else if ProcessInfo.processInfo.arguments.contains("--demo") {
            var profile = StudentProfile()
            profile.firstName = "Demo"
            profile.lastName = "Auszubildende:r"
            profile.schoolName = "Berufsschule Mitte"
            profile.className = "FISI 12a"
            let training = TrainingInfo(
                company: "Beispiel GmbH",
                startDate: DateKit.adding(months: -14, to: Date()),
                endDate: DateKit.adding(months: 22, to: Date())
            )
            data = SampleData.make(
                student: profile,
                training: training,
                weekdays: [2, 4],
                subjectSeeds: DefaultCatalog.fisSubjects
            )
            seededDemo = true
        } else {
            data = SchoolData()
        }
        ensureDirectories()
        migrateDashboardWidgetsIfNeeded()
        migrateTrainingStructureIfNeeded()
        if seededDemo { saveImmediately() }
    }

    /// Ergänzt neu hinzugekommene Dashboard-Widgets bei bestehenden Daten, ohne
    /// die vom Benutzer gewählte Reihenfolge zu verändern.
    private func migrateDashboardWidgetsIfNeeded() {
        let existing = Set(data.settings.dashboard.widgets.map(\.id))
        let missing = DashboardWidgetID.allCases.filter { !existing.contains($0) }
        guard !missing.isEmpty else { return }

        var widgets = data.settings.dashboard.widgets.sorted { $0.order < $1.order }
        for id in missing {
            let config = DashboardWidgetConfig(id: id, isVisible: true, order: 0)
            if let index = widgets.firstIndex(where: { $0.id == .nextSchoolDay }) {
                widgets.insert(config, at: index + 1)
            } else if let index = widgets.firstIndex(where: { $0.id == .todaySchedule }) {
                widgets.insert(config, at: index + 1)
            } else {
                widgets.append(config)
            }
        }
        for index in widgets.indices {
            widgets[index].order = index
        }
        data.settings.dashboard.widgets = widgets
    }

    /// Ergänzt bestehende Daten um die dreijährige Ausbildungsstruktur. Noten,
    /// Stunden, Prüfungen und Meilensteine bleiben unverändert.
    private func migrateTrainingStructureIfNeeded() {
        var changed = false
        if data.training.durationYears == nil {
            data.training.durationYears = 3
            changed = true
        }
        if data.training.endDate <= DateKit.startOfDay(data.training.startDate) {
            let start = DateKit.startOfDay(data.training.startDate)
            data.training.endDate = DateKit.adding(
                days: -1,
                to: DateKit.adding(months: 12 * data.training.years, to: start)
            )
            changed = true
        }
        if data.schemaVersion < 2 {
            data.schemaVersion = 2
            changed = true
        }
        if changed { saveImmediately() }
    }

    // MARK: - Pfade

    var storeURL: URL { rootDirectory.appendingPathComponent("schulwerk.json") }
    var backupsDirectory: URL { rootDirectory.appendingPathComponent("Backups", isDirectory: true) }
    var documentsDirectory: URL { rootDirectory.appendingPathComponent("Dokumente", isDirectory: true) }
    var attachmentsDirectory: URL { rootDirectory.appendingPathComponent("Anhänge", isDirectory: true) }

    func ensureDirectories() {
        let manager = FileManager.default
        for directory in [rootDirectory, backupsDirectory, documentsDirectory, attachmentsDirectory] {
            try? manager.createDirectory(at: directory, withIntermediateDirectories: true)
        }
    }

    // MARK: - Laden & Speichern

    static func decode(contentsOf url: URL) -> SchoolData? {
        guard let raw = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(SchoolData.self, from: raw)
    }

    static func decode(_ raw: Data) throws -> SchoolData {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do {
            return try decoder.decode(SchoolData.self, from: raw)
        } catch {
            throw StoreError.invalidFormat
        }
    }

    func encode(_ value: SchoolData) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(value)
    }

    private func scheduleSave() {
        saveWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.saveImmediately(announce: false)
        }
        saveWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
    }

    @discardableResult
    func saveImmediately(announce: Bool = false) -> Bool {
        saveWorkItem?.cancel()
        saveWorkItem = nil
        do {
            let encoded = try encode(data)
            try encoded.write(to: storeURL, options: .atomic)
            lastSavedAt = Date()
            if announce { statusMessage = "Gespeichert" }
            return true
        } catch {
            errorMessage = "Speichern fehlgeschlagen: \(error.localizedDescription)"
            return false
        }
    }

    func flush() {
        guard saveWorkItem != nil else { return }
        saveImmediately()
    }

    // MARK: - Mutationen

    func update(_ block: (inout SchoolData) -> Void) {
        var copy = data
        block(&copy)
        data = copy
    }

    func upsert<T: Identifiable>(_ item: T, in keyPath: WritableKeyPath<SchoolData, [T]>) where T.ID == UUID {
        var copy = data
        if let index = copy[keyPath: keyPath].firstIndex(where: { $0.id == item.id }) {
            copy[keyPath: keyPath][index] = item
        } else {
            copy[keyPath: keyPath].append(item)
        }
        data = copy
    }

    func delete<T: Identifiable>(id: UUID, from keyPath: WritableKeyPath<SchoolData, [T]>) where T.ID == UUID {
        var copy = data
        copy[keyPath: keyPath].removeAll { $0.id == id }
        data = copy
    }

    func log(_ text: String, symbol: String = "sparkles") {
        var copy = data
        copy.activities.insert(Activity(text: text, symbol: symbol), at: 0)
        if copy.activities.count > 250 {
            copy.activities.removeLast(copy.activities.count - 250)
        }
        data = copy
    }

    // MARK: - Backups

    @discardableResult
    func createBackup(label: String = "Manuell", date: Date = Date()) -> URL? {
        ensureDirectories()
        do {
            let encoded = try encode(dataForExport())
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "de_DE")
            formatter.dateFormat = "yyyy-MM-dd-HHmmss"
            let safeLabel = label.components(separatedBy: CharacterSet.alphanumerics.inverted).joined(separator: "-")
            let fileURL = backupsDirectory.appendingPathComponent("SCHULWERK-\(formatter.string(from: date))-\(safeLabel).json")
            try encoded.write(to: fileURL, options: .atomic)
            data.settings.lastBackupAt = date
            purgeOldBackups()
            return fileURL
        } catch {
            errorMessage = StoreError.writeFailed(error.localizedDescription).localizedDescription
            return nil
        }
    }

    func backups() -> [BackupInfo] {
        let manager = FileManager.default
        guard let files = try? manager.contentsOfDirectory(
            at: backupsDirectory,
            includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }
        return files
            .filter { $0.pathExtension.lowercased() == "json" }
            .compactMap { url -> BackupInfo? in
                let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
                let name = url.deletingPathExtension().lastPathComponent
                let parts = name.split(separator: "-")
                let label = parts.count > 5 ? parts.dropFirst(5).joined(separator: " ") : "Sicherung"
                return BackupInfo(
                    url: url,
                    date: values?.contentModificationDate ?? .distantPast,
                    byteSize: Int64(values?.fileSize ?? 0),
                    label: label
                )
            }
            .sorted { $0.date > $1.date }
    }

    func purgeOldBackups() {
        let keepCount = max(3, data.settings.backupRetention)
        let all = backups()
        guard all.count > keepCount else { return }
        for backup in all.dropFirst(keepCount) {
            try? FileManager.default.removeItem(at: backup.url)
        }
    }

    func deleteBackup(_ backup: BackupInfo) {
        try? FileManager.default.removeItem(at: backup.url)
    }

    func restore(from url: URL) throws {
        let raw = try? Data(contentsOf: url)
        guard let raw else { throw StoreError.unreadableFile }
        let restored = try Self.decode(raw)
        guard restored.schemaVersion <= data.schemaVersion else { throw StoreError.newerSchema }
        _ = createBackup(label: "Vor-Wiederherstellung")
        suppressAutosave = true
        data = restored
        suppressAutosave = false
        migrateTrainingStructureIfNeeded()
        saveImmediately()
        statusMessage = "Sicherung wiederhergestellt"
    }

    @discardableResult
    func maybeCreateAutomaticBackup(now: Date = Date()) -> Bool {
        guard data.settings.autoBackupEnabled else { return false }
        let interval = max(1, data.settings.autoBackupIntervalDays)
        let last = data.settings.lastBackupAt ?? .distantPast
        guard DateKit.daysBetween(last, now) >= interval || last == .distantPast else { return false }
        return createBackup(label: "Automatisch", date: now) != nil
    }

    // MARK: - Import & Export

    /// Kopie für Export und Sicherung: WebUntis-Zugangsdaten (Benutzername,
    /// Personen-IDs, Verbindungsstatus) werden entfernt. Das Passwort liegt
    /// ohnehin ausschließlich im Schlüsselbund.
    private func dataForExport() -> SchoolData {
        var copy = data
        if var state = copy.webUntis {
            state.username = ""
            state.personID = nil
            state.personType = nil
            state.classID = nil
            state.credentialKey = nil
            state.isConnected = false
            state.status = .notConfigured
            copy.webUntis = state
        }
        return copy
    }

    func exportJSONData() throws -> Data {
        try encode(dataForExport())
    }

    func exportJSON(to url: URL) throws {
        let raw = try encode(dataForExport())
        try raw.write(to: url, options: .atomic)
    }

    /// Importiert eine vollständige JSON-Sicherung. Vorher wird automatisch
    /// eine Sicherung des aktuellen Datenstands angelegt.
    func importJSON(_ raw: Data, mode: ImportMode) throws {
        let imported = try Self.decode(raw)
        guard imported.schemaVersion <= data.schemaVersion else { throw StoreError.newerSchema }
        _ = createBackup(label: "Vor-Import")
        switch mode {
        case .replace:
            suppressAutosave = true
            data = imported
            suppressAutosave = false
            migrateTrainingStructureIfNeeded()
            saveImmediately()
        case .merge:
            merge(imported)
        }
        statusMessage = "Import abgeschlossen"
    }

    func merge(_ imported: SchoolData) {
        update { target in
            target.subjects = mergeLists(target.subjects, imported.subjects)
            target.teachers = mergeLists(target.teachers, imported.teachers)
            target.terms = mergeLists(target.terms, imported.terms)
            target.lessons = mergeLists(target.lessons, imported.lessons)
            target.grades = mergeLists(target.grades, imported.grades)
            target.exams = mergeLists(target.exams, imported.exams)
            target.assignments = mergeLists(target.assignments, imported.assignments)
            target.notes = mergeLists(target.notes, imported.notes)
            target.classBook = mergeLists(target.classBook, imported.classBook)
            target.attendance = mergeLists(target.attendance, imported.attendance)
            target.studyPlans = mergeLists(target.studyPlans, imported.studyPlans)
            target.decks = mergeLists(target.decks, imported.decks)
            target.learningSessions = mergeLists(target.learningSessions, imported.learningSessions)
            target.documents = mergeLists(target.documents, imported.documents)
            target.events = mergeLists(target.events, imported.events)
            target.holidays = mergeLists(target.holidays, imported.holidays)
            target.milestones = mergeLists(target.milestones, imported.milestones)
            target.knowledgeCategories = mergeLists(target.knowledgeCategories, imported.knowledgeCategories)
            target.knowledgeArticles = mergeLists(target.knowledgeArticles, imported.knowledgeArticles)
            target.notices = mergeLists(target.notices, imported.notices)
        }
    }

    private func mergeLists<T: Identifiable>(_ current: [T], _ incoming: [T]) -> [T] where T.ID == UUID {
        var result = current
        let existing = Set(current.map(\.id))
        for item in incoming where !existing.contains(item.id) {
            result.append(item)
        }
        return result
    }

    func resetAll() {
        _ = createBackup(label: "Vor-Reset")
        suppressAutosave = true
        data = SchoolData()
        suppressAutosave = false
        saveImmediately()
    }
}

enum ImportMode: String, CaseIterable, Identifiable {
    case merge = "Zusammenführen"
    case replace = "Ersetzen"
    var id: String { rawValue }
    var title: String { rawValue }
}
