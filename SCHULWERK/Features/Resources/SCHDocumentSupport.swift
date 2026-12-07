import Foundation
import AppKit
import PDFKit
import UniformTypeIdentifiers

enum DocError: LocalizedError {
    case copyFailed(String)
    case missingFile
    case renameFailed(String)

    var errorDescription: String? {
        switch self {
        case .copyFailed(let name): return "„\(name)“ konnte nicht in die Bibliothek kopiert werden."
        case .missingFile: return "Die Datei wurde im Dokumentordner nicht gefunden."
        case .renameFailed(let name): return "„\(name)“ konnte nicht umbenannt werden."
        }
    }
}

/// Gemeinsame Datei-, Import- und Umbenennungslogik für die Dokumentenbibliothek
/// und die PDF-Werkzeuge.
enum DocLibrary {
    static let defaultCategories = ["Allgemein", "Unterricht", "Prüfungen", "Formulare", "IT-Wissen"]

    static func byteString(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }

    static func sanitizedFileName(_ title: String, extension ext: String) -> String {
        var base = title.trimmingCharacters(in: .whitespacesAndNewlines)
        base = base.replacingOccurrences(of: "/", with: "-")
        base = base.replacingOccurrences(of: ":", with: "-")
        base = base.replacingOccurrences(of: "\\", with: "-")
        if base.isEmpty { base = "Dokument" }
        if base.count > 120 { base = String(base.prefix(120)) }
        return ext.isEmpty ? base : "\(base).\(ext)"
    }

    /// Kopiert eine Datei in die Bibliothek, extrahiert Text und erzeugt den Datensatz.
    static func importFile(_ source: URL, into store: SchoolStore, subjectID: UUID? = nil, category: String = "Allgemein") throws -> DocumentRecord {
        store.ensureDirectories()
        let manager = FileManager.default
        let ext = source.pathExtension
        let uniqueName = ext.isEmpty ? UUID().uuidString : "\(UUID().uuidString).\(ext)"
        let destination = store.documentsDirectory.appendingPathComponent(uniqueName)
        let secured = source.startAccessingSecurityScopedResource()
        defer { if secured { source.stopAccessingSecurityScopedResource() } }

        do {
            try manager.copyItem(at: source, to: destination)
        } catch {
            throw DocError.copyFailed(source.lastPathComponent)
        }

        let values = try? destination.resourceValues(forKeys: [.fileSizeKey])
        let size = Int64(values?.fileSize ?? 0)
        let kind = DocumentKind.detect(fileExtension: ext)
        let title = source.deletingPathExtension().lastPathComponent
        var record = DocumentRecord(
            title: title,
            fileName: uniqueName,
            originalName: source.lastPathComponent,
            kind: kind,
            category: category,
            subjectID: subjectID,
            byteSize: size
        )
        record.extractedText = extractText(from: destination, kind: kind)
        record.lastOpened = Date()
        store.upsert(record, in: \.documents)
        store.log("Dokument „\(title)“ importiert", symbol: "doc.badge.plus")
        return record
    }

    static func extractText(from url: URL, kind: DocumentKind) -> String {
        switch kind {
        case .pdf:
            guard let document = PDFDocument(url: url), let text = document.string else { return "" }
            return String(text.prefix(400_000))
        case .text:
            if let text = try? String(contentsOf: url, encoding: .utf8) {
                return String(text.prefix(400_000))
            }
            if let text = try? String(contentsOf: url, encoding: .isoLatin1) {
                return String(text.prefix(400_000))
            }
            return ""
        default:
            return ""
        }
    }

    static func deleteFile(for document: DocumentRecord, store: SchoolStore) {
        let url = store.documentURL(document)
        try? FileManager.default.removeItem(at: url)
    }

    /// Benennt Datensatz und Datei um. Gibt den aktualisierten Datensatz zurück.
    static func rename(_ document: DocumentRecord, to newTitle: String, store: SchoolStore) -> DocumentRecord {
        var updated = document
        let trimmed = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != document.title else { return updated }
        updated.title = trimmed

        let oldURL = store.documentURL(document)
        guard FileManager.default.fileExists(atPath: oldURL.path) else { return updated }
        let ext = oldURL.pathExtension
        var targetName = sanitizedFileName(trimmed, extension: ext)
        var targetURL = store.documentsDirectory.appendingPathComponent(targetName)
        var counter = 2
        while FileManager.default.fileExists(atPath: targetURL.path) {
            let base = (trimmed as NSString).deletingPathExtension
            targetName = sanitizedFileName("\(base) \(counter)", extension: ext)
            targetURL = store.documentsDirectory.appendingPathComponent(targetName)
            counter += 1
        }
        do {
            try FileManager.default.moveItem(at: oldURL, to: targetURL)
            updated.fileName = targetName
        } catch {
            updated.title = document.title
        }
        return updated
    }

    /// Exportiert eine Kopie über einen Speichern-Dialog.
    @MainActor
    static func exportCopy(_ document: DocumentRecord, store: SchoolStore) -> Bool {
        let source = store.documentURL(document)
        guard FileManager.default.fileExists(atPath: source.path) else { return false }
        let panel = NSSavePanel()
        panel.title = "Dokument exportieren"
        panel.nameFieldStringValue = document.originalName.isEmpty ? document.fileName : document.originalName
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let destination = panel.url else { return false }
        do {
            if FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.removeItem(at: destination)
            }
            try FileManager.default.copyItem(at: source, to: destination)
            return true
        } catch {
            return false
        }
    }

    static func markOpened(_ document: DocumentRecord, store: SchoolStore) {
        var updated = document
        updated.lastOpened = Date()
        store.upsert(updated, in: \.documents)
    }

    static func downloadName(_ document: DocumentRecord) -> String {
        document.originalName.isEmpty ? document.fileName : document.originalName
    }
}
