import SwiftUI

struct HolidaysView: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app

    @State private var editorPresented = false
    @State private var editingHoliday: SchoolHoliday?

    private var upcoming: [SchoolHoliday] {
        store.data.holidays
            .filter { $0.end >= DateKit.startOfDay(Date()) }
            .sorted { $0.start < $1.start }
    }

    private var past: [SchoolHoliday] {
        store.data.holidays
            .filter { $0.end < DateKit.startOfDay(Date()) }
            .sorted { $0.start > $1.start }
    }

    private var todayHoliday: SchoolHoliday? {
        DateKit.activeHoliday(on: Date(), holidays: store.data.holidays)
    }

    var body: some View {
        SWPage(
            title: "Ferien & Feiertage",
            subtitle: "Unterrichtsfreie Tage manuell pflegen",
            symbol: "beach.umbrella.fill",
            tint: .orange
        ) {
            statusCard
            statRow

            HStack(spacing: SWSpacing.sm) {
                Button {
                    editingHoliday = nil
                    editorPresented = true
                } label: {
                    Label("Ferientag hinzufügen", systemImage: "plus")
                }
                .buttonStyle(SWPrimaryButtonStyle(tint: .orange))
                Spacer()
                Text("Keine offiziellen Termine werden automatisch geladen.")
                    .font(SWFont.tiny)
                    .foregroundStyle(.tertiary)
            }

            holidaySection(title: "Anstehend", holidays: upcoming, emptyText: "Keine anstehenden Ferien oder Feiertage eingetragen.")
            holidaySection(title: "Vergangen", holidays: past, emptyText: "Noch keine vergangenen Ferientage.")

            SWCard("Hinweis zur Pflege") {
                HStack(alignment: .top, spacing: SWSpacing.xs) {
                    Image(systemName: "info.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.orange)
                    Text("Ferien- und Feiertagstermine unterscheiden sich je nach Bundesland und Schuljahr. Trage sie deshalb selbst ein – SCHULWERK erfindet keine offiziellen Daten. Berufsschultage, Anwesenheit und Schulwochen berücksichtigen deine Einträge automatisch.")
                        .font(SWFont.secondary)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .sheet(isPresented: $editorPresented) {
            HolidayEditorSheet(holiday: editingHoliday)
                .environment(store)
                .environment(app)
        }
    }

    // MARK: - Status

    private var statusCard: some View {
        SWCard(padding: SWSpacing.lg) {
            HStack(spacing: SWSpacing.md) {
                ZStack {
                    RoundedRectangle(cornerRadius: SWRadius.md, style: .continuous)
                        .fill(statusTint.opacity(0.12))
                    Image(systemName: statusSymbol)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(statusTint)
                }
                .frame(width: 52, height: 52)

                VStack(alignment: .leading, spacing: 3) {
                    Text(statusTitle)
                        .font(SWFont.sectionTitle)
                    Text(statusDetail)
                        .font(SWFont.secondary)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer()

                if let next = upcoming.first {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("Nächste Ferien")
                            .font(SWFont.tiny)
                            .foregroundStyle(.tertiary)
                        Text(next.name)
                            .font(SWFont.bodyStrong)
                            .lineLimit(1)
                        Text(DateKit.relativeShort(next.start))
                            .font(SWFont.caption)
                            .foregroundStyle(.orange)
                    }
                }
            }
        }
    }

    private var statusTint: Color {
        if todayHoliday != nil { return .orange }
        if DateKit.isSchoolDay(Date(), weekdays: store.schoolWeekdays, holidays: store.data.holidays) { return store.accentColor }
        return .secondary
    }

    private var statusSymbol: String {
        if let holiday = todayHoliday { return holiday.kind.symbol }
        if store.isSchoolDay(Date()) { return "building.columns.fill" }
        return "moon.stars.fill"
    }

    private var statusTitle: String {
        if let holiday = todayHoliday { return "Heute ist frei: \(holiday.name)" }
        if store.isSchoolDay(Date()) { return "Heute ist Berufsschule" }
        if DateKit.weekdayNumber(Date()) >= 6 { return "Heute ist Wochenende" }
        return "Heute ist kein Berufsschultag"
    }

    private var statusDetail: String {
        if let holiday = todayHoliday {
            return "\(holiday.kind.title) · \(DateKit.format(holiday.start)) – \(DateKit.format(holiday.end))"
        }
        if store.isSchoolDay(Date()) {
            let count = store.todayLessons.count
            return count == 1 ? "1 Unterrichtsstunde eingetragen." : "\(count) Unterrichtsstunden eingetragen."
        }
        return "Genieße den freien Tag – oder pflege deine Aufgaben."
    }

    private var statRow: some View {
        HStack(spacing: SWSpacing.sm) {
            SWStatTile(
                label: "Eingetragene Zeiträume",
                value: "\(store.data.holidays.count)",
                note: "Ferien, Feiertage & freie Tage",
                symbol: "calendar.badge.plus",
                tint: .orange
            )
            SWStatTile(
                label: "Freie Tage gesamt",
                value: "\(store.data.holidays.reduce(0) { $0 + $1.dayCount })",
                note: "laut deiner Einträge",
                symbol: "sun.max.fill",
                tint: .yellow
            )
            SWStatTile(
                label: "Nächste Ferien",
                value: upcoming.first.map { DateKit.relativeShort($0.start) } ?? "–",
                note: upcoming.first.map { "\($0.name) · \($0.dayCount) Tage" } ?? "Keine Einträge",
                symbol: "airplane",
                tint: .pink
            )
            SWStatTile(
                label: "Nächster Feiertag",
                value: nextPublicHoliday.map { DateKit.relativeShort($0.start) } ?? "–",
                note: nextPublicHoliday?.name ?? "Keine Einträge",
                symbol: "party.popper.fill",
                tint: .purple
            )
        }
    }

    private var nextPublicHoliday: SchoolHoliday? {
        store.data.holidays
            .filter { $0.kind == .publicHoliday && $0.end >= DateKit.startOfDay(Date()) }
            .sorted { $0.start < $1.start }
            .first
    }

    // MARK: - Listen

    @ViewBuilder
    private func holidaySection(title: String, holidays: [SchoolHoliday], emptyText: String) -> some View {
        SWCard {
            VStack(alignment: .leading, spacing: SWSpacing.sm) {
                HStack {
                    Text(title)
                        .font(SWFont.sectionTitle)
                    SWBadge(text: "\(holidays.count)", tint: .secondary)
                    Spacer()
                }

                if holidays.isEmpty {
                    HStack(spacing: SWSpacing.xs) {
                        Image(systemName: "calendar.badge.minus")
                            .foregroundStyle(.tertiary)
                        Text(emptyText)
                            .font(SWFont.secondary)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, SWSpacing.sm)
                } else {
                    VStack(spacing: 0) {
                        ForEach(holidays) { holiday in
                            holidayRow(holiday)
                            if holiday.id != holidays.last?.id {
                                Divider().opacity(0.3)
                            }
                        }
                    }
                }
            }
        }
    }

    private func holidayRow(_ holiday: SchoolHoliday) -> some View {
        Button {
            editingHoliday = holiday
            editorPresented = true
        } label: {
            HStack(spacing: SWSpacing.md) {
                ZStack {
                    RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous)
                        .fill(holidayColor(holiday).opacity(0.12))
                    Image(systemName: holiday.kind.symbol)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(holidayColor(holiday))
                }
                .frame(width: 34, height: 34)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: SWSpacing.xs) {
                        Text(holiday.name)
                            .font(SWFont.bodyStrong)
                        SWBadge(text: holiday.kind.title, tint: holidayColor(holiday))
                    }
                    Text(dateRangeText(holiday))
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                    if !holiday.note.isEmpty {
                        Text(holiday.note)
                            .font(SWFont.tiny)
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    if holiday.start > Date() {
                        Text(DateKit.relativeShort(holiday.start))
                            .font(SWFont.caption)
                            .foregroundStyle(.orange)
                    } else if holiday.end >= DateKit.startOfDay(Date()) {
                        SWBadge(text: "Läuft", tint: .green, filled: true)
                    }
                    Text("\(holiday.dayCount) \(holiday.dayCount == 1 ? "Tag" : "Tage")")
                        .font(SWFont.tiny)
                        .foregroundStyle(.tertiary)
                }

                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
            .padding(.vertical, 6)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Bearbeiten", systemImage: "pencil") {
                editingHoliday = holiday
                editorPresented = true
            }
            Button("Löschen", systemImage: "trash", role: .destructive) {
                delete(holiday)
            }
        }
    }

    private func dateRangeText(_ holiday: SchoolHoliday) -> String {
        if DateKit.isSameDay(holiday.start, holiday.end) {
            return DateKit.format(holiday.start, choice: store.data.settings.dateFormat)
        }
        return "\(DateKit.format(holiday.start, choice: store.data.settings.dateFormat)) – \(DateKit.format(holiday.end, choice: store.data.settings.dateFormat))"
    }

    private func holidayColor(_ holiday: SchoolHoliday) -> Color {
        switch holiday.kind {
        case .vacation: return .orange
        case .publicHoliday: return .pink
        case .movable: return .purple
        case .schoolFree: return .teal
        }
    }

    private func delete(_ holiday: SchoolHoliday) {
        store.delete(id: holiday.id, from: \.holidays)
        store.log("„\(holiday.name)“ entfernt", symbol: "trash")
        app.showToast("Ferientag entfernt", symbol: "trash")
    }
}

// MARK: - Editor

private struct HolidayEditorSheet: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss

    let holiday: SchoolHoliday?

    @State private var name: String
    @State private var start: Date
    @State private var end: Date
    @State private var kind: HolidayKind
    @State private var note: String
    @State private var confirmDelete = false

    init(holiday: SchoolHoliday?) {
        self.holiday = holiday
        _name = State(initialValue: holiday?.name ?? "")
        _start = State(initialValue: holiday?.start ?? DateKit.startOfDay(Date()))
        _end = State(initialValue: holiday?.end ?? DateKit.startOfDay(Date()))
        _kind = State(initialValue: holiday?.kind ?? .vacation)
        _note = State(initialValue: holiday?.note ?? "")
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var validationMessage: String? {
        if trimmedName.isEmpty { return "Bitte einen Namen angeben." }
        if end < start { return "Das Enddatum darf nicht vor dem Startdatum liegen." }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.md) {
            HStack {
                Text(holiday == nil ? "Ferientag hinzufügen" : "Ferientag bearbeiten")
                    .font(SWFont.sectionTitle)
                Spacer()
                Button("Schließen") { dismiss() }
                    .buttonStyle(.link)
                    .font(SWFont.caption)
            }

            VStack(alignment: .leading, spacing: SWSpacing.xs) {
                Text("Bezeichnung")
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)
                TextField("z. B. Herbstferien", text: $name)
                    .textFieldStyle(.plain)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 7)
                    .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous).strokeBorder(Color.swStroke))
            }

            HStack(spacing: SWSpacing.md) {
                VStack(alignment: .leading, spacing: SWSpacing.xs) {
                    Text("Art")
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                    Picker("Art", selection: $kind) {
                        ForEach(HolidayKind.allCases) { kind in
                            Text(kind.title).tag(kind)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }
                VStack(alignment: .leading, spacing: SWSpacing.xs) {
                    Text("Beginn")
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                    DatePicker("", selection: $start, displayedComponents: .date)
                        .labelsHidden()
                }
                VStack(alignment: .leading, spacing: SWSpacing.xs) {
                    Text("Ende")
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                    DatePicker("", selection: $end, displayedComponents: .date)
                        .labelsHidden()
                }
            }

            VStack(alignment: .leading, spacing: SWSpacing.xs) {
                Text("Notiz")
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)
                TextField("Optional", text: $note, axis: .vertical)
                    .lineLimit(2...4)
                    .textFieldStyle(.plain)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 7)
                    .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous).strokeBorder(Color.swStroke))
            }

            if let validationMessage {
                HStack(spacing: 4) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 9))
                    Text(validationMessage)
                        .font(SWFont.caption)
                }
                .foregroundStyle(.orange)
            } else {
                Text("\(DateKit.daysBetween(start, end) + 1) Tage")
                    .font(SWFont.tiny)
                    .foregroundStyle(.tertiary)
            }

            Spacer(minLength: 0)

            HStack {
                if holiday != nil {
                    Button("Löschen", role: .destructive) {
                        confirmDelete = true
                    }
                    .buttonStyle(.link)
                    .foregroundStyle(.red)
                }
                Spacer()
                Button("Abbrechen") { dismiss() }
                    .buttonStyle(SWSecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button(holiday == nil ? "Hinzufügen" : "Speichern") { save() }
                    .buttonStyle(SWPrimaryButtonStyle(tint: .orange))
                    .keyboardShortcut(.defaultAction)
                    .disabled(validationMessage != nil)
            }
        }
        .padding(SWSpacing.lg)
        .frame(width: 500, height: 400)
        .background(Color.swCanvas)
        .confirmationDialog(
            "Ferientag löschen?",
            isPresented: $confirmDelete,
            presenting: holiday
        ) { item in
            Button("„\(item.name)“ löschen", role: .destructive) {
                store.delete(id: item.id, from: \.holidays)
                app.showToast("Ferientag entfernt", symbol: "trash")
                dismiss()
            }
            Button("Abbrechen", role: .cancel) {}
        } message: { _ in
            Text("Der Zeitraum wird aus Kalender und Schulwochen entfernt.")
        }
    }

    private func save() {
        guard validationMessage == nil else { return }
        var item = holiday ?? SchoolHoliday(name: trimmedName, start: start, end: end, kind: kind)
        item.name = trimmedName
        item.start = DateKit.startOfDay(start)
        item.end = DateKit.startOfDay(end)
        item.kind = kind
        item.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        store.upsert(item, in: \.holidays)
        store.log("„\(item.name)“ gespeichert", symbol: item.kind.symbol)
        app.showToast(holiday == nil ? "Ferientag hinzugefügt" : "Ferientag gespeichert")
        dismiss()
    }
}
