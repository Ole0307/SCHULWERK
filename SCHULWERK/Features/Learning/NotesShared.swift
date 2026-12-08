import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - Markdown-Blöcke

enum NotesMarkdownBlock {
    case heading(Int, String)
    case paragraph(String)
    case bullet(String)
    case numbered(Int, String)
    case checklist(Bool, String)
    case quote(String)
    case code(String)
    case table([String], [[String]])
    case image(String, String)
    case divider
}

enum NotesMarkdownParser {
    static func parse(_ text: String) -> [NotesMarkdownBlock] {
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        let lines = normalized.components(separatedBy: "\n")
        var blocks: [NotesMarkdownBlock] = []
        var paragraph: [String] = []
        var index = 0

        func flushParagraph() {
            if !paragraph.isEmpty {
                blocks.append(.paragraph(paragraph.joined(separator: " ")))
                paragraph.removeAll()
            }
        }

        while index < lines.count {
            let raw = lines[index]
            let line = raw.trimmingCharacters(in: .whitespaces)

            if line.hasPrefix("```") {
                flushParagraph()
                index += 1
                var code: [String] = []
                while index < lines.count && !lines[index].trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                    code.append(lines[index])
                    index += 1
                }
                blocks.append(.code(code.joined(separator: "\n")))
                index += 1
                continue
            }

            if line.hasPrefix("|"), line.contains("|"),
               index + 1 < lines.count,
               isTableDivider(lines[index + 1]) {
                flushParagraph()
                let header = tableCells(line)
                var rows: [[String]] = []
                index += 2
                while index < lines.count {
                    let rowLine = lines[index].trimmingCharacters(in: .whitespaces)
                    guard rowLine.hasPrefix("|") else { break }
                    rows.append(tableCells(rowLine))
                    index += 1
                }
                blocks.append(.table(header, rows))
                continue
            }

            if line.isEmpty {
                flushParagraph()
                index += 1
                continue
            }

            if line.hasPrefix("#") {
                let hashes = line.prefix(while: { $0 == "#" }).count
                if hashes <= 6 {
                    let content = line.dropFirst(hashes).trimmingCharacters(in: .whitespaces)
                    if !content.isEmpty {
                        flushParagraph()
                        blocks.append(.heading(min(3, hashes), content))
                        index += 1
                        continue
                    }
                }
            }

            if line == "---" || line == "***" || line == "___" {
                flushParagraph()
                blocks.append(.divider)
                index += 1
                continue
            }

            if line.hasPrefix("![") , let (alt, source) = parseImage(line) {
                flushParagraph()
                blocks.append(.image(alt, source))
                index += 1
                continue
            }

            if line.hasPrefix("- [ ]") || line.hasPrefix("- [x]") || line.hasPrefix("- [X]") {
                flushParagraph()
                let checked = line.lowercased().hasPrefix("- [x]")
                let content = String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces)
                blocks.append(.checklist(checked, content))
                index += 1
                continue
            }

            if line.hasPrefix("- ") || line.hasPrefix("* ") || line.hasPrefix("• ") {
                flushParagraph()
                blocks.append(.bullet(String(line.dropFirst(2))))
                index += 1
                continue
            }

            if line.hasPrefix("> ") {
                flushParagraph()
                blocks.append(.quote(String(line.dropFirst(2))))
                index += 1
                continue
            }

            if let match = numberedPrefix(line) {
                flushParagraph()
                blocks.append(.numbered(match.0, match.1))
                index += 1
                continue
            }

            paragraph.append(line)
            index += 1
        }
        flushParagraph()
        return blocks
    }

    private static func isTableDivider(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.contains("-") else { return false }
        let allowed = CharacterSet(charactersIn: "|-: ")
        return trimmed.unicodeScalars.allSatisfy { allowed.contains($0) }
    }

    private static func tableCells(_ line: String) -> [String] {
        var trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("|") { trimmed.removeFirst() }
        if trimmed.hasSuffix("|") { trimmed.removeLast() }
        return trimmed.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private static func parseImage(_ line: String) -> (String, String)? {
        guard line.hasPrefix("!["), let close = line.firstIndex(of: "]") else { return nil }
        let alt = String(line[line.index(line.startIndex, offsetBy: 2)..<close])
        let rest = line[line.index(after: close)...]
        guard rest.hasPrefix("("), rest.hasSuffix(")") else { return nil }
        let source = String(rest.dropFirst().dropLast())
        return (alt, source)
    }

    private static func numberedPrefix(_ line: String) -> (Int, String)? {
        let digits = line.prefix(while: { $0.isNumber })
        guard !digits.isEmpty, let number = Int(digits) else { return nil }
        let rest = line.dropFirst(digits.count)
        guard rest.hasPrefix(". ") else { return nil }
        return (number, String(rest.dropFirst(2)))
    }
}

