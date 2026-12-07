import Foundation

// MARK: - Zahlensysteme

enum NumberBase: String, CaseIterable, Identifiable {
    case binary = "Binär"
    case decimal = "Dezimal"
    case hex = "Hexadezimal"
    var id: String { rawValue }
    var radix: Int {
        switch self {
        case .binary: return 2
        case .decimal: return 10
        case .hex: return 16
        }
    }
}

enum BaseConverter {
    static func parse(_ text: String, base: NumberBase) -> UInt64? {
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " ", with: "")
            .uppercased()
        guard !cleaned.isEmpty else { return nil }
        let withoutPrefix = cleaned.hasPrefix("0X") ? String(cleaned.dropFirst(2)) : cleaned
        switch base {
        case .binary:
            guard withoutPrefix.allSatisfy({ $0 == "0" || $0 == "1" }) else { return nil }
            return UInt64(withoutPrefix, radix: 2)
        case .decimal:
            guard withoutPrefix.allSatisfy(\.isNumber) else { return nil }
            return UInt64(withoutPrefix)
        case .hex:
            guard withoutPrefix.allSatisfy({ $0.isHexDigit }) else { return nil }
            return UInt64(withoutPrefix, radix: 16)
        }
    }

    static func string(_ value: UInt64, base: NumberBase) -> String {
        let raw = String(value, radix: base.radix, uppercase: base == .hex)
        guard base == .binary else { return raw }
        let padded = String(repeating: "0", count: (4 - raw.count % 4) % 4) + raw
        return stride(from: 0, to: padded.count, by: 4).map { offset -> String in
            let from = padded.index(padded.startIndex, offsetBy: offset)
            let to = padded.index(from, offsetBy: 4)
            return String(padded[from..<to])
        }.joined(separator: " ")
    }

    static func allRepresentations(_ text: String, base: NumberBase) -> [(NumberBase, String)]? {
        guard let value = parse(text, base: base) else { return nil }
        return NumberBase.allCases.map { ($0, string(value, base: $0)) }
    }
}

// MARK: - Größen und Datenraten

enum ByteUnit: String, CaseIterable, Identifiable {
    case byte = "Byte"
    case kilobyte = "KB"
    case megabyte = "MB"
    case gigabyte = "GB"
    case terabyte = "TB"

    var id: String { rawValue }
    var binaryFactor: Double {
        switch self {
        case .byte: return 1
        case .kilobyte: return 1024
        case .megabyte: return 1024 * 1024
        case .gigabyte: return 1024 * 1024 * 1024
        case .terabyte: return 1024 * 1024 * 1024 * 1024
        }
    }
    var decimalFactor: Double {
        switch self {
        case .byte: return 1
        case .kilobyte: return 1000
        case .megabyte: return 1_000_000
        case .gigabyte: return 1_000_000_000
        case .terabyte: return 1_000_000_000_000
        }
    }
}

enum SizeConverter {
    static func convert(_ value: Double, from: ByteUnit, binary: Bool) -> [(ByteUnit, Double)] {
        let bytes = value * (binary ? from.binaryFactor : from.decimalFactor)
        return ByteUnit.allCases.map { unit in
            (unit, bytes / (binary ? unit.binaryFactor : unit.decimalFactor))
        }
    }

    static func bytes(_ value: Double, unit: ByteUnit, binary: Bool) -> Double {
        value * (binary ? unit.binaryFactor : unit.decimalFactor)
    }

    static func humanReadable(_ bytes: Double) -> String {
        let units = ["B", "KB", "MB", "GB", "TB"]
        var value = abs(bytes)
        var index = 0
        while value >= 1024 && index < units.count - 1 {
            value /= 1024
            index += 1
        }
        return String(format: "%.1f %@", bytes < 0 ? -value : value, units[index])
    }

    /// Übertragungsdauer einer Datei in Sekunden.
    static func transferSeconds(fileBytes: Double, rateBitsPerSecond: Double) -> Double? {
        guard rateBitsPerSecond > 0 else { return nil }
        return fileBytes * 8 / rateBitsPerSecond
    }

    /// Kapazität in GB (dezimal) und GiB (binär) für eine Festplatte.
    static func driveCapacity(advertisedGB: Double) -> (decimalBytes: Double, gib: Double, usablePercent: Double) {
        let bytes = advertisedGB * 1_000_000_000
        return (bytes, bytes / 1_073_741_824, bytes / 1_073_741_824 / advertisedGB)
    }
}

