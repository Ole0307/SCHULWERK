import SwiftUI

// MARK: - Subnetting

struct ToolsSubnetView: View {
    @Environment(SchoolStore.self) private var store
    @State private var input = "192.168.10.25/26"
    @State private var splitPrefix = 28
    @State private var hostsNeeded = "120"

    private var parsed: Result<IPv4Subnet, SubnetError> {
        do {
            return .success(try SubnetCalculator.parse(input: input))
        } catch let error as SubnetError {
            return .failure(error)
        } catch {
            return .failure(.invalidAddress)
        }
    }

    private var subnet: IPv4Subnet? {
        if case .success(let value) = parsed { return value }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.md) {
            SWCard("IPv4-Netz berechnen", symbol: "square.grid.3x3", tint: store.accentColor) {
                ToolsField(label: "IP-Adresse, CIDR oder Maske", text: $input, placeholder: "192.168.10.25/26", mono: true)
                ToolsHint(text: "Beispiele: 192.168.10.25/26 · 10.0.0.1 255.255.255.0 · 172.16.5.4")
                if case .failure(let error) = parsed {
                    ToolsErrorBanner(message: error.errorDescription ?? "Ungültige Eingabe.")
                }
            }

            if let subnet {
                SWCard("Ergebnis", symbol: "checkmark.seal.fill", tint: .green) {
                    HStack(alignment: .top, spacing: SWSpacing.lg) {
                        VStack(spacing: 2) {
                            Text(subnet.cidr)
                                .font(.system(size: 20, weight: .semibold, design: .monospaced))
                            Text("Netzadresse / Präfix")
                                .font(SWFont.tiny)
                                .foregroundStyle(.secondary)
                        }
                        .frame(width: 190, alignment: .leading)

                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: 175), spacing: SWSpacing.xs)],
                            alignment: .leading,
                            spacing: SWSpacing.xs
                        ) {
                            ToolsMetric(label: "Netzadresse", value: subnet.networkString)
                            ToolsMetric(label: "Broadcast", value: subnet.broadcastString)
                            ToolsMetric(label: "Erster Host", value: subnet.firstHostString)
                            ToolsMetric(label: "Letzter Host", value: subnet.lastHostString)
                            ToolsMetric(label: "Nutzbare Hosts", value: "\(subnet.usableHosts)")
                            ToolsMetric(label: "Adressen gesamt", value: "\(subnet.totalAddresses)")
                        }
                    }

                    Divider().opacity(0.5)

                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 175), spacing: SWSpacing.xs)],
                        alignment: .leading,
                        spacing: SWSpacing.xs
                    ) {
                        ToolsMetric(label: "Subnetzmaske", value: subnet.maskString)
                        ToolsMetric(label: "Wildcard", value: subnet.wildcardString)
                        ToolsMetric(label: "CIDR", value: "/\(subnet.prefix)")
                        ToolsMetric(label: "Maske hex", value: subnet.hexMask)
                        ToolsMetric(label: "Klasse", value: subnet.addressClass, copyable: false)
                        ToolsMetric(label: "Typ", value: subnet.isLoopback ? "Loopback" : subnet.isPrivate ? "Privat" : subnet.isMulticast ? "Multicast" : "Öffentlich", copyable: false)
                    }

                    Divider().opacity(0.5)

                    VStack(alignment: .leading, spacing: 4) {
                        ToolsSegmentedHeader(title: "Binäre Darstellung", symbol: "01.square", tint: store.accentColor)
                        ToolsResultRow(label: "IP", value: subnet.binaryAddress, mono: true)
                        ToolsResultRow(label: "Maske", value: subnet.binaryMask, mono: true)
                        ToolsResultRow(label: "Netz", value: subnet.binaryNetwork, mono: true)
                    }
                }

                SWCard("Netz aufteilen", symbol: "square.split.2x2", tint: .indigo) {
                    if subnet.prefix >= 32 {
                        ToolsHint(text: "Ein /32-Netz enthält nur eine Adresse und kann nicht weiter aufgeteilt werden.")
                    } else {
                    HStack(spacing: SWSpacing.lg) {
                        Stepper("Neues Präfix: /\(splitPrefix)", value: $splitPrefix, in: (subnet.prefix + 1)...32)
                            .frame(maxWidth: 260)
                        Spacer()
                        if let subnets = try? SubnetCalculator.split(subnet, into: splitPrefix) {
                            Text("\(subnets.count) Subnetze · je \(subnets.first?.usableHosts ?? 0) Hosts")
                                .font(SWFont.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            Text("Präfix muss größer als /\(subnet.prefix) sein.")
                                .font(SWFont.caption)
                                .foregroundStyle(.orange)
                        }
                    }
                    if let subnets = try? SubnetCalculator.split(subnet, into: splitPrefix) {
                        ScrollView {
                            VStack(spacing: 0) {
                                ForEach(Array(subnets.prefix(64).enumerated()), id: \.offset) { index, item in
                                    HStack(spacing: SWSpacing.sm) {
                                        Text("\(index + 1)")
                                            .font(SWFont.tiny)
                                            .foregroundStyle(.tertiary)
                                            .frame(width: 22, alignment: .leading)
                                        Text(item.cidr)
                                            .font(SWFont.monoSmall)
                                            .textSelection(.enabled)
                                        Spacer()
                                        Text("BC \(item.broadcastString)")
                                            .font(SWFont.monoSmall)
                                            .foregroundStyle(.secondary)
                                        Text("\(item.usableHosts) Hosts")
                                            .font(SWFont.tiny)
                                            .foregroundStyle(.secondary)
                                            .frame(width: 70, alignment: .trailing)
                                    }
                                    .padding(.vertical, 3)
                                    if index < min(subnets.count, 64) - 1 {
                                        Divider().opacity(0.3)
                                    }
                                }
                            }
                        }
                        .frame(maxHeight: 220)
                        ToolsHint(text: "Die ersten 64 Subnetze werden angezeigt. Werte lassen sich markieren und kopieren.")
                    }
                    }
                }

                SWCard("Hostbedarf", symbol: "person.3.fill", tint: .teal) {
                    HStack(alignment: .bottom, spacing: SWSpacing.sm) {
                        ToolsField(label: "Benötigte nutzbare Hosts", text: $hostsNeeded, placeholder: "z. B. 120", mono: true)
                        if let hosts = UInt64(hostsNeeded.filter(\.isNumber)), hosts > 0 {
                            let prefix = SubnetCalculator.prefix(forHostCount: hosts)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("/\(prefix)")
                                    .font(.system(size: 18, weight: .semibold, design: .monospaced))
                                Text(IPv4.mask(forPrefix: prefix) ?? "–")
                                    .font(SWFont.monoSmall)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(width: 160, alignment: .leading)
                            ToolsCopyButton(text: "\(IPv4.mask(forPrefix: prefix) ?? "")")
                        } else {
                            Text("Positive Zahl eingeben")
                                .font(SWFont.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    ToolsHint(text: "Empfohlenes Präfix für \(hostsNeeded) Hosts inklusive Netz- und Broadcastadresse.")
                }
            }
        }
        .onAppear { syncSplitPrefix() }
        .onChange(of: input) { _, _ in syncSplitPrefix() }
    }

    private func syncSplitPrefix() {
        guard case .success(let value) = parsed else { return }
        splitPrefix = min(32, max(value.prefix + 1, value.prefix + 2))
    }
}

