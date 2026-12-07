import Foundation

enum SubnetError: LocalizedError, Equatable {
    case invalidAddress
    case invalidMask
    case invalidPrefix
    case invalidNetwork

    var errorDescription: String? {
        switch self {
        case .invalidAddress: return "Die IP-Adresse ist ungültig. Erwartet wird z. B. 192.168.1.10."
        case .invalidMask: return "Die Subnetzmaske ist ungültig. Erwartet wird z. B. 255.255.255.0."
        case .invalidPrefix: return "Das Präfix muss zwischen 0 und 32 liegen."
        case .invalidNetwork: return "Die neue Präfixlänge ist ungültig."
        }
    }
}

enum IPv4 {
    static func parse(_ text: String) -> UInt32? {
        let parts = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return nil }
        var value: UInt32 = 0
        for part in parts {
            guard let octet = UInt32(part), octet <= 255, !part.isEmpty else { return nil }
            value = (value << 8) | octet
        }
        return value
    }

    static func format(_ value: UInt32) -> String {
        "\((value >> 24) & 0xFF).\((value >> 16) & 0xFF).\((value >> 8) & 0xFF).\(value & 0xFF)"
    }

    static func binary(_ value: UInt32) -> String {
        let raw = String(value, radix: 2)
        let padded = String(repeating: "0", count: max(0, 32 - raw.count)) + raw
        return stride(from: 0, to: 32, by: 8).map { start -> String in
            let from = padded.index(padded.startIndex, offsetBy: start)
            let to = padded.index(from, offsetBy: 8)
            return String(padded[from..<to])
        }.joined(separator: ".")
    }

    static func binaryOctets(_ value: UInt32) -> [String] { binary(value).split(separator: ".").map(String.init) }

    static func mask(forPrefix prefix: Int) -> String? {
        guard (0...32).contains(prefix) else { return nil }
        let mask: UInt32 = prefix == 0 ? 0 : UInt32.max << (32 - UInt32(prefix))
        return format(mask)
    }

    static func prefix(fromMask mask: String) -> Int? {
        guard let value = parse(mask) else { return nil }
        let inverted = ~value
        guard inverted & (inverted &+ 1) == 0 else { return nil }
        return value.nonzeroBitCount
    }
}

struct IPv4Subnet: Hashable {
    var address: UInt32
    var prefix: Int

    var maskValue: UInt32 {
        prefix == 0 ? 0 : UInt32.max << (32 - UInt32(prefix))
    }
    var wildcardValue: UInt32 { ~maskValue }
    var networkAddress: UInt32 { address & maskValue }
    var broadcastAddress: UInt32 { networkAddress | wildcardValue }
    var totalAddresses: UInt64 { prefix == 0 ? 4_294_967_296 : (UInt64(1) << UInt64(32 - prefix)) }

    var usableHosts: UInt64 {
        switch prefix {
        case 31: return 2
        case 32: return 1
        default: return totalAddresses - 2
        }
    }

    var firstHost: UInt32? {
        prefix >= 31 ? networkAddress : networkAddress + 1
    }

    var lastHost: UInt32? {
        prefix >= 31 ? broadcastAddress : broadcastAddress - 1
    }

    var addressString: String { IPv4.format(address) }
    var networkString: String { IPv4.format(networkAddress) }
    var broadcastString: String { IPv4.format(broadcastAddress) }
    var firstHostString: String { firstHost.map(IPv4.format) ?? "–" }
    var lastHostString: String { lastHost.map(IPv4.format) ?? "–" }
    var maskString: String { IPv4.format(maskValue) }
    var wildcardString: String { IPv4.format(wildcardValue) }
    var cidr: String { "\(networkString)/\(prefix)" }
    var binaryAddress: String { IPv4.binary(address) }
    var binaryMask: String { IPv4.binary(maskValue) }
    var binaryNetwork: String { IPv4.binary(networkAddress) }
    var binaryBroadcast: String { IPv4.binary(broadcastAddress) }
    var hexMask: String { String(format: "0x%08X", maskValue) }

