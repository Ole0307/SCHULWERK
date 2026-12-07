import Foundation

struct CSVImportResult {
    var imported: Int = 0
    var errors: [String] = []
    var isSuccess: Bool { errors.isEmpty }
}

enum CSVError: LocalizedError {
    case missingHeader
    case empty

    var errorDescription: String? {
        switch self {
        case .missingHeader: return "Die Kopfzeile fehlt oder ist ungültig. Erwartet: Fach;Titel;Note;Gewichtung;Datum;Art;Kommentar"
        case .empty: return "Die Datei enthält keine Daten."
        }
    }
}

enum CSVService {
    static let gradeHeader = "Fach;Titel;Note;Gewichtung;Datum;Art;Kommentar"

    // MARK: - Export

    static func exportGrades(store: SchoolStore) throws -> String {
        var lines = [gradeHeader]
        for grade in store.data.grades.sorted(by: { $0.date < $1.date }) {
            let subject = store.subjectName(grade.subjectID)
            lines.append([
                subject,
                grade.title,
                GradingEngine.germanString(grade.value),
                String(format: "%.1f", grade.weight),
                DateKit.format(grade.date, choice: .ddMMyyyy),
                grade.kind.title,
                grade.note
            ].map(escape).joined(separator: ";"))
        }
        return lines.joined(separator: "\n")
    }

    static func exportTasks(store: SchoolStore) throws -> String {
        var lines = ["Titel;Art;Fach;Fällig;Priorität;Status;Details"]
        for task in store.data.assignments.sorted(by: { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }) {
            lines.append([
                task.title,
                task.kind.title,
                store.subjectName(task.subjectID),
                task.dueDate.map { DateKit.format($0, choice: .ddMMyyyy) } ?? "",
                task.priority.title,
                task.status.title,
                task.details
            ].map(escape).joined(separator: ";"))
        }
        return lines.joined(separator: "\n")
    }

    static func exportAttendance(store: SchoolStore) throws -> String {
        var lines = ["Datum;Stunden;Fach;Status;Notiz"]
        for record in store.data.attendance.sorted(by: { $0.date > $1.date }) {
            lines.append([
                DateKit.format(record.date, choice: .ddMMyyyy),
                record.lessonSlot,
                store.subjectName(record.subjectID),
                record.status.title,
                record.note
            ].map(escape).joined(separator: ";"))
        }
        return lines.joined(separator: "\n")
    }