// MARK: - Markdown-Darstellung

struct NotesMarkdownView: View {
    let text: String
    var attachmentsDirectory: URL?

    private var blocks: [NotesMarkdownBlock] { NotesMarkdownParser.parse(text) }

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.sm) {
            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text("Keine Inhalte")
                    .font(SWFont.secondary)
                    .foregroundStyle(.tertiary)
            } else {
                let parsedBlocks = blocks
                ForEach(parsedBlocks.indices, id: \.self) { index in
                    blockView(parsedBlocks[index])
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled)
    }

    @ViewBuilder
    private func blockView(_ block: NotesMarkdownBlock) -> some View {
        switch block {
        case let .heading(level, content):
            inlineText(content)
                .font(level == 1 ? .system(size: 21, weight: .bold) : level == 2 ? .system(size: 17, weight: .semibold) : .system(size: 14, weight: .semibold))
                .padding(.top, level == 1 ? SWSpacing.sm : SWSpacing.xxs)
        case let .paragraph(content):
            inlineText(content)
                .font(SWFont.body)
                .fixedSize(horizontal: false, vertical: true)
        case let .bullet(content):
            HStack(alignment: .firstTextBaseline, spacing: SWSpacing.xs) {
                Circle().fill(Color.secondary.opacity(0.55)).frame(width: 4, height: 4).offset(y: -3)
                inlineText(content).font(SWFont.body)
            }
            .padding(.leading, SWSpacing.xxs)
        case let .numbered(number, content):
            HStack(alignment: .firstTextBaseline, spacing: SWSpacing.xs) {
                Text("\(number).")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 16, alignment: .trailing)
                inlineText(content).font(SWFont.body)
            }
        case let .checklist(checked, content):
            HStack(alignment: .firstTextBaseline, spacing: SWSpacing.xs) {
                Image(systemName: checked ? "checkmark.square.fill" : "square")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(checked ? Color.accentColor : Color.secondary)
                inlineText(content)
                    .font(SWFont.body)
                    .foregroundStyle(checked ? Color.secondary : Color.primary)
                    .strikethrough(checked, color: Color.secondary)
            }
        case let .quote(content):
            HStack(alignment: .top, spacing: SWSpacing.sm) {
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(Color.accentColor.opacity(0.5))
                    .frame(width: 3)
                inlineText(content)
                    .font(.system(size: 13, design: .serif))
                    .foregroundStyle(.secondary)
                    .italic()
            }
            .padding(.vertical, 2)
        case let .code(content):
            ScrollView(.horizontal, showsIndicators: false) {
                Text(content)
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(.primary)
                    .padding(SWSpacing.sm)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Color.swInset, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
        case let .table(headers, rows):
            ScrollView(.horizontal, showsIndicators: false) {
                Grid(alignment: .leading, horizontalSpacing: SWSpacing.md, verticalSpacing: SWSpacing.xs) {
                    GridRow {
                        ForEach(headers.indices, id: \.self) { column in
                            Text(headers[column])
                                .font(.system(size: 11, weight: .semibold))
                        }
                    }
                    Divider()
                    ForEach(rows.indices, id: \.self) { rowIndex in
                        GridRow {
                            ForEach(headers.indices, id: \.self) { column in
                                Text(rows[rowIndex].indices.contains(column) ? rows[rowIndex][column] : "")
                                    .font(SWFont.secondary)
                            }
                        }
                    }
                }
                .padding(SWSpacing.sm)
            }
            .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
        case let .image(alt, source):
            NotesMarkdownImage(alt: alt, source: source, attachmentsDirectory: attachmentsDirectory)
        case .divider:
            Divider().padding(.vertical, 2)
        }
    }

    private func inlineText(_ content: String) -> Text {
        if let attributed = try? AttributedString(
            markdown: content,
            options: AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) {
            return Text(attributed)
        }
        return Text(content)
    }
}