    var addressClass: String {
        switch (address >> 24) & 0xFF {
        case 1...126: return "Klasse A"
        case 128...191: return "Klasse B"
        case 192...223: return "Klasse C"
        case 224...239: return "Klasse D (Multicast)"
        case 240...255: return "Klasse E (Reserviert)"
        default: return "Reserviert"
        }
    }

    var isPrivate: Bool {
        let first = (address >> 24) & 0xFF
        let second = (address >> 16) & 0xFF
        return first == 10
            || (first == 172 && (16...31).contains(second))
            || (first == 192 && second == 168)
    }

    var isLoopback: Bool { (address >> 24) == 127 }
    var isMulticast: Bool { (address >> 28) == 0xE }
    var subnetBits: Int { prefix }
    var hostBits: Int { 32 - prefix }
    var hostRangeDescription: String { "\(firstHostString) – \(lastHostString)" }
}

enum SubnetCalculator {
    static func calculate(address: String, prefix: Int) throws -> IPv4Subnet {
        guard let value = IPv4.parse(address) else { throw SubnetError.invalidAddress }
        guard (0...32).contains(prefix) else { throw SubnetError.invalidPrefix }
        return IPv4Subnet(address: value, prefix: prefix)
    }

    static func calculate(address: String, mask: String) throws -> IPv4Subnet {
        guard let prefix = IPv4.prefix(fromMask: mask) else { throw SubnetError.invalidMask }
        return try calculate(address: address, prefix: prefix)
    }

    /// Akzeptiert „10.0.0.1/24“, „10.0.0.1 255.255.255.0“ oder nur eine Adresse.
    static func parse(input: String, fallbackPrefix: Int = 24) throws -> IPv4Subnet {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw SubnetError.invalidAddress }
        if trimmed.contains("/") {
            let parts = trimmed.split(separator: "/")
            guard parts.count == 2, let prefix = Int(parts[1]) else { throw SubnetError.invalidPrefix }
            return try calculate(address: String(parts[0]), prefix: prefix)
        }
        let pieces = trimmed.split(separator: " ").map(String.init).filter { !$0.isEmpty }
        if pieces.count == 2 { return try calculate(address: pieces[0], mask: pieces[1]) }
        guard let value = IPv4.parse(trimmed), (0...32).contains(fallbackPrefix) else {
            throw SubnetError.invalidAddress
        }
        return IPv4Subnet(address: value, prefix: fallbackPrefix)
    }

    static func split(_ subnet: IPv4Subnet, into newPrefix: Int) throws -> [IPv4Subnet] {
        guard newPrefix >= subnet.prefix, newPrefix <= 32 else { throw SubnetError.invalidNetwork }
        let count = 1 << (newPrefix - subnet.prefix)
        guard count <= 1024 else { throw SubnetError.invalidNetwork }
        let size = UInt64(1) << UInt64(32 - newPrefix)
        return (0..<count).map { index in
            IPv4Subnet(address: subnet.networkAddress &+ UInt32(UInt64(index) * size), prefix: newPrefix)
        }
    }

    static func prefix(forHostCount hosts: UInt64) -> Int {
        var hostBits = 0
        var capacity: UInt64 = 0
        while capacity < hosts + 2 && hostBits < 31 {
            hostBits += 1
            capacity = UInt64(1) << UInt64(hostBits)
        }
        return 32 - hostBits
    }
}

// MARK: - IPv6