// MARK: - RAID

enum RAIDLevel: String, CaseIterable, Identifiable {
    case raid0 = "RAID 0"
    case raid1 = "RAID 1"
    case raid5 = "RAID 5"
    case raid6 = "RAID 6"
    case raid10 = "RAID 10"

    var id: String { rawValue }
    var minimumDisks: Int {
        switch self {
        case .raid0: return 2
        case .raid1: return 2
        case .raid5: return 3
        case .raid6: return 4
        case .raid10: return 4
        }
    }
    var description: String {
        switch self {
        case .raid0: return "Striping – maximale Leistung, keine Redundanz."
        case .raid1: return "Mirroring – vollständige Redundanz, 50 % Kapazität."
        case .raid5: return "Striping mit Parität – eine Platte darf ausfallen."
        case .raid6: return "Doppelte Parität – zwei Platten dürfen ausfallen."
        case .raid10: return "Mirroring und Striping – hohe Leistung und Redundanz."
        }
    }
    var faultTolerance: String {
        switch self {
        case .raid0: return "Keine"
        case .raid1: return "1 Platte (je Mirror)"
        case .raid5: return "1 Platte"
        case .raid6: return "2 Platten"
        case .raid10: return "1 Platte je Mirror"
        }
    }
}

struct RAIDResult {
    var usableBytes: Double
    var totalBytes: Double
    var efficiency: Double
    var note: String
}

enum RAIDCalculator {
    static func calculate(level: RAIDLevel, diskCount: Int, diskSizeGB: Double) -> RAIDResult? {
        guard diskCount >= level.minimumDisks else { return nil }
        let total = Double(diskCount) * diskSizeGB * 1_000_000_000
        let usable: Double
        switch level {
        case .raid0: usable = total
        case .raid1: usable = total / 2
        case .raid5: usable = Double(diskCount - 1) / Double(diskCount) * total
        case .raid6: usable = Double(diskCount - 2) / Double(diskCount) * total
        case .raid10: usable = total / 2
        }
        let note: String
        switch level {
        case .raid0: note = "Ausfall einer Platte führt zum Datenverlust des gesamten Verbunds."
        case .raid1, .raid10: note = "Nur die Hälfte des Speicherplatzes steht zur Verfügung."
        case .raid5, .raid6: note = "Kapazität einer bzw. zweier Platten entfällt auf Paritätsdaten."
        }
        return RAIDResult(usableBytes: usable, totalBytes: total, efficiency: usable / total, note: note)
    }
}

// MARK: - Passwort

enum PasswordGenerator {
    static let lower = "abcdefghijkmnopqrstuvwxyz"
    static let upper = "ABCDEFGHJKLMNPQRSTUVWXYZ"
    static let digits = "23456789"
    static let symbols = "!@#$%&*?+-=_."

    static func generate(length: Int = 20, useUpper: Bool = true, useDigits: Bool = true, useSymbols: Bool = true) -> String {
        var pool = lower
        if useUpper { pool += upper }
        if useDigits { pool += digits }
        if useSymbols { pool += symbols }
        let safeLength = max(6, min(128, length))
        var result = ""
        var generator = SystemRandomNumberGenerator()
        for _ in 0..<safeLength {
            let index = Int.random(in: 0..<pool.count, using: &generator)
            result.append(Array(pool)[index])
        }
        return result
    }

    static func entropyBits(length: Int, poolSize: Int) -> Double {
        Double(length) * log2(Double(max(1, poolSize)))
    }

    static func strength(length: Int, poolSize: Int) -> (label: String, fraction: Double) {
        let bits = entropyBits(length: length, poolSize: poolSize)
        let fraction = min(1, bits / 128)
        let label: String
        switch bits {
        case ..<40: label = "Schwach"
        case 40..<64: label = "Mittel"
        case 64..<90: label = "Stark"
        default: label = "Sehr stark"
        }
        return (label, fraction)
    }
}

// MARK: - JSON & Regex

enum JSONTool {
    static func format(_ input: String) -> Result<String, ToolError> {
        guard let data = input.data(using: .utf8), !input.isEmpty else {
            return .failure(.emptyInput)
        }
        do {
            let object = try JSONSerialization.jsonObject(with: data)
            let pretty = try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
            guard let string = String(data: pretty, encoding: .utf8) else { return .failure(.invalidJSON) }
            return .success(string)
        } catch {
            return .failure(.invalidJSON)
        }
    }

