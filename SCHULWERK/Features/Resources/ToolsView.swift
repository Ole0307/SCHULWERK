import SwiftUI
import AppKit

struct ToolsView: View {
    @Environment(SchoolStore.self) private var store
    @State private var query = ""
    @State private var selection: ToolID = .subnet

    private var filteredCategories: [(ToolCategory, [ToolDefinition])] {
        let lowered = query.trimmingCharacters(in: .whitespaces).lowercased()
        return ToolCategory.allCases.compactMap { category in
            let tools = ToolCatalog.tools(in: category).filter {
                lowered.isEmpty || $0.name.lowercased().contains(lowered) || $0.summary.lowercased().contains(lowered)
            }
            return tools.isEmpty ? nil : (category, tools)
        }
    }

    var body: some View {
        SWPage(
            title: "IT-Werkzeuge",
            subtitle: "Lokale Rechner und Referenzen für die Ausbildung",
            symbol: "wrench.and.screwdriver.fill",
            tint: .gray
        ) {
            HStack(alignment: .top, spacing: SWSpacing.lg) {
                toolList
                    .frame(width: 252)
                detail
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var toolList: some View {
        VStack(alignment: .leading, spacing: SWSpacing.sm) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                TextField("Werkzeug suchen", text: $query)
                    .textFieldStyle(.plain)
                    .font(SWFont.secondary)
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous).strokeBorder(Color.swStroke))

            if filteredCategories.isEmpty {
                Text("Kein Werkzeug gefunden.")
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, SWSpacing.md)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: SWSpacing.sm) {
                        ForEach(filteredCategories, id: \.0) { category, tools in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(category.rawValue.uppercased())
                                    .font(.system(size: 9, weight: .semibold))
                                    .tracking(0.5)
                                    .foregroundStyle(.tertiary)
                                    .padding(.horizontal, 6)
                                    .padding(.top, 4)
                                ForEach(tools) { tool in
                                    toolRow(tool)
                                }
                            }
                        }
                    }
                    .padding(.bottom, SWSpacing.sm)
                }
                .frame(maxHeight: 640)
            }
        }
        .padding(SWSpacing.sm)
        .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.lg, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: SWRadius.lg, style: .continuous).strokeBorder(Color.swStroke))
    }

    private func toolRow(_ tool: ToolDefinition) -> some View {
        let isSelected = selection == tool.id
        return Button {
            withAnimation(.easeOut(duration: 0.15)) { selection = tool.id }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: tool.symbol)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(isSelected ? Color.white : store.accentColor)
                    .frame(width: 20, height: 20)
                    .background(isSelected ? Color.white.opacity(0.18) : store.accentColor.opacity(0.1), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                Text(tool.name)
                    .font(.system(size: 11.5, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? Color.white : Color.primary)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 5)
            .background(isSelected ? store.accentColor : Color.clear, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var detail: some View {
        let definition = ToolCatalog.definition(for: selection)
        VStack(alignment: .leading, spacing: SWSpacing.md) {
            HStack(spacing: SWSpacing.sm) {
                Image(systemName: definition.symbol)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(store.accentColor)
                    .frame(width: 38, height: 38)
                    .background(store.accentColor.opacity(0.1), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text(definition.name)
                        .font(SWFont.sectionTitle)
                    Text(definition.summary)
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                SWBadge(text: definition.category.rawValue, tint: store.accentColor)
            }

            Group {
                switch selection {
                case .subnet: ToolsSubnetView()
                case .ipv6: ToolsIPv6View()
                case .ports: ToolsPortsView()
                case .osi: ToolsOsiView()
                case .mac: ToolsMACView()
                case .bases: ToolsBaseView()
                case .ascii: ToolsASCIIView()
                case .sizes: ToolsSizeView()
                case .rates: ToolsRateView()
                case .raid: ToolsRAIDView()
                case .storage: ToolsStorageView()
                case .password: ToolsPasswordView()
                case .json: ToolsJSONView()
                case .regex: ToolsRegexView()
                }
            }
            .animation(.easeOut(duration: 0.15), value: selection)
        }
    }
}

// MARK: - Gemeinsame Bausteine

func toolsCopy(_ text: String) {
    let pasteboard = NSPasteboard.general
    pasteboard.clearContents()
    pasteboard.setString(text, forType: .string)
}

struct ToolsCopyButton: View {
    var text: String
    var label: String? = nil
    var compact = false

    var body: some View {
        Button {
            toolsCopy(text)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "doc.on.doc")
                    .font(.system(size: compact ? 9 : 10, weight: .medium))
                if let label {
                    Text(label)
                        .font(.system(size: 10, weight: .medium))
                }
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, compact ? 5 : 7)
            .padding(.vertical, compact ? 2 : 4)
            .background(Color.swInset, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
        }
        .buttonStyle(.plain)
        .help("Kopieren")
    }
}

struct ToolsField: View {
    var label: String
    @Binding var text: String
    var placeholder: String = ""
    var mono = false

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(SWFont.caption)
                .foregroundStyle(.secondary)
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .font(mono ? SWFont.mono : SWFont.body)
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous).strokeBorder(Color.swStroke))
        }
    }
}

struct ToolsResultRow: View {
    var label: String
    var value: String
    var mono = false
    var copyable = true

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: SWSpacing.sm) {
            Text(label)
                .font(SWFont.caption)
                .foregroundStyle(.secondary)
                .frame(width: 150, alignment: .leading)
            Text(value)
                .font(mono ? SWFont.mono : SWFont.body)
                .foregroundStyle(.primary)
                .textSelection(.enabled)
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .leading)
            if copyable {
                ToolsCopyButton(text: value, compact: true)
            }
        }
        .padding(.vertical, 3)
    }
}

struct ToolsMetric: View {
    var label: String
    var value: String
    var copyable = true

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Text(label)
                    .font(SWFont.tiny)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 2)
                if copyable {
                    ToolsCopyButton(text: value, compact: true)
                }
            }
            Text(value)
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundStyle(.primary)
                .textSelection(.enabled)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous)
                .strokeBorder(Color.swStroke.opacity(0.7), lineWidth: 1)
        )
    }
}

struct ToolsErrorBanner: View {
    var message: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 10))
            Text(message)
                .font(SWFont.caption)
            Spacer()
        }
        .foregroundStyle(.orange)
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
    }
}

struct ToolsHint: View {
    var text: String

    var body: some View {
        HStack(alignment: .top, spacing: 5) {
            Image(systemName: "info.circle")
                .font(.system(size: 9, weight: .semibold))
                .padding(.top, 1)
            Text(text)
                .font(SWFont.tiny)
        }
        .foregroundStyle(.tertiary)
    }
}

struct ToolsSegmentedHeader: View {
    var title: String
    var symbol: String
    var tint: Color = .accentColor

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(tint)
            Text(title)
                .font(SWFont.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.top, 2)
    }
}