// MARK: - IPv6

struct ToolsIPv6View: View {
    @Environment(SchoolStore.self) private var store
    @State private var input = "2001:db8:85a3::8a2e:370:7334/64"

    private var info: (expanded: String, compressed: String, prefix: Int, network: String, type: String)? {
        IPv6.prefixInfo(input)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.md) {
            SWCard("IPv6-Adresse", symbol: "globe", tint: store.accentColor) {
                ToolsField(label: "Adresse, optional mit Präfix", text: $input, placeholder: "2001:db8::1/64", mono: true)
                ToolsHint(text: "Unterstützt „::“-Kurzschreibweise und eingebettete IPv4-Adressen.")
                if info == nil {
                    ToolsErrorBanner(message: "Die IPv6-Adresse ist ungültig.")
                }
            }

            if let info {
                SWCard("Darstellung", symbol: "text.alignleft", tint: .indigo) {
                    ToolsResultRow(label: "Vollständig", value: info.expanded, mono: true)
                    ToolsResultRow(label: "Komprimiert", value: info.compressed, mono: true)
                    ToolsResultRow(label: "Präfixlänge", value: "/\(info.prefix)", mono: true)
                    ToolsResultRow(label: "Netzwerk", value: info.network, mono: true)
                    ToolsResultRow(label: "Adresstyp", value: info.type, copyable: false)
                }
                SWCard("Einordnung", symbol: "info.circle", tint: .teal) {
                    HStack(spacing: SWSpacing.lg) {
                        ipv6Fact("128 Bit", "Adresslänge")
                        ipv6Fact("8 × 16 Bit", "Gruppen")
                        ipv6Fact(info.type, "Bereich")
                    }
                    ToolsHint(text: "IPv6-Adressen werden hexadezimal in acht Gruppen geschrieben. Link-Local beginnt mit fe80::, Unique Local mit fc00::/7.")
                }
            }
        }
    }

    private func ipv6Fact(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value)
                .font(SWFont.bodyStrong)
                .lineLimit(1)
            Text(label)
                .font(SWFont.tiny)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Ports

