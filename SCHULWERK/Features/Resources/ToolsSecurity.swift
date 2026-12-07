import SwiftUI

// MARK: - RAID

struct ToolsRAIDView: View {
    @Environment(SchoolStore.self) private var store
    @State private var level: RAIDLevel = .raid5
    @State private var diskCount = 4
    @State private var diskSize = "4"

    private var sizeGB: Double? { Double(diskSize.replacingOccurrences(of: ",", with: ".")) }
    private var result: RAIDResult? {
        guard let sizeGB else { return nil }
        return RAIDCalculator.calculate(level: level, diskCount: diskCount, diskSizeGB: sizeGB)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.md) {
            SWCard("RAID-Verbund", symbol: "externaldrive.badge.checkmark", tint: store.accentColor) {
                Picker("RAID-Level", selection: $level) {
                    ForEach(RAIDLevel.allCases) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                Text(level.description)
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)

                HStack(alignment: .bottom, spacing: SWSpacing.lg) {
                    Stepper("Platten: \(diskCount)", value: $diskCount, in: 1...24)
                        .frame(maxWidth: 190)
                    ToolsField(label: "Größe je Platte (GB)", text: $diskSize, placeholder: "4", mono: true)
                        .frame(width: 190)
                    Spacer()
                    Text("min. \(level.minimumDisks) Platten")
                        .font(SWFont.tiny)
                        .foregroundStyle(.tertiary)
                }

                if diskCount < level.minimumDisks {
                    ToolsErrorBanner(message: "\(level.rawValue) benötigt mindestens \(level.minimumDisks) Platten.")
                } else if sizeGB == nil {
                    ToolsErrorBanner(message: "Bitte eine gültige Plattengröße eingeben.")
                }
            }

            if let result, diskCount >= level.minimumDisks {
                SWCard("Kapazität", symbol: "chart.pie.fill", tint: .green) {
                    HStack(spacing: SWSpacing.md) {
                        SWStatTile(label: "Nutzbar", value: SizeConverter.humanReadable(result.usableBytes), note: "netto", symbol: "internaldrive", tint: .green)
                        SWStatTile(label: "Brutto", value: SizeConverter.humanReadable(result.totalBytes), note: "\(diskCount) Platten", symbol: "square.stack.3d.up", tint: .secondary)
                        SWStatTile(label: "Effizienz", value: "\(Int((result.efficiency * 100).rounded())) %", note: level.rawValue, symbol: "percent", tint: .indigo)
                    }
                    Divider().opacity(0.5)
                    ToolsResultRow(label: "Ausfallsicherheit", value: level.faultTolerance, copyable: false)
                    Text(result.note)
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

// MARK: - Speicherplatz

struct ToolsStorageView: View {
    @Environment(SchoolStore.self) private var store
    @State private var advertised = "512"
    @State private var fileSize = "8"

    private var advertisedGB: Double? { Double(advertised.replacingOccurrences(of: ",", with: ".")) }
    private var fileSizeMB: Double? { Double(fileSize.replacingOccurrences(of: ",", with: ".")) }

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.md) {
            SWCard("Laufwerkskapazität", symbol: "internaldrive", tint: store.accentColor) {
                ToolsField(label: "Herstellerangabe in GB", text: $advertised, placeholder: "z. B. 512", mono: true)
                if let advertisedGB {
                    let capacity = SizeConverter.driveCapacity(advertisedGB: advertisedGB)
                    Divider().opacity(0.5)
                    ToolsResultRow(label: "Dezimal", value: SizeConverter.humanReadable(capacity.decimalBytes), mono: true)
                    ToolsResultRow(label: "Binär (GiB)", value: String(format: "%.1f GiB", capacity.gib), mono: true)
                    ToolsResultRow(label: "Anzeige-Anteil", value: String(format: "%.1f %% der Angabe", capacity.usablePercent * 100), copyable: false)
                    ToolsHint(text: "Betriebssysteme zeigen binäre Einheiten an. Eine „512-GB“-SSD erscheint daher als ca. 476 GiB.")
                } else {
                    ToolsErrorBanner(message: "Bitte eine gültige Kapazität eingeben.")
                }
            }

            SWCard("Dateimenge abschätzen", symbol: "doc.on.doc", tint: .indigo) {
                HStack(alignment: .bottom, spacing: SWSpacing.sm) {
                    ToolsField(label: "Ø Dateigröße in MB", text: $fileSize, placeholder: "z. B. 8", mono: true)
                        .frame(width: 200)
                    if let advertisedGB, let fileSizeMB, fileSizeMB > 0 {
                        let bytes = advertisedGB * 1_000_000_000
                        let count = Int(bytes / (fileSizeMB * 1_000_000))
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(count.formatted())")
                                .font(.system(size: 20, weight: .semibold, design: .rounded))
                            Text("Dateien auf dem Laufwerk")
                                .font(SWFont.tiny)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                }
                ToolsHint(text: "Rechnerische Obergrenze ohne Dateisystem-Overhead, Reserven oder andere Daten.")
            }
        }
    }
}

// MARK: - Passwort

struct ToolsPasswordView: View {
    @Environment(SchoolStore.self) private var store
    @State private var length: Double = 20
    @State private var useUpper = true
    @State private var useDigits = true
    @State private var useSymbols = true
    @State private var generated = ""

    private var lengthValue: Int { Int(length) }

    private var poolSize: Int {
        var size = PasswordGenerator.lower.count
        if useUpper { size += PasswordGenerator.upper.count }
        if useDigits { size += PasswordGenerator.digits.count }
        if useSymbols { size += PasswordGenerator.symbols.count }
        return size
    }

    private var strength: (label: String, fraction: Double) {
        PasswordGenerator.strength(length: lengthValue, poolSize: poolSize)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.md) {
            SWCard("Passwort erzeugen", symbol: "key.fill", tint: store.accentColor) {
                HStack(spacing: SWSpacing.sm) {
                    Text(generated.isEmpty ? "–" : generated)
                        .font(.system(size: 18, weight: .medium, design: .monospaced))
                        .textSelection(.enabled)
                        .lineLimit(2)
                        .minimumScaleFactor(0.6)
                    Spacer()
                    ToolsCopyButton(text: generated, label: "Kopieren")
                    Button {
                        regenerate()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .buttonStyle(SWSecondaryButtonStyle())
                }
                .padding(SWSpacing.sm)
                .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous).strokeBorder(Color.swStroke))

                HStack {
                    Text("Stärke: \(strength.label)")
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(Int(entropy.rounded())) Bit Entropie")
                        .font(SWFont.tiny)
                        .foregroundStyle(.tertiary)
                }
                SWProgressBar(value: strength.fraction, tint: strengthColor, height: 5)

                HStack(spacing: SWSpacing.md) {
                    Text("Länge: \(lengthValue)")
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                        .frame(width: 80, alignment: .leading)
                    Slider(value: $length, in: 8...64, step: 1)
                }
                HStack(spacing: SWSpacing.lg) {
                    Toggle("Großbuchstaben", isOn: $useUpper)
                    Toggle("Ziffern", isOn: $useDigits)
                    Toggle("Sonderzeichen", isOn: $useSymbols)
                }
                .toggleStyle(.checkbox)
                .font(SWFont.caption)
                ToolsHint(text: "Das Passwort wird ausschließlich lokal im Arbeitsspeicher erzeugt und nirgends gespeichert.")
            }
        }
        .onAppear { regenerate() }
        .onChange(of: length) { _, _ in regenerate() }
        .onChange(of: useUpper) { _, _ in regenerate() }
        .onChange(of: useDigits) { _, _ in regenerate() }
        .onChange(of: useSymbols) { _, _ in regenerate() }
    }

    private var entropy: Double {
        PasswordGenerator.entropyBits(length: lengthValue, poolSize: poolSize)
    }

    private var strengthColor: Color {
        switch strength.fraction {
        case ..<0.35: return .red
        case 0.35..<0.6: return .orange
        case 0.6..<0.85: return .yellow
        default: return .green
        }
    }

    private func regenerate() {
        generated = PasswordGenerator.generate(
            length: lengthValue,
            useUpper: useUpper,
            useDigits: useDigits,
            useSymbols: useSymbols
        )
    }
}

// MARK: - JSON

struct ToolsJSONView: View {
    @Environment(SchoolStore.self) private var store
    @State private var input = "{\"schule\":\"SCHULWERK\",\"faecher\":[\"Netzwerktechnik\",\"IT-Sicherheit\"],\"aktiv\":true}"
    @State private var output = ""
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.md) {
            SWCard("JSON prüfen & formatieren", symbol: "curlybraces", tint: store.accentColor) {
                editor("Eingabe", text: $input, editable: true)
                HStack(spacing: SWSpacing.xs) {
                    Button("Formatieren") { format(pretty: true) }
                        .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
                    Button("Minifizieren") { format(pretty: false) }
                        .buttonStyle(SWSecondaryButtonStyle())
                    Button("Leeren") {
                        input = ""
                        output = ""
                        error = nil
                    }
                    .buttonStyle(SWSecondaryButtonStyle())
                    Spacer()
                    ToolsCopyButton(text: output, label: "Ergebnis kopieren")
                }
                if let error {
                    ToolsErrorBanner(message: error)
                }
            }

            if !output.isEmpty {
                SWCard("Ergebnis", symbol: "checkmark.seal.fill", tint: .green) {
                    ScrollView([.vertical, .horizontal]) {
                        Text(output)
                            .font(SWFont.monoSmall)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(SWSpacing.sm)
                    }
                    .frame(maxHeight: 320)
                    .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous).strokeBorder(Color.swStroke))
                    HStack {
                        Text("\(output.count) Zeichen · \(output.utf8.count) Byte")
                            .font(SWFont.tiny)
                            .foregroundStyle(.tertiary)
                        Spacer()
                        Button("In Eingabe übernehmen") {
                            input = output
                        }
                        .font(SWFont.caption)
                        .buttonStyle(.link)
                    }
                }
            }
        }
    }

    private func editor(_ label: String, text: Binding<String>, editable: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(SWFont.caption)
                .foregroundStyle(.secondary)
            TextEditor(text: text)
                .font(SWFont.monoSmall)
                .scrollContentBackground(.hidden)
                .disabled(!editable)
                .frame(height: 140)
                .padding(6)
                .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous).strokeBorder(Color.swStroke))
        }
    }

    private func format(pretty: Bool) {
        error = nil
        let result = pretty ? JSONTool.format(input) : JSONTool.minify(input)
        switch result {
        case .success(let text):
            output = text
        case .failure(let toolError):
            error = toolError.errorDescription
            output = ""
        }
    }
}

