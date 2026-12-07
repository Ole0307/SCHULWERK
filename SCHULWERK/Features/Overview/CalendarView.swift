import SwiftUI

private enum SCHCalendarMode: String, CaseIterable, Identifiable {
    case month, week, day

    var id: String { rawValue }

    var title: String {
        switch self {
        case .month: return "Monat"
        case .week: return "Woche"
        case .day: return "Tag"
        }
    }

    var symbol: String {
        switch self {
        case .month: return "calendar"
        case .week: return "calendar.day.timeline.left"
        case .day: return "list.bullet.rectangle"
        }
    }
}

struct CalendarView: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app

    @State private var mode: SCHCalendarMode = .month
    @State private var anchor = DateKit.startOfDay(Date())
    @State private var selectedDay = DateKit.startOfDay(Date())
    @State private var editorEvent: PersonalEvent?
    @State private var showEventEditor = false

    private var settings: AppSettings { store.data.settings }

    private var subtitle: String {
        if let holiday = store.holidayName(on: selectedDay) {
            return "\(DateKit.format(selectedDay, choice: .longGerman)) · \(holiday)"
        }
        return DateKit.format(selectedDay, choice: .longGerman)
    }

    var body: some View {
        SWPage(title: "Kalender", subtitle: subtitle, symbol: "calendar", tint: .red) {
            toolbar
            if mode == .month {
                monthCard
            } else if mode == .week {
                weekCard
            } else {
                dayHeroCard
            }
            dayAgenda
        }
        .sheet(isPresented: $showEventEditor) {
            SCHCalendarEventEditor(event: editorEvent, defaultDate: selectedDay)
        }
        .onChange(of: showEventEditor) { _, newValue in
            if !newValue { editorEvent = nil }
        }
    }

    // MARK: - Bedienleiste

    private var toolbar: some View {
        HStack(spacing: SWSpacing.sm) {
            Picker("Ansicht", selection: $mode) {
                ForEach(SCHCalendarMode.allCases) { item in
                    Text(item.title).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 230)

            Spacer()

            HStack(spacing: 2) {
                SWIconButton(symbol: "chevron.left", help: "Zurück") { shift(-1) }
                Button("Heute") { jumpToToday() }
                    .buttonStyle(SWSecondaryButtonStyle())
                SWIconButton(symbol: "chevron.right", help: "Weiter") { shift(1) }
            }

            Text(periodTitle)
                .font(SWFont.bodyStrong)
                .frame(minWidth: 190, alignment: .leading)
                .lineLimit(1)

            Button {
                editorEvent = nil
                showEventEditor = true
            } label: {
                Label("Termin", systemImage: "plus")
            }
            .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
        }
    }

    private var periodTitle: String {
        switch mode {
        case .month:
            return DateKit.monthName(anchor)
        case .week:
            let start = weekStart
            let end = DateKit.adding(days: 6, to: start)
            return "KW \(DateKit.isoWeek(start)) · \(DateKit.format(start, choice: .ddMMyy)) – \(DateKit.format(end, choice: .ddMMyy))"
        case .day:
            return DateKit.weekdayName(DateKit.weekdayNumber(selectedDay)) + ", " + DateKit.format(selectedDay, choice: .ddMMyyyy)
        }
    }

    // MARK: - Monat

    private var monthCard: some View {
        SWCard(padding: SWSpacing.md) {
            VStack(spacing: 5) {
                HStack(spacing: 4) {
                    ForEach(weekdayHeaders, id: \.self) { weekday in
                        Text(DateKit.weekdayShort(weekday).uppercased())
                            .font(.system(size: 9, weight: .semibold))
                            .tracking(0.4)
                            .foregroundStyle(.tertiary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.leading, 5)
                    }
                }
                .padding(.bottom, 2)

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
                    ForEach(0..<monthGridDays.count, id: \.self) { index in
                        if let day = monthGridDays[index] {
                            monthCell(day)
                        } else {
                            Color.clear
                                .frame(height: 82)
                        }
                    }
                }
            }
        }
    }

    private func monthCell(_ day: Date) -> some View {
        let items = store.calendarItems(on: day)
        let lessonCount = items.filter { $0.source == .lesson }.count
        let inMonth = DateKit.calendar.isDate(day, equalTo: anchor, toGranularity: .month)
        let selected = DateKit.isSameDay(day, selectedDay)
        let today = DateKit.isToday(day)
        return Button {
            selectedDay = day
            anchor = day
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 3) {
                    Text("\(DateKit.calendar.component(.day, from: day))")
                        .font(.system(size: 11, weight: today ? .bold : .medium))
                        .foregroundStyle(today ? Color.white : (inMonth ? Color.primary : Color.secondary))
                        .frame(width: 20, height: 20)
                        .background(today ? store.accentColor : Color.clear, in: Circle())
                    Spacer(minLength: 0)
                    if store.isSchoolDay(day) {
                        Image(systemName: "graduationcap.fill")
                            .font(.system(size: 7))
                            .foregroundStyle(.tertiary)
                    }
                }

                Spacer(minLength: 0)

                HStack(spacing: 2) {
                    ForEach(items.prefix(3)) { item in
                        Circle()
                            .fill(color(for: item))
                            .frame(width: 4.5, height: 4.5)
                    }
                }

                if lessonCount > 0 {
                    Text("\(lessonCount) Std.")
                        .font(.system(size: 8, weight: .medium))
                        .foregroundStyle(.secondary)
                } else if let holiday = store.holidayName(on: day) {
                    Text(holiday)
                        .font(.system(size: 8, weight: .medium))
                        .foregroundStyle(.orange)
                        .lineLimit(1)
                }
            }
            .padding(5)
            .frame(height: 82, alignment: .topLeading)
            .background(cellBackground(inMonth: inMonth, selected: selected), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(cellBorder(selected: selected, today: today), lineWidth: 1)
            )
            .opacity(inMonth ? 1 : 0.4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(items.isEmpty ? "Keine Termine" : "\(items.count) Einträge")
    }

    private var monthGridDays: [Date?] {
        DateKit.monthGrid(for: anchor, mondayFirst: settings.weekStartsOnMonday)
    }

    private func cellBackground(inMonth: Bool, selected: Bool) -> Color {
        if selected { return store.accentColor.opacity(0.11) }
        if inMonth { return Color.swSurfaceAlt.opacity(0.55) }
        return Color.clear
    }

    private func cellBorder(selected: Bool, today: Bool) -> Color {
        if selected { return store.accentColor.opacity(0.45) }
        if today { return store.accentColor.opacity(0.3) }
        return Color.clear
    }

    // MARK: - Woche

    private var weekCard: some View {
        let days = DateKit.weekDays(startingAt: weekStart)
        return HStack(alignment: .top, spacing: 6) {
            ForEach(days, id: \.self) { day in
                weekColumn(day)
            }
        }
    }

    private func weekColumn(_ day: Date) -> some View {
        let items = store.calendarItems(on: day)
        let selected = DateKit.isSameDay(day, selectedDay)
        let today = DateKit.isToday(day)
        return VStack(alignment: .leading, spacing: 5) {
            Button {
                selectedDay = day
                anchor = day
            } label: {
                VStack(alignment: .leading, spacing: 1) {
                    Text(DateKit.weekdayShort(DateKit.weekdayNumber(day)).uppercased())
                        .font(.system(size: 9, weight: .semibold))
                        .tracking(0.4)
                        .foregroundStyle(today ? store.accentColor : Color.secondary)
                    HStack(spacing: 4) {
                        Text("\(DateKit.calendar.component(.day, from: day))")
                            .font(.system(size: 17, weight: .semibold, design: .rounded))
                            .foregroundStyle(today ? store.accentColor : Color.primary)
                        if store.isSchoolDay(day) {
                            Image(systemName: "graduationcap.fill")
                                .font(.system(size: 7))
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Divider().opacity(0.5)

            if items.isEmpty {
                Text("Keine Einträge")
                    .font(.system(size: 9))
                    .foregroundStyle(.tertiary)
                    .padding(.top, 4)
                Spacer(minLength: 0)
            } else {
                ForEach(items.prefix(6)) { item in
                    weekItem(item)
                }
                if items.count > 6 {
                    Text("+\(items.count - 6) weitere")
                        .font(.system(size: 8, weight: .medium))
                        .foregroundStyle(.tertiary)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(7)
        .frame(maxWidth: .infinity, minHeight: 290, alignment: .topLeading)
        .background(selected ? store.accentColor.opacity(0.08) : Color.swSurfaceAlt.opacity(0.45), in: RoundedRectangle(cornerRadius: SWRadius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: SWRadius.md, style: .continuous)
                .strokeBorder(selected ? store.accentColor.opacity(0.35) : Color.swStroke.opacity(0.7), lineWidth: 1)
        )
    }

    private func weekItem(_ item: SchoolStore.CalendarItem) -> some View {
        Button {
            open(item)
        } label: {
            HStack(spacing: 3) {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(color(for: item))
                    .frame(width: 2.5, height: 20)
                VStack(alignment: .leading, spacing: 0) {
                    Text(item.title)
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(shortTime(item))
                        .font(.system(size: 8))
                        .foregroundStyle(.tertiary)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(color(for: item).opacity(0.08), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(item.subtitle)
    }

    // MARK: - Tag

    private var dayHeroCard: some View {
        let items = store.calendarItems(on: selectedDay)
        let lessons = items.filter { $0.source == .lesson }.count
        let exams = items.filter { $0.source == .exam }.count
        let tasks = items.filter { $0.source == .assignment }.count
        return SWCard {
            HStack(alignment: .center, spacing: SWSpacing.lg) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(DateKit.calendar.component(.day, from: selectedDay))")
                        .font(.system(size: 42, weight: .bold, design: .rounded))
                        .foregroundStyle(store.accentColor)
                    Text(DateKit.monthName(selectedDay).uppercased())
                        .font(.system(size: 9, weight: .semibold))
                        .tracking(0.6)
                        .foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(DateKit.weekdayName(DateKit.weekdayNumber(selectedDay)))
                        .font(SWFont.sectionTitle)
                    HStack(spacing: SWSpacing.xs) {
                        if store.isSchoolDay(selectedDay) {
                            SWBadge(text: "Berufsschule", tint: store.accentColor, symbol: "graduationcap.fill")
                        } else {
                            SWBadge(text: "Kein Schultag", tint: .secondary)
                        }
                        if let holiday = store.holidayName(on: selectedDay) {
                            SWBadge(text: holiday, tint: .orange, symbol: "sun.max.fill")
                        }
                    }
                }

                Spacer()

                HStack(spacing: SWSpacing.md) {
                    dayMetric(value: "\(lessons)", label: "Stunden", symbol: "book.closed", tint: .indigo)
                    dayMetric(value: "\(exams)", label: "Prüfungen", symbol: "doc.text", tint: .pink)
                    dayMetric(value: "\(tasks)", label: "Abgaben", symbol: "tray.and.arrow.up", tint: .blue)
                }
            }
        }
    }

    private func dayMetric(value: String, label: String, symbol: String, tint: Color) -> some View {
        VStack(spacing: 2) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(tint)
            Text(value)
                .font(.system(size: 17, weight: .semibold, design: .rounded))
            Text(label)
                .font(SWFont.tiny)
                .foregroundStyle(.secondary)
        }
        .frame(width: 64)
    }

    // MARK: - Tagesagenda

    private var dayAgenda: some View {
        let items = store.calendarItems(on: selectedDay)
        return SWCard(padding: 0) {
            VStack(spacing: 0) {
                HStack(spacing: SWSpacing.xs) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Tagesübersicht")
                            .font(SWFont.sectionTitle)
                        Text("\(DateKit.format(selectedDay, choice: .longGerman)) · \(items.count) Einträge")
                            .font(SWFont.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        editorEvent = nil
                        showEventEditor = true
                    } label: {
                        Label("Termin hinzufügen", systemImage: "plus")
                    }
                    .buttonStyle(SWSecondaryButtonStyle())
                }
                .padding(.horizontal, SWSpacing.md)
                .padding(.vertical, SWSpacing.sm)

                Divider().opacity(0.55)

                if items.isEmpty {
                    SWEmptyState(
                        symbol: "calendar.badge.plus",
                        title: "Keine Einträge",
                        message: "Für diesen Tag sind weder Unterricht noch Termine, Prüfungen oder Abgaben hinterlegt.",
                        actionTitle: "Termin anlegen",
                        action: {
                            editorEvent = nil
                            showEventEditor = true
                        }
                    )
                } else {
                    ForEach(items) { item in
                        SCHCalendarAgendaRow(
                            item: item,
                            color: color(for: item),
                            symbol: symbol(for: item),
                            sourceLabel: sourceLabel(for: item),
                            timeLabel: timeLabel(for: item),
                            onOpen: { open(item) },
                            onEdit: editAction(for: item)
                        )
                        if item.id != items.last?.id {
                            Divider()
                                .opacity(0.5)
                                .padding(.leading, SWSpacing.lg)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Hilfen

    private var weekdayHeaders: [Int] {
        settings.weekStartsOnMonday ? [1, 2, 3, 4, 5, 6, 7] : [7, 1, 2, 3, 4, 5, 6]
    }

    private var weekStart: Date {
        DateKit.startOfWeek(anchor, mondayFirst: settings.weekStartsOnMonday)
    }

    private func shift(_ direction: Int) {
        switch mode {
        case .month:
            let newAnchor = DateKit.adding(months: direction, to: anchor)
            anchor = newAnchor
            selectedDay = DateKit.startOfMonth(newAnchor)
        case .week:
            let newAnchor = DateKit.adding(days: direction * 7, to: anchor)
            anchor = newAnchor
            selectedDay = newAnchor
        case .day:
            let newAnchor = DateKit.adding(days: direction, to: anchor)
            anchor = newAnchor
            selectedDay = newAnchor
        }
    }

    private func jumpToToday() {
        let today = DateKit.startOfDay(Date())
        anchor = today
        selectedDay = today
    }

    private func color(for item: SchoolStore.CalendarItem) -> Color {
        switch item.source {
        case .lesson: return store.subjectColor(item.subjectID)
        case .exam: return .pink
        case .assignment: return .blue
        case .event: return .teal
        case .holiday: return .orange
        }
    }

    private func symbol(for item: SchoolStore.CalendarItem) -> String {
        switch item.source {
        case .lesson: return item.isExternal ? "arrow.triangle.2.circlepath" : "book.closed.fill"
        case .exam: return "doc.text.fill"
        case .assignment: return "tray.and.arrow.up.fill"
        case .event: return "calendar"
        case .holiday: return "sun.max.fill"
        }
    }

    private func sourceLabel(for item: SchoolStore.CalendarItem) -> String {
        switch item.source {
        case .lesson: return item.isExternal ? "WebUntis" : "Unterricht"
        case .exam: return "Prüfung"
        case .assignment: return "Abgabe"
        case .event: return "Termin"
        case .holiday: return "Ferien"
        }
    }

    private func shortTime(_ item: SchoolStore.CalendarItem) -> String {
        if item.source == .holiday { return "ganztägig" }
        if item.source == .event, let event = event(for: item), event.isAllDay { return "ganztägig" }
        return DateKit.time(DateKit.minutesOfDay(item.date), use24h: settings.use24HourClock)
    }

    private func timeLabel(for item: SchoolStore.CalendarItem) -> String {
        shortTime(item)
    }

    private func event(for item: SchoolStore.CalendarItem) -> PersonalEvent? {
        guard item.source == .event, let id = itemUUID(item.id) else { return nil }
        return store.data.events.first { $0.id == id }
    }

    private func itemUUID(_ id: String) -> UUID? {
        guard let separator = id.firstIndex(of: "-") else { return nil }
        return UUID(uuidString: String(id[id.index(after: separator)...]))
    }

    private func editAction(for item: SchoolStore.CalendarItem) -> (() -> Void)? {
        guard item.source == .event, let event = event(for: item) else { return nil }
        return {
            editorEvent = event
            showEventEditor = true
        }
    }

    private func open(_ item: SchoolStore.CalendarItem) {
        switch item.source {
        case .exam:
            if let id = itemUUID(item.id) { app.selectedExamID = id }
            app.section = .exams
        case .assignment:
            if let id = itemUUID(item.id), let task = store.data.assignments.first(where: { $0.id == id }) {
                app.selectedTaskID = id
                app.section = task.isHomework ? .homework : .tasks
            } else {
                app.section = .tasks
            }
        case .lesson:
            app.section = .schedule
        case .holiday:
            app.section = .holidays
        case .event:
            if let event = event(for: item) {
                editorEvent = event
                showEventEditor = true
            }
        }
    }
}

// MARK: - Agenda-Zeile

private struct SCHCalendarAgendaRow: View {
    let item: SchoolStore.CalendarItem
    let color: Color
    let symbol: String
    let sourceLabel: String
    let timeLabel: String
    let onOpen: () -> Void
    let onEdit: (() -> Void)?

    @State private var hovered = false

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: SWSpacing.sm) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(color)
                    .frame(width: 3, height: 32)

                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(color)
                    .frame(width: 18)

                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .font(SWFont.bodyStrong)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(item.subtitle)
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                Text(sourceLabel)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(.tertiary)
                Text(timeLabel)
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 54, alignment: .trailing)

                Image(systemName: "chevron.right")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, SWSpacing.md)
            .padding(.vertical, 8)
            .background(hovered ? Color.swSurfaceAlt.opacity(0.7) : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .contextMenu {
            Button("Öffnen", action: onOpen)
            if let onEdit {
                Button("Bearbeiten", action: onEdit)
            }
        }
    }
}

// MARK: - Termin-Editor

private struct SCHCalendarEventEditor: View {
    @Environment(SchoolStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let original: PersonalEvent?

    @State private var title: String
    @State private var date: Date
    @State private var isAllDay: Bool
    @State private var startTime: Date
    @State private var endTime: Date
    @State private var kind: EventKind
    @State private var subjectID: UUID?
    @State private var note: String
    @State private var errorText: String?
    @State private var confirmDelete = false

    init(event: PersonalEvent?, defaultDate: Date) {
        self.original = event
        let start = event?.date ?? DateKit.calendar.date(bySettingHour: 9, minute: 0, second: 0, of: defaultDate) ?? defaultDate
        let end = event?.endDate ?? DateKit.calendar.date(byAdding: .minute, value: 90, to: start) ?? start
        _title = State(initialValue: event?.title ?? "")
        _date = State(initialValue: DateKit.startOfDay(start))
        _isAllDay = State(initialValue: event?.isAllDay ?? true)
        _startTime = State(initialValue: start)
        _endTime = State(initialValue: end)
        _kind = State(initialValue: event?.kind ?? .personal)
        _subjectID = State(initialValue: event?.subjectID)
        _note = State(initialValue: event?.note ?? "")
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: SWSpacing.xs) {
                Image(systemName: "calendar.badge.plus")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(store.accentColor)
                Text(original == nil ? "Neuer Termin" : "Termin bearbeiten")
                    .font(SWFont.sectionTitle)
                Spacer()
                SWIconButton(symbol: "xmark", help: "Schließen") { dismiss() }
            }
            .padding(.horizontal, SWSpacing.lg)
            .padding(.vertical, SWSpacing.sm)

            Divider().opacity(0.6)

            ScrollView {
                VStack(alignment: .leading, spacing: SWSpacing.md) {
                    SWCard("Termin") {
                        VStack(alignment: .leading, spacing: SWSpacing.sm) {
                            TextField("Titel", text: $title)
                                .textFieldStyle(.plain)
                                .font(.system(size: 15, weight: .medium))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 7)
                                .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous)
                                        .strokeBorder(Color.swStroke)
                                )

                            HStack(spacing: SWSpacing.sm) {
                                Text("Datum")
                                    .font(SWFont.caption)
                                    .foregroundStyle(.secondary)
                                    .frame(width: 92, alignment: .leading)
                                DatePicker("", selection: $date, displayedComponents: [.date])
                                    .labelsHidden()
                                Spacer()
                                Text(DateKit.weekdayName(DateKit.weekdayNumber(date)))
                                    .font(SWFont.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Toggle("Ganztägig", isOn: $isAllDay)
                                .toggleStyle(.checkbox)
                                .font(SWFont.secondary)

                            if !isAllDay {
                                HStack(spacing: SWSpacing.sm) {
                                    Text("Von")
                                        .font(SWFont.caption)
                                        .foregroundStyle(.secondary)
                                        .frame(width: 92, alignment: .leading)
                                    DatePicker("", selection: $startTime, displayedComponents: [.hourAndMinute])
                                        .labelsHidden()
                                    Text("bis")
                                        .font(SWFont.caption)
                                        .foregroundStyle(.secondary)
                                    DatePicker("", selection: $endTime, displayedComponents: [.hourAndMinute])
                                        .labelsHidden()
                                    Spacer()
                                }
                            }

                            HStack(spacing: SWSpacing.sm) {
                                Text("Art")
                                    .font(SWFont.caption)
                                    .foregroundStyle(.secondary)
                                    .frame(width: 92, alignment: .leading)
                                Picker("Art", selection: $kind) {
                                    ForEach(EventKind.allCases) { item in
                                        Text(item.title).tag(item)
                                    }
                                }
                                .labelsHidden()
                                .frame(width: 190, alignment: .leading)
                                Spacer()
                            }

                            HStack(spacing: SWSpacing.sm) {
                                Text("Fach")
                                    .font(SWFont.caption)
                                    .foregroundStyle(.secondary)
                                    .frame(width: 92, alignment: .leading)
                                Picker("Fach", selection: $subjectID) {
                                    Text("Kein Fach").tag(UUID?.none)
                                    ForEach(store.sortedSubjects) { subject in
                                        Text(subject.name).tag(UUID?.some(subject.id))
                                    }
                                }
                                .labelsHidden()
                                .frame(maxWidth: 260, alignment: .leading)
                                Spacer()
                            }
                        }
                    }

                    SWCard("Notizen") {
                        TextEditor(text: $note)
                            .font(SWFont.body)
                            .frame(height: 80)
                            .scrollContentBackground(.hidden)
                            .padding(6)
                            .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous)
                                    .strokeBorder(Color.swStroke)
                            )
                    }
                }
                .padding(SWSpacing.lg)
            }

            Divider().opacity(0.6)

            HStack(spacing: SWSpacing.sm) {
                if original != nil {
                    Button("Löschen", role: .destructive) { confirmDelete = true }
                        .buttonStyle(SWSecondaryButtonStyle())
                }
                if let errorText {
                    Text(errorText)
                        .font(SWFont.caption)
                        .foregroundStyle(.red)
                }
                Spacer()
                Button("Abbrechen") { dismiss() }
                    .buttonStyle(SWSecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button(original == nil ? "Anlegen" : "Speichern") { save() }
                    .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
                    .keyboardShortcut(.defaultAction)
                    .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(.horizontal, SWSpacing.lg)
            .padding(.vertical, SWSpacing.sm)
        }
        .frame(width: 600, height: 600)
        .background(Color.swCanvas)
        .alert("Termin löschen?", isPresented: $confirmDelete) {
            Button("Löschen", role: .destructive) { deleteEvent() }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Der Termin wird dauerhaft entfernt.")
        }
    }

    private func save() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            errorText = "Bitte gib einen Titel ein."
            return
        }
        let day = DateKit.startOfDay(date)
        let start = isAllDay ? day : DateKit.combine(day: day, time: startTime)
        var event = original ?? PersonalEvent(title: trimmed, date: start)
        event.title = trimmed
        event.date = start
        event.isAllDay = isAllDay
        event.kind = kind
        event.subjectID = subjectID
        event.note = note
        if isAllDay {
            event.endDate = nil
        } else {
            var end = DateKit.combine(day: day, time: endTime)
            if end <= start {
                end = DateKit.calendar.date(byAdding: .minute, value: 60, to: start) ?? start
            }
            event.endDate = end
        }
        store.upsert(event, in: \.events)
        store.log(
            original == nil ? "Termin „\(trimmed)“ angelegt" : "Termin „\(trimmed)“ bearbeitet",
            symbol: "calendar.badge.plus"
        )
        store.saveImmediately()
        dismiss()
    }

    private func deleteEvent() {
        guard let original else { return }
        store.delete(id: original.id, from: \.events)
        store.log("Termin „\(original.title)“ gelöscht", symbol: "trash")
        store.saveImmediately()
        dismiss()
    }
}