struct ToolsPortsView: View {
    @Environment(SchoolStore.self) private var store
    @State private var query = ""

    private var filtered: [PortInfo] {
        let lowered = query.lowercased().trimmingCharacters(in: .whitespaces)
        guard !lowered.isEmpty else { return NetworkReference.ports }
        return NetworkReference.ports.filter {
            String($0.port).contains(lowered)
                || $0.service.lowercased().contains(lowered)
                || $0.description.lowercased().contains(lowered)
                || $0.transport.lowercased().contains(lowered)
        }
    }

    var body: some View {
        SWCard("Well-known Ports", symbol: "cable.connector", tint: store.accentColor) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                TextField("Port, Dienst oder Protokoll suchen", text: $query)
                    .textFieldStyle(.plain)
                    .font(SWFont.secondary)
                Spacer()
                Text("\(filtered.count) Einträge")
                    .font(SWFont.tiny)
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous).strokeBorder(Color.swStroke))

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(filtered) { port in
                        HStack(alignment: .top, spacing: SWSpacing.sm) {
                            Text("\(port.port)")
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                .foregroundStyle(store.accentColor)
                                .frame(width: 52, alignment: .trailing)
                            VStack(alignment: .leading, spacing: 1) {
                                HStack(spacing: 5) {
                                    Text(port.service)
                                        .font(SWFont.bodyStrong)
                                    SWBadge(text: port.transport, tint: .secondary)
                                }
                                Text(port.description)
                                    .font(SWFont.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 4)
                            ToolsCopyButton(text: "\(port.port)", compact: true)
                        }
                        .padding(.vertical, 5)
                        Divider().opacity(0.3)
                    }
                }
            }
            .frame(maxHeight: 520)
            if filtered.isEmpty {
                SWEmptyState(symbol: "magnifyingglass", title: "Kein Port gefunden", message: "Kein Eintrag passt zu „\(query)“.")
            }
        }
    }
}

// MARK: - OSI & TCP/IP