    private static func escape(_ field: String) -> String {
        if field.contains(";") || field.contains("\"") || field.contains("\n") {
            return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return field
    }

    // MARK: - Import

    static func importGrades(text: String, store: SchoolStore) -> CSVImportResult {
        var result = CSVImportResult()
        let rows = parse(text)
        guard let header = rows.first else {
            result.errors.append(CSVError.empty.localizedDescription)
            return result
        }
        let normalizedHeader = header.map { $0.lowercased().trimmingCharacters(in: .whitespaces) }
        guard normalizedHeader.contains("fach"), normalizedHeader.contains("note") else {
            result.errors.append(CSVError.missingHeader.localizedDescription)
            return result
        }
        let titles = header.map { $0.trimmingCharacters(in: .whitespaces) }
        func index(_ name: String) -> Int? { titles.firstIndex { $0.lowercased() == name.lowercased() } }
        guard let subjectIndex = index("Fach"), let gradeIndex = index("Note"), let titleIndex = index("Titel") else {
            result.errors.append(CSVError.missingHeader.localizedDescription)
            return result
        }
        let weightIndex = index("Gewichtung")
        let dateIndex = index("Datum")
        let kindIndex = index("Art")
        let noteIndex = index("Kommentar")

        for (offset, row) in rows.dropFirst().enumerated() {
            let line = offset + 2
            if row.allSatisfy({ $0.trimmingCharacters(in: .whitespaces).isEmpty }) { continue }
            guard row.count > max(subjectIndex, max(gradeIndex, titleIndex)) else {
                result.errors.append("Zeile \(line): zu wenige Spalten.")
                continue
            }
            let subjectText = row[subjectIndex].trimmingCharacters(in: .whitespaces)
            let gradeText = row[gradeIndex].trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
            let title = row[titleIndex].trimmingCharacters(in: .whitespaces)

            guard let gradeValue = Double(gradeText), (1.0...6.0).contains(gradeValue) else {
                result.errors.append("Zeile \(line): Note „\(row[gradeIndex])“ muss zwischen 1 und 6 liegen.")
                continue
            }
            guard !title.isEmpty else {
                result.errors.append("Zeile \(line): Titel fehlt.")
                continue
            }
            let subject = store.data.subjects.first {
                $0.name.localizedCaseInsensitiveCompare(subjectText) == .orderedSame ||
                $0.shortCode.localizedCaseInsensitiveCompare(subjectText) == .orderedSame
            }
            guard let subject else {
                result.errors.append("Zeile \(line): Fach „\(subjectText)“ wurde nicht gefunden.")
                continue
            }
            let weight = weightIndex.flatMap { row.indices.contains($0) ? Double(row[$0].replacingOccurrences(of: ",", with: ".")) : nil } ?? 1.0
            var date = Date()
            if let dateIndex, row.indices.contains(dateIndex) {
                let text = row[dateIndex].trimmingCharacters(in: .whitespaces)
                if !text.isEmpty {
                    if let parsed = parseDate(text) {
                        date = parsed
                    } else {
                        result.errors.append("Zeile \(line): Datum „\(text)“ ist ungültig (TT.MM.JJJJ).")
                        continue
                    }
                }
            }
            var kind = GradeKind.written
            if let kindIndex, row.indices.contains(kindIndex) {
                let text = row[kindIndex].trimmingCharacters(in: .whitespaces)
                kind = GradeKind.allCases.first { $0.title.localizedCaseInsensitiveCompare(text) == .orderedSame } ?? .written
            }
            let note = noteIndex.flatMap { row.indices.contains($0) ? row[$0] : nil } ?? ""
            store.upsert(Grade(
                subjectID: subject.id,
                title: title,
                value: gradeValue,
                weight: weight,
                date: date,
                kind: kind,
                note: note
            ), in: \.grades)
            result.imported += 1
        }
        if result.imported > 0 {
            store.log("\(result.imported) Noten aus CSV importiert", symbol: "tablecells")
        }
        return result
    }

    private static func parseDate(_ text: String) -> Date? {
        for pattern in ["dd.MM.yyyy", "dd.MM.yy", "yyyy-MM-dd", "dd.MM."] {
            let formatter = DateFormatter()
            formatter.locale = DateKit.locale
            formatter.dateFormat = pattern
            formatter.isLenient = false
            if let date = formatter.date(from: text) {
                if pattern == "dd.MM." {
                    var components = DateKit.calendar.dateComponents([.day, .month], from: date)
                    components.year = DateKit.calendar.component(.year, from: Date())
                    return DateKit.calendar.date(from: components) ?? date
                }
                return date
            }
        }
        return ISO8601DateFormatter().date(from: text)
    }

    /// Einfacher CSV-Parser mit Unterstützung für Anführungszeichen.
    static func parse(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var inQuotes = false
        var index = text.startIndex
        while index < text.endIndex {
            let character = text[index]
            if inQuotes {
                if character == "\"" {
                    let next = text.index(after: index)
                    if next < text.endIndex, text[next] == "\"" {
                        field.append("\"")
                        index = next
                    } else {
                        inQuotes = false
                    }
                } else {
                    field.append(character)
                }
            } else {
                switch character {
                case "\"":
                    inQuotes = true
                case ";":
                    row.append(field)
                    field = ""
                case "\n":
                    row.append(field)
                    if !row.allSatisfy({ $0.isEmpty }) { rows.append(row) }
                    row = []
                    field = ""
                case "\r":
                    break
                default:
                    field.append(character)
                }
            }
            index = text.index(after: index)
        }
        if !field.isEmpty || !row.isEmpty {
            row.append(field)
            if !row.allSatisfy({ $0.isEmpty }) { rows.append(row) }
        }
        return rows
    }
}