    static func minify(_ input: String) -> Result<String, ToolError> {
        guard let data = input.data(using: .utf8), !input.isEmpty else { return .failure(.emptyInput) }
        do {
            let object = try JSONSerialization.jsonObject(with: data)
            let compact = try JSONSerialization.data(withJSONObject: object, options: [.withoutEscapingSlashes])
            guard let string = String(data: compact, encoding: .utf8) else { return .failure(.invalidJSON) }
            return .success(string)
        } catch {
            return .failure(.invalidJSON)
        }
    }
}

enum ToolError: LocalizedError, Equatable {
    case emptyInput
    case invalidJSON
    case invalidPattern
    case invalidInput

    var errorDescription: String? {
        switch self {
        case .emptyInput: return "Bitte zuerst eine Eingabe machen."
        case .invalidJSON: return "Der Text ist kein gültiges JSON."
        case .invalidPattern: return "Der reguläre Ausdruck ist ungültig."
        case .invalidInput: return "Die Eingabe ist ungültig."
        }
    }
}

struct RegexMatch: Identifiable, Hashable {
    var id = UUID()
    var range: Range<String.Index>
    var text: String
    var groups: [String]
}

enum RegexTool {
    static func matches(pattern: String, in text: String, caseInsensitive: Bool = false) -> Result<[RegexMatch], ToolError> {
        guard !pattern.isEmpty else { return .failure(.invalidPattern) }
        let options: NSRegularExpression.Options = caseInsensitive ? [.caseInsensitive] : []
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else {
            return .failure(.invalidPattern)
        }
        let full = text as NSString
        let results = regex.matches(in: text, range: NSRange(location: 0, length: full.length))
        let matches: [RegexMatch] = results.compactMap { result in
            guard let range = Range(result.range, in: text) else { return nil }
            var groups: [String] = []
            if result.numberOfRanges > 1 {
                for index in 1..<result.numberOfRanges {
                    let groupRange = result.range(at: index)
                    groups.append(groupRange.location == NSNotFound ? "" : full.substring(with: groupRange))
                }
            }
            return RegexMatch(range: range, text: String(text[range]), groups: groups)
        }
        return .success(matches)
    }
}

// MARK: - MAC & ASCII

enum MACTool {
    enum Format: String, CaseIterable, Identifiable {
        case colon = "AA:BB:CC:DD:EE:FF"
        case dash = "AA-BB-CC-DD-EE-FF"
        case dot = "AABB.CCDD.EEFF"
        case plain = "AABBCCDDEEFF"
        var id: String { rawValue }
    }

    static func normalize(_ input: String) -> String? {
        let hex = input.filter(\.isHexDigit).uppercased()
        guard hex.count == 12 else { return nil }
        return hex
    }

    static func format(_ input: String, as format: Format) -> String? {
        guard let hex = normalize(input) else { return nil }
        let pairs = stride(from: 0, to: 12, by: 2).map { offset -> String in
            let start = hex.index(hex.startIndex, offsetBy: offset)
            return String(hex[start..<hex.index(start, offsetBy: 2)])
        }
        switch format {
        case .colon: return pairs.joined(separator: ":")
        case .dash: return pairs.joined(separator: "-")
        case .dot: return stride(from: 0, to: 6, by: 2).map { pairs[$0] + pairs[$0 + 1] }.joined(separator: ".")
        case .plain: return hex
        }
    }

    static func type(_ input: String) -> String? {
        guard let hex = normalize(input) else { return nil }
        let first = UInt32(hex.prefix(2), radix: 16) ?? 0
        if first & 0x01 == 1 { return "Multicast / Broadcast" }
        return "Unicast (lokal verwaltet: \(first & 0x02 == 2 ? "ja" : "nein"))"
    }
}

struct ASCIIEntry: Identifiable, Hashable {
    var id: Int { value }
    let value: Int
    let character: String
    let hex: String
    let binary: String
}

enum ASCIITable {
    static let entries: [ASCIIEntry] = (32...126).map { code in
        let scalar = UnicodeScalar(code)!
        let binary = String(code, radix: 2)
        return ASCIIEntry(
            value: code,
            character: String(scalar),
            hex: String(format: "%02X", code),
            binary: String(repeating: "0", count: max(0, 8 - binary.count)) + binary
        )
    }
}
