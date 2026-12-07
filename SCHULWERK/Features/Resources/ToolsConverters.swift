import SwiftUI

// MARK: - Zahlensysteme

struct ToolsBaseView: View {
    @Environment(SchoolStore.self) private var store
    @State private var input = "192"
    @State private var base: NumberBase = .decimal

    private var parsed: UInt64? { BaseConverter.parse(input, base: base) }

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.md) {
            SWCard("Umrechnen", symbol: "number.circle", tint: store.accentColor) {
                Picker("Ausgangssystem", selection: $base) {
                    ForEach(NumberBase.allCases) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                ToolsField(label: "Wert", text: $input, placeholder: "Zahl eingeben", mono: true)
                if parsed == nil {
                    ToolsErrorBanner(message: "Der Wert ist keine gültige \(base.rawValue)-Zahl.")
                }
                ToolsHint(text: "Hexadezimale Eingaben dürfen mit 0x beginnen. Binärzahlen werden in Vierergruppen dargestellt.")
            }

            if let parsed {
                SWCard("Ergebnis", symbol: "arrow.left.arrow.right", tint: .indigo) {
                    ForEach(NumberBase.allCases) { system in
                        ToolsResultRow(label: system.rawValue, value: BaseConverter.string(parsed, base: system), mono: true)
                    }
                    Divider().opacity(0.5)
                    ToolsResultRow(label: "Dezimal (Wert)", value: "\(parsed)", mono: true)
                    ToolsResultRow(label: "Bitbedarf", value: "\(max(1, 64 - parsed.leadingZeroBitCount)) Bit", copyable: false)
                    ToolsResultRow(label: "Bytes (minimal)", value: "\(max(1, (64 - parsed.leadingZeroBitCount + 7) / 8)) Byte", copyable: false)
                }
            }
        }
    }
}

// MARK: - ASCII

struct ToolsASCIIView: View {
    @Environment(SchoolStore.self) private var store
    @State private var query = ""

    private var entries: [ASCIIEntry] {
        let lowered = query.lowercased().trimmingCharacters(in: .whitespaces)
        guard !lowered.isEmpty else { return ASCIITable.entries }
        return ASCIITable.entries.filter {
            $0.character.lowercased() == lowered
                || "\($0.value)" == lowered
                || $0.hex.lowercased() == lowered
                || $0.binary == lowered
        }
    }

    var body: some View {
        SWCard("ASCII-Tabelle", symbol: "textformat.abc", tint: store.accentColor) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                TextField("Zeichen, Dezimal, Hex oder Binär", text: $query)
                    .textFieldStyle(.plain)
                    .font(SWFont.secondary)
                Spacer()
                Text("32–126")
                    .font(SWFont.tiny)
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous).strokeBorder(Color.swStroke))

            HStack(spacing: SWSpacing.sm) {
                Text("Zeichen").frame(width: 58, alignment: .leading)
                Text("Dez").frame(width: 40, alignment: .trailing)
                Text("Hex").frame(width: 40, alignment: .trailing)
                Text("Binär").frame(width: 76, alignment: .trailing)
                Spacer()
            }
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(.tertiary)

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(entries) { entry in
                        HStack(spacing: SWSpacing.sm) {
                            Text(entry.character)
                                .font(.system(size: 13, weight: .medium, design: .monospaced))
                                .frame(width: 58, alignment: .leading)
                            Text("\(entry.value)")
                                .font(SWFont.monoSmall)
                                .frame(width: 40, alignment: .trailing)
                            Text(entry.hex)
                                .font(SWFont.monoSmall)
                                .foregroundStyle(store.accentColor)
                                .frame(width: 40, alignment: .trailing)
                            Text(entry.binary)
                                .font(SWFont.monoSmall)
                                .foregroundStyle(.secondary)
                                .frame(width: 76, alignment: .trailing)
                            Spacer()
                            ToolsCopyButton(text: entry.character, compact: true)
                        }
                        .padding(.vertical, 2)
                        Divider().opacity(0.25)
                    }
                }
            }
            .frame(maxHeight: 470)

            if entries.isEmpty {
                SWEmptyState(symbol: "magnifyingglass", title: "Kein Zeichen gefunden", message: "Probiere ein Zeichen, eine Zahl oder einen Hex-Wert.")
            }
        }
    }
}

// MARK: - Größen

struct ToolsSizeView: View {
    @Environment(SchoolStore.self) private var store
    @State private var value = "1"
    @State private var unit: ByteUnit = .gigabyte
    @State private var binary = true

    private var numeric: Double? {
        Double(value.replacingOccurrences(of: ",", with: "."))
    }