struct NotesMarkdownImage: View {
    let alt: String
    let source: String
    var attachmentsDirectory: URL?

    private var url: URL? {
        if source.hasPrefix("http://") || source.hasPrefix("https://") {
            return URL(string: source)
        }
        if source.hasPrefix("/") {
            return URL(fileURLWithPath: source)
        }
        if let attachmentsDirectory {
            return attachmentsDirectory.appendingPathComponent(source)
        }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            if let url, url.isFileURL, let image = NSImage(contentsOf: url) {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 440, maxHeight: 320)
                    .clipShape(RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
            } else if let url, !url.isFileURL {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case let .success(image):
                        image
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: 440, maxHeight: 320)
                            .clipShape(RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
                    default:
                        imagePlaceholder
                    }
                }
            } else {
                imagePlaceholder
            }
            if !alt.isEmpty {
                Text(alt).font(SWFont.caption).foregroundStyle(.tertiary)
            }
        }
    }

    private var imagePlaceholder: some View {
        HStack(spacing: SWSpacing.xs) {
            Image(systemName: "photo")
            Text(alt.isEmpty ? "Bild nicht verfügbar" : alt)
                .font(SWFont.caption)
        }
        .foregroundStyle(.secondary)
        .padding(SWSpacing.sm)
        .background(Color.swInset, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
    }
}

// MARK: - Formularbausteine

struct NotesTextField: View {
    var label: String
    @Binding var text: String
    var placeholder: String = ""
    var width: CGFloat? = 116

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: SWSpacing.sm) {
            Text(label)
                .font(SWFont.caption)
                .foregroundStyle(.secondary)
                .frame(width: width, alignment: .leading)
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .font(SWFont.body)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous).strokeBorder(Color.swStroke))
        }
    }
}

struct NotesMultilineField: View {
    var label: String
    @Binding var text: String
    var placeholder: String = ""
    var minHeight: CGFloat = 74
    var tint: Color = .accentColor

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(SWFont.caption)
                .foregroundStyle(.secondary)
            ZStack(alignment: .topLeading) {
                if text.isEmpty && !placeholder.isEmpty {
                    Text(placeholder)
                        .font(SWFont.body)
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 7)
                        .allowsHitTesting(false)
                }
                TextEditor(text: $text)
                    .font(SWFont.body)
                    .scrollContentBackground(.hidden)
                    .padding(4)
                    .frame(minHeight: minHeight)
            }
            .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous).strokeBorder(tint.opacity(0.35), lineWidth: 1))
        }
    }
}

// MARK: - Anhänge

enum NotesAttachments {
    @MainActor
    static func importFiles(into store: SchoolStore) -> [Attachment] {
        let panel = NSOpenPanel()
        panel.title = "Anhänge auswählen"
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        guard panel.runModal() == .OK else { return [] }
        var result: [Attachment] = []
        for url in panel.urls {
            if let attachment = add(url: url, to: store) {
                result.append(attachment)
            }
        }
        return result
    }

    static func add(url: URL, to store: SchoolStore) -> Attachment? {
        do {
            let manager = FileManager.default
            try manager.createDirectory(at: store.attachmentsDirectory, withIntermediateDirectories: true)
            let ext = url.pathExtension
            let fileName = UUID().uuidString + (ext.isEmpty ? "" : "." + ext)
            let destination = store.attachmentsDirectory.appendingPathComponent(fileName)
            if manager.fileExists(atPath: destination.path) {
                try manager.removeItem(at: destination)
            }
            try manager.copyItem(at: url, to: destination)
            let values = try? destination.resourceValues(forKeys: [.fileSizeKey])
            return Attachment(
                fileName: fileName,
                originalName: url.lastPathComponent,
                byteSize: Int64(values?.fileSize ?? 0)
            )
        } catch {
            store.errorMessage = "Anhang konnte nicht kopiert werden: \(error.localizedDescription)"
            return nil
        }
    }

    static func formattedSize(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