enum IPv6 {
    /// Erweitert eine Adresse auf acht vierstellige Gruppen.
    static func expand(_ text: String) -> String? {
        var address = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard address.contains(":") else { return nil }
        if address.contains(".") {
            guard let lastColon = address.lastIndex(of: ":"),
                  let v4 = IPv4.parse(String(address[address.index(after: lastColon)...])) else { return nil }
            address = String(address[..<lastColon]) + ":" + String(format: "%x:%x", (v4 >> 16) & 0xFFFF, v4 & 0xFFFF)
        }
        let halves = address.components(separatedBy: "::")
        guard halves.count <= 2 else { return nil }
        let left = halves[0].isEmpty ? [] : halves[0].split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        let right: [String]
        if halves.count == 2 {
            right = halves[1].isEmpty ? [] : halves[1].split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        } else {
            right = []
        }
        let missing = 8 - left.count - right.count
        guard missing >= 0 else { return nil }
        let groups = left + Array(repeating: "0", count: missing) + right
        guard groups.count == 8 else { return nil }
        var normalized: [String] = []
        for group in groups {
            guard let value = UInt16(group.isEmpty ? "0" : group, radix: 16) else { return nil }
            normalized.append(String(format: "%04x", value))
        }
        return normalized.joined(separator: ":")
    }

    static func compress(_ text: String) -> String? {
        guard let expanded = expand(text) else { return nil }
        let groups = expanded.split(separator: ":").map { group -> String in
            let stripped = group.drop(while: { $0 == "0" })
            return stripped.isEmpty ? "0" : String(stripped)
        }
        var bestStart = -1
        var bestLength = 0
        var index = 0
        while index < groups.count {
            if groups[index] == "0" {
                var length = 0
                var probe = index
                while probe < groups.count && groups[probe] == "0" {
                    length += 1
                    probe += 1
                }
                if length > bestLength {
                    bestLength = length
                    bestStart = index
                }
                index = probe
            } else {
                index += 1
            }
        }
        var result = groups
        if bestLength > 1 {
            result.replaceSubrange(bestStart..<(bestStart + bestLength), with: ["::"])
            var joined = result.joined(separator: ":")
            while joined.contains(":::") { joined = joined.replacingOccurrences(of: ":::", with: "::") }
            return joined
        }
        return groups.joined(separator: ":")
    }

    static func prefixInfo(_ input: String) -> (expanded: String, compressed: String, prefix: Int, network: String, type: String)? {
        let parts = input.split(separator: "/")
        guard parts.count <= 2, let expanded = expand(String(parts[0])) else { return nil }
        let prefix = parts.count == 2 ? Int(parts[1]) : 64
        guard let prefix, (0...128).contains(prefix) else { return nil }
        let compressed = compress(expanded) ?? expanded
        let network = networkAddress(expanded, prefix: prefix)
        let type = expanded.hasPrefix("fe80") ? "Link-Local"
            : (expanded.hasPrefix("fc") || expanded.hasPrefix("fd")) ? "Unique Local"
            : expanded.hasPrefix("ff") ? "Multicast"
            : expanded == String(repeating: "0", count: 4) + ":0000:0000:0000:0000:0000:0000:0001" ? "Loopback"
            : "Global Unicast"
        return (expanded, compressed, prefix, network, type)
    }

    /// Setzt alle Bits hinter dem Präfix auf 0 und formatiert als acht Gruppen.
    static func networkAddress(_ expanded: String, prefix: Int) -> String {
        let nibbles = Array(expanded.replacingOccurrences(of: ":", with: ""))
        guard nibbles.count == 32 else { return expanded }
        var result = Array(repeating: Character("0"), count: 32)
        let fullNibbles = prefix / 4
        for index in 0..<min(fullNibbles, 32) { result[index] = nibbles[index] }
        let remainder = prefix % 4
        if remainder > 0 && fullNibbles < 32 {
            let value = UInt8(String(nibbles[fullNibbles]), radix: 16) ?? 0
            let mask: UInt8 = [0, 0x8, 0xC, 0xE][remainder]
            result[fullNibbles] = Character(String(value & mask, radix: 16))
        }
        let text = String(result)
        return stride(from: 0, to: 32, by: 4).map { offset -> String in
            let from = text.index(text.startIndex, offsetBy: offset)
            return String(text[from..<text.index(from, offsetBy: 4)])
        }.joined(separator: ":")
    }
}