// MARK: - Regex

struct ToolsRegexView: View {
    @Environment(SchoolStore.self) private var store
    @State private var pattern = #"(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})"#
    @State private var text = "Server 192.168.10.25 und Gateway 192.168.10.1"
    @State private var caseInsensitive = true

    private var result: Result<[RegexMatch], ToolError> {
        RegexTool.matches(pattern: pattern, in: text, caseInsensitive: caseInsensitive)
    }

    private var matches: [RegexMatch] {
        if case .success(let values) = result { return values }
        return []
    }

    private var errorMessage: String? {
        if case .failure(let error) = result { return error.errorDescription }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.md) {
            SWCard("Regulärer Ausdruck", symbol: "text.magnifyingglass", tint: store.accentColor) {
                ToolsField(label: "Muster", text: $pattern, placeholder: "z. B. \\d+", mono: true)
                HStack(spacing: SWSpacing.sm) {
                    Toggle("Groß-/Kleinschreibung ignorieren", isOn: $caseInsensitive)
                        .toggleStyle(.checkbox)
                        .font(SWFont.caption)
                    Spacer()
                    Text("\(matches.count) Treffer")
                        .font(SWFont.caption)
                        .foregroundStyle(matches.isEmpty ? Color.secondary : Color.green)
                }
                if let errorMessage {
                    ToolsErrorBanner(message: errorMessage)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text("Testtext")
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                    TextEditor(text: $text)
                        .font(SWFont.monoSmall)
                        .scrollContentBackground(.hidden)
                        .frame(height: 100)
                        .padding(6)
                        .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous).strokeBorder(Color.swStroke))
                }
                HStack(spacing: SWSpacing.xs) {
                    Text("Beispiele:")
                        .font(SWFont.tiny)
                        .foregroundStyle(.tertiary)
                    preset("IPv4", #"(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})"#)
                    preset("E-Mail", #"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"#)
                    preset("Datum", #"\b\d{1,2}\.\d{1,2}\.\d{4}\b"#)
                    preset("MAC", #"([0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}"#)
                }
            }

            SWCard("Treffer", symbol: "highlighter", tint: .indigo) {
                if matches.isEmpty && errorMessage == nil {
                    SWEmptyState(symbol: "text.magnifyingglass", title: "Keine Treffer", message: "Passe Muster oder Testtext an.")
                } else {
                    highlightedPreview
                        .padding(SWSpacing.sm)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous).strokeBorder(Color.swStroke))

                    ForEach(Array(matches.enumerated()), id: \.element.id) { index, match in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text("#\(index + 1)")
                                    .font(SWFont.tiny)
                                    .foregroundStyle(.tertiary)
                                    .frame(width: 28, alignment: .leading)
                                Text(match.text)
                                    .font(SWFont.monoSmall)
                                    .textSelection(.enabled)
                                Spacer()
                                ToolsCopyButton(text: match.text, compact: true)
                            }
                            if !match.groups.isEmpty {
                                Text("Gruppen: " + match.groups.enumerated().map { "\($0.offset + 1) = \($0.element)" }.joined(separator: " · "))
                                    .font(SWFont.tiny)
                                    .foregroundStyle(.secondary)
                                    .padding(.leading, 28)
                                    .textSelection(.enabled)
                            }
                        }
                        .padding(.vertical, 3)
                        if index < matches.count - 1 { Divider().opacity(0.3) }
                    }
                }
            }
        }
    }

    private var highlightedPreview: Text {
        guard !matches.isEmpty else { return Text(text) }
        var output = Text("")
        var cursor = text.startIndex
        for match in matches {
            if match.range.lowerBound > cursor {
                output = output + Text(String(text[cursor..<match.range.lowerBound]))
            }
            output = output + Text(match.text).bold().foregroundColor(store.accentColor).underline()
            cursor = match.range.upperBound
        }
        if cursor < text.endIndex {
            output = output + Text(String(text[cursor...]))
        }
        return output
    }

    private func preset(_ label: String, _ value: String) -> some View {
        Button(label) {
            pattern = value
        }
        .font(SWFont.tiny)
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(Color.swInset, in: Capsule())
    }
}