    private var results: [(ByteUnit, Double)] {
        guard let numeric else { return [] }
        return SizeConverter.convert(numeric, from: unit, binary: binary)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.md) {
            SWCard("Größe umrechnen", symbol: "arrow.left.arrow.right.square", tint: store.accentColor) {
                HStack(alignment: .bottom, spacing: SWSpacing.sm) {
                    ToolsField(label: "Wert", text: $value, placeholder: "1", mono: true)
                        .frame(width: 180)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Einheit")
                            .font(SWFont.caption)
                            .foregroundStyle(.secondary)
                        Picker("Einheit", selection: $unit) {
                            ForEach(ByteUnit.allCases) { byteUnit in
                                Text(byteUnit.rawValue).tag(byteUnit)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 110)
                    }
                    Spacer()
                    Toggle(binary ? "Binär (1024)" : "Dezimal (1000)", isOn: $binary)
                        .toggleStyle(.switch)
                        .font(SWFont.caption)
                }
                if numeric == nil {
                    ToolsErrorBanner(message: "Bitte eine gültige Zahl eingeben.")
                }
                ToolsHint(text: binary
                          ? "Binäre Umrechnung: 1 KB = 1024 Byte (Kibibyte)."
                          : "Dezimale Umrechnung: 1 KB = 1000 Byte (Herstellerangabe).")
            }

            if numeric != nil {
                SWCard("Ergebnis", symbol: "checkmark.seal.fill", tint: .green) {
                    ForEach(Array(results.enumerated()), id: \.offset) { _, result in
                        ToolsResultRow(
                            label: result.0.rawValue,
                            value: formatted(result.1),
                            mono: true
                        )
                    }
                    Divider().opacity(0.5)
                    if let numeric {
                        let bytes = SizeConverter.bytes(numeric, unit: unit, binary: binary)
                        ToolsResultRow(label: "Bytes", value: String(format: "%.0f", bytes), mono: true)
                        ToolsResultRow(label: "Lesbar", value: SizeConverter.humanReadable(bytes), mono: true)
                        ToolsResultRow(label: "In Bit", value: String(format: "%.0f", bytes * 8), mono: true)
                    }
                }
            }
        }
    }

    private func formatted(_ number: Double) -> String {
        if number == 0 { return "0" }
        if abs(number) >= 1_000_000 {
            return String(format: "%.3e", number)
        }
        return String(format: "%.3f", number)
            .replacingOccurrences(of: ".", with: ",")
            .replacingOccurrences(of: ",000", with: "")
    }
}

// MARK: - Datenraten

struct ToolsRateView: View {
    @Environment(SchoolStore.self) private var store
    @State private var mbps = "100"
    @State private var fileSizeMB = "1500"

    private var rate: Double? { Double(mbps.replacingOccurrences(of: ",", with: ".")) }
    private var fileSize: Double? { Double(fileSizeMB.replacingOccurrences(of: ",", with: ".")) }

    private var seconds: Double? {
        guard let rate, let fileSize, rate > 0, fileSize >= 0 else { return nil }
        return SizeConverter.transferSeconds(fileBytes: fileSize * 1_000_000, rateBitsPerSecond: rate * 1_000_000)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.md) {
            SWCard("Datenrate", symbol: "speedometer", tint: store.accentColor) {
                ToolsField(label: "Übertragungsrate in Mbit/s", text: $mbps, placeholder: "z. B. 100", mono: true)
                if let rate {
                    Divider().opacity(0.5)
                    ToolsResultRow(label: "Mbit/s", value: decimal(rate), mono: true)
                    ToolsResultRow(label: "MB/s (dezimal)", value: decimal(rate / 8), mono: true)
                    ToolsResultRow(label: "MiB/s (binär)", value: decimal(rate * 1_000_000 / 8 / 1_048_576), mono: true)
                    ToolsResultRow(label: "GB pro Stunde", value: decimal(rate * 3600 / 8 / 1000), mono: true)
                } else {
                    ToolsErrorBanner(message: "Bitte eine positive Rate eingeben.")
                }
                ToolsHint(text: "1 Byte = 8 Bit. Netzwerkanbieter rechnen meist dezimal (1 Mbit/s = 1.000.000 Bit/s).")
            }

            SWCard("Übertragungsdauer", symbol: "clock.arrow.circlepath", tint: .indigo) {
                ToolsField(label: "Dateigröße in MB", text: $fileSizeMB, placeholder: "z. B. 1500", mono: true)
                if let seconds, let rate {
                    Divider().opacity(0.5)
                    ToolsResultRow(label: "Dauer", value: duration(seconds), mono: true)
                    ToolsResultRow(label: "Nutzbare Rate", value: "\(decimal(rate / 8)) MB/s", mono: true)
                    ToolsResultRow(label: "Theoretisch", value: "\(decimal(seconds)) Sekunden", mono: true)
                } else {
                    ToolsErrorBanner(message: "Bitte eine gültige Dateigröße eingeben.")
                }
                ToolsHint(text: "Ohne Protokoll-Overhead, Leitungsverluste oder Serverbegrenzung.")
            }
        }
    }

    private func decimal(_ value: Double) -> String {
        String(format: "%.2f", value).replacingOccurrences(of: ".", with: ",")
    }

    private func duration(_ seconds: Double) -> String {
        let total = Int(seconds.rounded())
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let remaining = total % 60
        if hours > 0 { return "\(hours) h \(minutes) min \(remaining) s" }
        if minutes > 0 { return "\(minutes) min \(remaining) s" }
        return "\(remaining) s"
    }
}