struct ToolsOsiView: View {
    @Environment(SchoolStore.self) private var store
    @State private var model = 0
    @State private var expanded: Set<Int> = [7, 4, 3]

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.md) {
            SWCard(symbol: "square.stack.3d.up", tint: store.accentColor) {
                Picker("Modell", selection: $model) {
                    Text("OSI-Modell").tag(0)
                    Text("TCP/IP-Modell").tag(1)
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                if model == 0 {
                    ForEach(Osimodel.osi) { layer in
                        DisclosureGroup(isExpanded: Binding(
                            get: { expanded.contains(layer.number) },
                            set: { isOn in
                                if isOn { expanded.insert(layer.number) } else { expanded.remove(layer.number) }
                            }
                        )) {
                            VStack(alignment: .leading, spacing: 6) {
                                ToolsResultRow(label: "PDU", value: layer.pdu, copyable: false)
                                ToolsResultRow(label: "Protokolle", value: layer.protocols)
                                ToolsResultRow(label: "Geräte", value: layer.devices)
                                Text(layer.summary)
                                    .font(SWFont.caption)
                                    .foregroundStyle(.secondary)
                                    .padding(.top, 2)
                            }
                            .padding(.leading, 4)
                            .padding(.vertical, 4)
                        } label: {
                            HStack(spacing: SWSpacing.sm) {
                                Text("\(layer.number)")
                                    .font(.system(size: 12, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white)
                                    .frame(width: 22, height: 22)
                                    .background(store.accentColor.opacity(0.85), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                                Text(layer.name)
                                    .font(SWFont.bodyStrong)
                                Spacer()
                                Text(layer.pdu)
                                    .font(SWFont.tiny)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        if layer.number > 1 { Divider().opacity(0.4) }
                    }
                } else {
                    ForEach(Osimodel.tcpip) { layer in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(spacing: SWSpacing.sm) {
                                Text("\(layer.number)")
                                    .font(.system(size: 12, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white)
                                    .frame(width: 22, height: 22)
                                    .background(Color.indigo.opacity(0.85), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                                Text(layer.name)
                                    .font(SWFont.bodyStrong)
                                Spacer()
                            }
                            Text(layer.protocols)
                                .font(SWFont.monoSmall)
                                .foregroundStyle(.secondary)
                            Text(layer.summary)
                                .font(SWFont.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 5)
                        if layer.number > 1 { Divider().opacity(0.4) }
                    }
                }
            }
            SWCard("Zuordnung", symbol: "arrow.left.arrow.right", tint: .teal) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("OSI-Schichten 7–5").font(SWFont.bodyStrong)
                    Text("Anwendung, Darstellung, Sitzung → TCP/IP-Anwendungsschicht")
                        .font(SWFont.caption).foregroundStyle(.secondary)
                    Text("OSI-Schichten 4–1").font(SWFont.bodyStrong).padding(.top, 4)
                    Text("Transport, Vermittlung, Sicherung, Bitübertragung → Transport, Internet, Netzzugang")
                        .font(SWFont.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}

// MARK: - MAC

struct ToolsMACView: View {
    @Environment(SchoolStore.self) private var store
    @State private var input = "A4:5E:60:1B:2C:3D"

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.md) {
            SWCard("MAC-Adresse", symbol: "network.badge.shield.half.filled", tint: store.accentColor) {
                ToolsField(label: "Adresse", text: $input, placeholder: "AA:BB:CC:DD:EE:FF", mono: true)
                ToolsHint(text: "Doppelpunkte, Bindestriche und Punkte werden automatisch erkannt.")
                if MACTool.normalize(input) == nil {
                    ToolsErrorBanner(message: "Eine MAC-Adresse benötigt genau 12 Hexadezimalzeichen.")
                }
            }

            if MACTool.normalize(input) != nil {
                SWCard("Formate", symbol: "textformat", tint: .indigo) {
                    ForEach(MACTool.Format.allCases) { format in
                        ToolsResultRow(
                            label: format.rawValue,
                            value: MACTool.format(input, as: format) ?? "–",
                            mono: true
                        )
                    }
                    Divider().opacity(0.5)
                    ToolsResultRow(label: "Adresstyp", value: MACTool.type(input) ?? "–", copyable: false)
                    ToolsResultRow(label: "Normalisiert", value: MACTool.normalize(input) ?? "–", mono: true)
                }
            }
        }
    }
}
