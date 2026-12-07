import SwiftUI

struct GlobalSearchView: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss

    @State private var query = ""
    @State private var results: [SearchHit] = []
    @State private var selectionIndex = 0
    @FocusState private var focused: Bool

    private var grouped: [(AppSection, [SearchHit])] {
        var order: [AppSection] = []
        var map: [AppSection: [SearchHit]] = [:]
        for hit in results {
            if map[hit.section] == nil { order.append(hit.section) }
            map[hit.section, default: []].append(hit)
        }
        return order.map { ($0, map[$0] ?? []) }
    }

    private var flat: [SearchHit] { grouped.flatMap(\.1) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: SWSpacing.sm) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.secondary)
                TextField("Notizen, Fächer, Aufgaben, Dokumente …", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 17, weight: .regular))
                    .focused($focused)
                    .onSubmit { openSelected() }
                    .onExitCommand { dismiss() }
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                }
                Text("⌘K")
                    .font(SWFont.tiny)
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Color.swInset, in: RoundedRectangle(cornerRadius: 4))
            }
            .padding(.horizontal, SWSpacing.lg)
            .padding(.vertical, SWSpacing.md)

            Divider().opacity(0.6)

            if query.trimmingCharacters(in: .whitespaces).isEmpty {
                quickAccess
            } else if flat.isEmpty {
                SWEmptyState(
                    symbol: "magnifyingglass",
                    title: "Keine Treffer",
                    message: "Für „\(query)“ wurden keine Inhalte gefunden."
                )
                .frame(maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: SWSpacing.xs, pinnedViews: [.sectionHeaders]) {
                            ForEach(grouped, id: \.0) { section, hits in
                                Section {
                                    ForEach(Array(hits.enumerated()), id: \.element.id) { _, hit in
                                        resultRow(hit)
                                    }
                                } header: {
                                    Text(section.title.uppercased())
                                        .font(.system(size: 9, weight: .semibold))
                                        .tracking(0.5)
                                        .foregroundStyle(.tertiary)
                                        .padding(.horizontal, SWSpacing.lg)
                                        .padding(.top, SWSpacing.sm)
                                }
                            }
                        }
                        .padding(.vertical, SWSpacing.xs)
                    }
                    .onChange(of: selectionIndex) { _, newValue in
                        if flat.indices.contains(newValue) {
                            withAnimation(.easeOut(duration: 0.12)) {
                                proxy.scrollTo(flat[newValue].id, anchor: .center)
                            }
                        }
                    }
                }
                .frame(maxHeight: .infinity)
            }

            Divider().opacity(0.6)
            HStack(spacing: SWSpacing.md) {
                Label("Öffnen", systemImage: "return")
                Label("Navigieren", systemImage: "arrow.up.arrow.down")
                Label("Schließen", systemImage: "escape")
                Spacer()
                Text("\(flat.count) Treffer")
            }
            .font(SWFont.tiny)
            .foregroundStyle(.tertiary)
            .padding(.horizontal, SWSpacing.lg)
            .padding(.vertical, SWSpacing.xs)
        }
        .frame(width: 680, height: 520)
        .background(Color.swSurface)
        .onChange(of: query) { _, _ in
            results = SearchService.search(query, store: store)
            selectionIndex = 0
        }
        .onAppear { focused = true }
        .onKeyPress(.downArrow) {
            selectionIndex = min(selectionIndex + 1, max(0, flat.count - 1))
            return .handled
        }
        .onKeyPress(.upArrow) {
            selectionIndex = max(0, selectionIndex - 1)
            return .handled
        }
        .onKeyPress(.escape) {
            dismiss()
            return .handled
        }
    }

    private var quickAccess: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SWSpacing.sm) {
                Text("Schnellzugriff")
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: SWSpacing.xs)], spacing: SWSpacing.xs) {
                    ForEach([AppSection.dashboard, .schedule, .tasks, .grades, .notes, .flashcards, .documents, .tools]) { section in
                        Button {
                            app.section = section
                            dismiss()
                        } label: {
                            HStack(spacing: SWSpacing.xs) {
                                Image(systemName: section.symbol)
                                    .foregroundStyle(section.tint)
                                    .frame(width: 18)
                                Text(section.title)
                                    .font(SWFont.body)
                                Spacer()
                                Image(systemName: "arrow.turn.down.right")
                                    .font(.system(size: 9))
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.horizontal, SWSpacing.sm)
                            .padding(.vertical, 8)
                            .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                if !store.data.activities.isEmpty {
                    Text("Zuletzt")
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                        .padding(.top, SWSpacing.sm)
                    ForEach(store.data.activities.prefix(5)) { activity in
                        HStack(spacing: SWSpacing.xs) {
                            Image(systemName: activity.symbol)
                                .font(.system(size: 10))
                                .foregroundStyle(.tertiary)
                            Text(activity.text)
                                .font(SWFont.secondary)
                            Spacer()
                            Text(DateKit.relativeShort(activity.date))
                                .font(SWFont.tiny)
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
            .padding(SWSpacing.lg)
        }
        .frame(maxHeight: .infinity)
    }

    private func resultRow(_ hit: SearchHit) -> some View {
        let index = flat.firstIndex(of: hit) ?? -1
        let isSelected = index == selectionIndex
        return Button {
            selectionIndex = index
            openSelected()
        } label: {
            HStack(spacing: SWSpacing.sm) {
                Image(systemName: hit.symbol)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(hit.section.tint)
                    .frame(width: 22, height: 22)
                    .background(hit.section.tint.opacity(0.1), in: RoundedRectangle(cornerRadius: 6))
                VStack(alignment: .leading, spacing: 1) {
                    Text(hit.title)
                        .font(SWFont.body)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(hit.subtitle)
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Text(hit.section.title)
                    .font(SWFont.tiny)
                    .foregroundStyle(.tertiary)
                Image(systemName: "return")
                    .font(.system(size: 9))
                    .foregroundStyle(.tertiary)
                    .opacity(isSelected ? 1 : 0)
            }
            .padding(.horizontal, SWSpacing.sm)
            .padding(.vertical, 6)
            .background(isSelected ? Color.accentColor.opacity(0.12) : Color.clear, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
            .padding(.horizontal, SWSpacing.sm)
        }
        .buttonStyle(.plain)
        .id(hit.id)
    }

    private func openSelected() {
        guard flat.indices.contains(selectionIndex) else { return }
        let hit = flat[selectionIndex]
        app.section = hit.section
        app.selectedSubjectID = hit.subjectID ?? app.selectedSubjectID
        switch hit.section {
        case .tasks, .homework: app.selectedTaskID = hit.itemID
        case .exams: app.selectedExamID = hit.itemID
        case .notes: app.selectedNoteID = hit.itemID
        case .documents, .pdfTools: app.selectedDocumentID = hit.itemID
        case .flashcards: app.selectedDeckID = hit.itemID
        case .knowledge: app.selectedKnowledgeID = hit.itemID
        case .calendar: app.selectedCalendarDate = hit.itemID == nil ? Date() : store.data.events.first(where: { $0.id == hit.itemID })?.date ?? Date()
        default: break
        }
        dismiss()
    }
}
