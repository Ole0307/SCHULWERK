import SwiftUI

enum ScheduleMode: String, CaseIterable, Identifiable {
    case day = "Tag"
    case week = "Woche"
    case month = "Monat"

    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .day: return "list.bullet"
        case .week: return "tablecells"
        case .month: return "calendar"
        }
    }
}

struct ScheduleView: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app

    @State private var mode: ScheduleMode = .week
    @State private var anchor = Date()
    @State private var sheet: ScheduleLessonSheet?
    @State private var pendingDelete: Lesson?
    @State private var availableWeekWidth: CGFloat = 0

    private let dayStart = 7 * 60
    private let dayEnd = 18 * 60
    private let hourHeight: CGFloat = 54
    private let columnWidth: CGFloat = 118

    /// Spaltenbreite, die den verfügbaren Platz ausfüllt (mindestens 118 pt).
    private var effectiveColumnWidth: CGFloat {
        guard availableWeekWidth > 100, !displayWeekdays.isEmpty else { return columnWidth }
        return max(columnWidth, (availableWeekWidth - 56) / CGFloat(displayWeekdays.count))
    }

    private var totalHeight: CGFloat {
        CGFloat(dayEnd - dayStart) / 60 * hourHeight
    }

    private var monday: Date {
        DateKit.startOfWeek(anchor, mondayFirst: true)
    }

    private var displayWeekdays: [Int] {
        let extra = store.schoolWeekdays.filter { $0 > 5 }
        return Array(Set(Array(1...5) + extra)).sorted()
    }

    private func date(for weekday: Int) -> Date {
        DateKit.adding(days: weekday - 1, to: monday)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SWSpacing.lg) {
                header
                summary
                switch mode {
                case .week: weekView
                case .day: dayView
                case .month: monthView
                }
            }
            .padding(.horizontal, SWSpacing.xl)
            .padding(.vertical, SWSpacing.lg)
            .frame(maxWidth: 1440, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .background(Color.swCanvas)
        .sheet(item: $sheet) { item in
            ScheduleLessonEditorView(
                lesson: item.lesson,
                defaultWeekday: defaultWeekday,
                defaultTermID: store.activeTerm?.id,
                onSave: { lesson in save(lesson) },
                onDelete: { lesson in
                    sheet = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                        pendingDelete = lesson
                    }
                }
            )
            .environment(store)
        }
        .confirmationDialog(
            "Unterrichtsstunde löschen?",
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            ),
            presenting: pendingDelete
        ) { lesson in
            Button("Löschen", role: .destructive) {
                store.delete(id: lesson.id, from: \.lessons)
                store.log("Unterrichtsstunde entfernt", symbol: "trash")
                app.showToast("Stunde gelöscht", symbol: "trash")
                pendingDelete = nil
            }
            Button("Abbrechen", role: .cancel) { pendingDelete = nil }
        } message: { lesson in
            Text("\(store.subjectName(lesson.subjectID)) · \(DateKit.weekdayName(lesson.weekday)), \(lesson.timeRange)" + (lesson.isExternal ? "\n\nDiese Stunde stammt aus WebUntis und wird bei der nächsten Synchronisation erneut geladen." : ""))
        }
    }

    // MARK: - Header

    private var header: some View {
        SWPageHeader(
            title: "Stundenplan",
            subtitle: store.activeTerm?.name ?? "Kein Halbjahr ausgewählt",
            symbol: "tablecells",
            tint: .indigo
        ) {
            HStack(spacing: SWSpacing.xs) {
                termPicker
                Picker("Ansicht", selection: $mode) {
                    ForEach(ScheduleMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 190)

                Button {
                    sheet = .new
                } label: {
                    Label("Stunde", systemImage: "plus")
                        .fixedSize()
                }
                .buttonStyle(SWPrimaryButtonStyle(tint: .indigo))
                .disabled(store.sortedSubjects.isEmpty)
            }
        }
    }

    private var termPicker: some View {
        Picker(
            "Halbjahr",
            selection: Binding(
                get: { store.data.settings.activeTermID },
                set: { newValue in
                    store.update { $0.settings.activeTermID = newValue }
                }
            )
        ) {
            ForEach(store.sortedTerms) { term in
                Text(term.name).tag(Optional(term.id))
            }
            if store.data.terms.isEmpty {
                Text("Alle Stunden").tag(UUID?.none)
            }
        }
        .labelsHidden()
        .frame(width: 190)
    }

    private var summary: some View {
        HStack(spacing: SWSpacing.lg) {
            HStack(spacing: SWSpacing.xs) {
                Image(systemName: "clock")
                    .foregroundStyle(.secondary)
                Text("\(weeklyLessons.filter { $0.kind != .cancelled }.reduce(0) { $0 + $1.duration } / 60) Stunden pro Woche")
                    .font(SWFont.secondary)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: SWSpacing.xs) {
                Image(systemName: "book.closed")
                    .foregroundStyle(.secondary)
                Text("\(Set(weeklyLessons.map(\.subjectID)).count) Fächer")
                    .font(SWFont.secondary)
                    .foregroundStyle(.secondary)
            }
            Group {
                HStack(spacing: SWSpacing.xs) {
                    Image(systemName: "cup.and.saucer")
                        .foregroundStyle(.secondary)
                    Text("\(weeklyFreeMinutes) Min. Freistunden")
                        .font(SWFont.secondary)
                        .foregroundStyle(.secondary)
                }
            }
            if let next = store.nextLesson() {
                Divider().frame(height: 14)
                HStack(spacing: 5) {
                    Circle().fill(Color.indigo).frame(width: 5, height: 5)
                    Text("Nächste Stunde: \(store.subjectName(next.lesson.subjectID)) · \(DateKit.relativeLabel(next.date)), \(DateKit.time(next.lesson.startMinutes))")
                        .font(SWFont.secondary)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer()
            dateNavigation
        }
    }

    private var dateNavigation: some View {
        HStack(spacing: SWSpacing.xxs) {
            SWIconButton(symbol: "chevron.left", help: "Zurück") {
                shift(-1)
            }
            Button(mode == .month ? DateKit.monthName(anchor) : "Heute") {
                anchor = Date()
            }
            .buttonStyle(.plain)
            .font(SWFont.bodyStrong)
            .padding(.horizontal, 6)
            SWIconButton(symbol: "chevron.right", help: "Weiter") {
                shift(1)
            }
        }
    }

    private var defaultWeekday: Int {
        if mode == .day {
            return DateKit.weekdayNumber(anchor)
        }
        return store.schoolWeekdays.first ?? 2
    }

    private var weekDates: [Date] {
        displayWeekdays.map(date(for:))
    }

    private var weeklyLessons: [Lesson] {
        weekDates.flatMap { store.lessons(on: $0) }
    }

    private var weeklyFreeMinutes: Int {
        weekDates.reduce(0) { total, day in
            let lessons = store.lessons(on: day).filter { $0.kind != .cancelled }
            guard lessons.first != nil else { return total }
            var free = 0
            var cursor = min(store.data.settings.schoolStartMinutes, lessons.first?.startMinutes ?? store.data.settings.schoolStartMinutes)
            for lesson in lessons {
                if lesson.startMinutes - cursor >= 15 {
                    free += lesson.startMinutes - cursor
                }
                cursor = max(cursor, lesson.endMinutes)
            }
            return total + free
        }
    }

    private func shift(_ direction: Int) {
        switch mode {
        case .day:
            anchor = DateKit.adding(days: direction, to: anchor)
        case .week:
            anchor = DateKit.adding(days: direction * 7, to: anchor)
        case .month:
            anchor = DateKit.adding(months: direction, to: anchor)
        }
    }

    // MARK: - Wochenansicht

    private var weekView: some View {
        VStack(alignment: .leading, spacing: SWSpacing.sm) {
            if store.sortedSubjects.isEmpty {
                SWCard {
                    SWEmptyState(
                        symbol: "book.closed",
                        title: "Noch keine Fächer",
                        message: "Lege zuerst ein Fach an, um Unterrichtsstunden einzutragen.",
                        actionTitle: "Fächer öffnen",
                        action: { app.section = .subjects }
                    )
                }
            } else if weeklyLessons.isEmpty {
                SWCard {
                    SWEmptyState(
                        symbol: "tablecells",
                        title: "Der Stundenplan ist leer",
                        message: "Trage deine erste Unterrichtsstunde ein. Du kannst sie später per Drag & Drop verschieben.",
                        actionTitle: "Erste Stunde eintragen",
                        action: { sheet = .new }
                    )
                }
            } else {
                ScrollView(.horizontal) {
                    VStack(spacing: 0) {
                        weekHeader
                        Divider()
                        HStack(alignment: .top, spacing: 0) {
                            timeRail
                            ForEach(displayWeekdays, id: \.self) { weekday in
                                dayColumn(date: date(for: weekday), weekday: weekday)
                            }
                        }
                    }
                    .frame(minWidth: 56 + effectiveColumnWidth * CGFloat(displayWeekdays.count), maxWidth: .infinity)
                    .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.lg, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: SWRadius.lg, style: .continuous)
                            .strokeBorder(Color.swStroke, lineWidth: 1)
                    )
                }
                .background(GeometryReader { proxy in
                    Color.clear
                        .onAppear { availableWeekWidth = proxy.size.width }
                        .onChange(of: proxy.size.width) { _, newValue in availableWeekWidth = newValue }
                })
            }
        }
    }

    private var weekHeader: some View {
        HStack(spacing: 0) {
            Text("Zeit")
                .font(SWFont.tiny)
                .foregroundStyle(.tertiary)
                .frame(width: 56)
            ForEach(displayWeekdays, id: \.self) { weekday in
                let dayDate = date(for: weekday)
                VStack(spacing: 2) {
                    Text(DateKit.weekdayShort(weekday).uppercased())
                        .font(.system(size: 9, weight: .semibold))
                        .tracking(0.4)
                        .foregroundStyle(isToday(dayDate) ? Color.indigo : Color.secondary)
                    Text("\(DateKit.calendar.component(.day, from: dayDate))")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(isToday(dayDate) ? Color.white : Color.primary)
                        .frame(width: 24, height: 24)
                        .background(isToday(dayDate) ? Color.indigo : Color.clear, in: Circle())
                }
                .frame(width: effectiveColumnWidth)
                .padding(.vertical, 8)
                .overlay(alignment: .bottom) {
                    if let holiday = DateKit.activeHoliday(on: dayDate, holidays: store.data.holidays) {
                        Text(holiday.name)
                            .font(SWFont.tiny)
                            .foregroundStyle(.orange)
                            .lineLimit(1)
                            .padding(.horizontal, 4)
                    }
                }
            }
        }
    }

    private var timeRail: some View {
        VStack(spacing: 0) {
            ForEach(7...17, id: \.self) { hour in
                Text(DateKit.time(hour * 60))
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                    .foregroundStyle(.tertiary)
                    .frame(width: 56, height: hourHeight, alignment: .top)
                    .padding(.top, 2)
            }
        }
        .frame(width: 56)
    }

    private func dayColumn(date: Date, weekday: Int) -> some View {
        let lessons = store.lessons(on: date)
        return ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                ForEach(7...17, id: \.self) { _ in
                    Rectangle()
                        .fill(Color.clear)
                        .frame(height: hourHeight)
                        .overlay(alignment: .top) {
                            Rectangle().fill(Color.swStroke.opacity(0.55)).frame(height: 1)
                        }
                }
            }
            Color.clear
                .frame(width: effectiveColumnWidth, height: totalHeight)
                .contentShape(Rectangle())
                .dropDestination(for: String.self) { items, _ in
                    guard let first = items.first, let id = UUID(uuidString: first) else { return false }
                    moveLesson(id: id, to: weekday)
                    return true
                }
            ForEach(lessons) { lesson in
                lessonBlock(lesson)
                    .offset(y: blockOffset(lesson))
                    .onTapGesture { sheet = .edit(lesson) }
                    .contextMenu {
                        Button("Bearbeiten") { sheet = .edit(lesson) }
                        Button("Duplizieren") { duplicate(lesson) }
                        Divider()
                        Button("Als Entfall markieren") { setKind(.cancelled, for: lesson) }
                        Button("Als Vertretung markieren") { setKind(.substitution, for: lesson) }
                        Divider()
                        Button("Löschen", role: .destructive) { pendingDelete = lesson }
                    }
                    .onDrag {
                        NSItemProvider(object: lesson.id.uuidString as NSString)
                    }
                    .dropDestination(for: String.self) { items, _ in
                        guard let first = items.first, let id = UUID(uuidString: first) else { return false }
                        moveLesson(id: id, to: weekday)
                        return true
                    }
            }
            if isToday(date) {
                Rectangle()
                    .fill(Color.red)
                    .frame(height: 1.5)
                    .offset(y: nowOffset)
                    .allowsHitTesting(false)
                    .padding(.horizontal, 2)
            }
        }
        .frame(width: effectiveColumnWidth, height: totalHeight, alignment: .topLeading)
        .overlay(alignment: .trailing) {
            Rectangle().fill(Color.swStroke.opacity(0.55)).frame(width: 1)
        }
        .overlay(alignment: .leading) {
            Rectangle().fill(Color.swStroke.opacity(0.55)).frame(width: 1)
        }
    }

    private func lessonBlock(_ lesson: Lesson) -> some View {
        let color = store.subjectColor(lesson.subjectID)
        let height = max(26, CGFloat(lesson.duration) / 60 * hourHeight - 3)
        let isCancelled = lesson.kind == .cancelled
        return VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 3) {
                Text(store.subjectCode(lesson.subjectID))
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(isCancelled ? Color.secondary : color)
                if lesson.kind == .substitution {
                    Image(systemName: "arrow.triangle.swap")
                        .font(.system(size: 7, weight: .bold))
                        .foregroundStyle(.orange)
                }
                if lesson.isExternal {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 7, weight: .bold))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            Text(store.subjectName(lesson.subjectID))
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(isCancelled ? Color.secondary : Color.primary)
                .strikethrough(isCancelled)
                .lineLimit(height > 50 ? 2 : 1)
            if height > 44 {
                Text("\(lesson.timeRange)\(lesson.room.isEmpty ? "" : " · \(lesson.room)")")
                    .font(.system(size: 8, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if height > 66, let teacher = store.teacher(lesson.teacherID) {
                    Text(teacher.name)
                        .font(.system(size: 8))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
            }
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 3)
        .frame(width: effectiveColumnWidth - 6, height: height, alignment: .topLeading)
        .background(color.opacity(isCancelled ? 0.07 : 0.16), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(isCancelled ? Color.secondary.opacity(0.4) : color)
                .frame(width: 3)
                .padding(.vertical, 4)
        }
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(color.opacity(isCancelled ? 0.1 : 0.2), lineWidth: 1)
        )
        .help("\(store.subjectName(lesson.subjectID)) · \(lesson.timeRange)")
        .padding(.horizontal, 3)
    }

    private func blockOffset(_ lesson: Lesson) -> CGFloat {
        CGFloat(lesson.startMinutes - dayStart) / 60 * hourHeight
    }

    private var nowOffset: CGFloat {
        CGFloat(max(0, DateKit.minutesOfDay(Date()) - dayStart)) / 60 * hourHeight
    }

    private func dayFreeMinutes(_ lessons: [Lesson]) -> Int? {
        let active = lessons.filter { $0.kind != .cancelled }.sorted { $0.startMinutes < $1.startMinutes }
        guard let first = active.first else { return nil }
        var free = 0
        var cursor = min(store.data.settings.schoolStartMinutes, first.startMinutes)
        for lesson in active {
            if lesson.startMinutes - cursor >= 15 { free += lesson.startMinutes - cursor }
            cursor = max(cursor, lesson.endMinutes)
        }
        return free
    }

    private func isToday(_ date: Date) -> Bool {
        DateKit.isSameDay(date, Date())
    }

    // MARK: - Tagesansicht

    private var dayView: some View {
        let lessons = store.lessons(on: anchor)
        return VStack(alignment: .leading, spacing: SWSpacing.md) {
            HStack {
                Text("\(DateKit.weekdayName(DateKit.weekdayNumber(anchor))), \(DateKit.format(anchor, choice: .longGerman))")
                    .font(SWFont.sectionTitle)
                if let free = dayFreeMinutes(lessons), free > 0 {
                    SWBadge(text: "\(free) Min. frei", tint: .teal, symbol: "cup.and.saucer")
                }
                if let holiday = DateKit.activeHoliday(on: anchor, holidays: store.data.holidays) {
                    SWBadge(text: holiday.name, tint: .orange, symbol: "sun.max.fill")
                }
                Spacer()
                Text("\(lessons.count) Stunden")
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)
            }
            if lessons.isEmpty {
                SWCard {
                    SWEmptyState(
                        symbol: "cup.and.saucer",
                        title: "Kein Unterricht",
                        message: DateKit.isSchoolDay(anchor, weekdays: store.schoolWeekdays, holidays: store.data.holidays)
                            ? "Für diesen Tag sind keine Stunden eingetragen."
                            : "Dieser Tag ist kein Berufsschultag.",
                        actionTitle: "Stunde eintragen",
                        action: { sheet = .new }
                    )
                }
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(lessons.enumerated()), id: \.element.id) { index, lesson in
                        dayRow(lesson, isNext: index == 0 && DateKit.isToday(anchor) && lesson.startMinutes > DateKit.minutesOfDay(Date()))
                        if index < lessons.count - 1 {
                            Divider().padding(.leading, 74)
                        }
                    }
                }
                .padding(.vertical, SWSpacing.xxs)
                .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.lg, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: SWRadius.lg, style: .continuous)
                        .strokeBorder(Color.swStroke, lineWidth: 1)
                )
            }
        }
    }

    private func dayRow(_ lesson: Lesson, isNext: Bool) -> some View {
        let color = store.subjectColor(lesson.subjectID)
        let cancelled = lesson.kind == .cancelled
        return HStack(spacing: SWSpacing.md) {
            VStack(spacing: 0) {
                Text(DateKit.time(lesson.startMinutes))
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                Text(DateKit.time(lesson.endMinutes))
                    .font(.system(size: 9, design: .rounded))
                    .foregroundStyle(.tertiary)
            }
            .frame(width: 46)

            RoundedRectangle(cornerRadius: 2)
                .fill(cancelled ? Color.secondary.opacity(0.4) : color)
                .frame(width: 3, height: 36)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(store.subjectName(lesson.subjectID))
                        .font(SWFont.bodyStrong)
                        .strikethrough(cancelled)
                        .foregroundStyle(cancelled ? Color.secondary : Color.primary)
                    if lesson.kind != .regular {
                        SWBadge(
                            text: lesson.kind.title,
                            tint: lesson.kind == .cancelled ? .red : .orange,
                            symbol: lesson.kind.symbol
                        )
                    }
                    if lesson.isExternal {
                        SWBadge(text: "WebUntis", tint: .indigo, symbol: "arrow.triangle.2.circlepath")
                    }
                    if isNext {
                        SWBadge(text: "Als Nächstes", tint: .indigo, filled: true)
                    }
                }
                Text(lessonSubtitle(lesson))
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            SWIconButton(symbol: "pencil", help: "Bearbeiten") {
                sheet = .edit(lesson)
            }
            SWIconButton(symbol: "trash", help: "Löschen", tint: .red) {
                pendingDelete = lesson
            }
        }
        .padding(.horizontal, SWSpacing.md)
        .padding(.vertical, 9)
        .contentShape(Rectangle())
        .onTapGesture { sheet = .edit(lesson) }
        .contextMenu {
            Button("Bearbeiten") { sheet = .edit(lesson) }
            Button("Duplizieren") { duplicate(lesson) }
            Divider()
            Button("Löschen", role: .destructive) { pendingDelete = lesson }
        }
    }

    private func lessonSubtitle(_ lesson: Lesson) -> String {
        var parts: [String] = []
        if let teacher = store.teacher(lesson.teacherID) { parts.append(teacher.name) }
        if !lesson.room.isEmpty { parts.append("Raum \(lesson.room)") }
        if !lesson.studentGroup.isEmpty { parts.append(lesson.studentGroup) }
        if !lesson.className.isEmpty { parts.append(lesson.className) }
        if !lesson.note.isEmpty { parts.append(lesson.note) }
        return parts.isEmpty ? "Keine weiteren Angaben" : parts.joined(separator: " · ")
    }

    // MARK: - Monatsansicht

    private var monthView: some View {
        VStack(alignment: .leading, spacing: SWSpacing.sm) {
            HStack(spacing: 0) {
                ForEach(1...7, id: \.self) { weekday in
                    Text(DateKit.weekdayShort(weekday).uppercased())
                        .font(.system(size: 9, weight: .semibold))
                        .tracking(0.4)
                        .foregroundStyle(.tertiary)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.vertical, 4)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 60), spacing: 4), count: 7), spacing: 4) {
                ForEach(Array(DateKit.monthGrid(for: anchor).enumerated()), id: \.offset) { _, date in
                    if let date {
                        monthCell(date)
                    } else {
                        Color.clear.frame(height: 82)
                    }
                }
            }
        }
    }

    private func monthCell(_ date: Date) -> some View {
        let holiday = DateKit.activeHoliday(on: date, holidays: store.data.holidays)
        let lessons = store.lessons(on: date)
        let isCurrentMonth = DateKit.calendar.isDate(date, equalTo: anchor, toGranularity: .month)
        return Button {
            anchor = date
            mode = .day
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text("\(DateKit.calendar.component(.day, from: date))")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(isToday(date) ? Color.white : isCurrentMonth ? Color.primary : Color.secondary)
                        .frame(width: 20, height: 20)
                        .background(isToday(date) ? Color.indigo : Color.clear, in: Circle())
                    Spacer()
                    if !lessons.isEmpty {
                        Text("\(lessons.count)")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.secondary)
                    }
                }
                if let holiday {
                    Text(holiday.name)
                        .font(.system(size: 8))
                        .foregroundStyle(.orange)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                HStack(spacing: 2) {
                    ForEach(Array(lessons.prefix(5))) { lesson in
                        Circle()
                            .fill(store.subjectColor(lesson.subjectID))
                            .frame(width: 4, height: 4)
                    }
                }
            }
            .padding(5)
            .frame(maxWidth: .infinity, minHeight: 78, alignment: .topLeading)
            .background(isCurrentMonth ? Color.swSurface : Color.swSurface.opacity(0.4), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(isToday(date) ? Color.indigo.opacity(0.4) : Color.swStroke, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .help(holiday?.name ?? "\(lessons.count) Stunden")
    }

    // MARK: - Aktionen

    private func save(_ lesson: Lesson) {
        var lesson = lesson
        let isNew = store.data.lessons.first(where: { $0.id == lesson.id }) == nil
        let wasExternal = lesson.origin == .webUntis
        if wasExternal {
            // Lokale Bearbeitung löst die Stunde bewusst von WebUntis, damit
            // die nächste Synchronisation die Änderung nicht überschreibt.
            lesson.origin = .manual
            lesson.externalID = nil
            lesson.lastSyncedAt = nil
            lesson.date = nil
            if lesson.note.isEmpty { lesson.note = "Aus WebUntis übernommen" }
        }
        store.upsert(lesson, in: \.lessons)
        store.log(
            isNew ? "Stunde \(store.subjectCode(lesson.subjectID)) am \(DateKit.weekdayName(lesson.weekday)) angelegt" : "Stunde \(store.subjectCode(lesson.subjectID)) bearbeitet",
            symbol: "tablecells"
        )
        if wasExternal {
            app.showToast("Als lokale Stunde übernommen", symbol: "pencil")
        } else {
            app.showToast(isNew ? "Stunde angelegt" : "Stunde gespeichert")
        }
        sheet = nil
    }

    private func duplicate(_ lesson: Lesson) {
        var copy = lesson
        copy.id = UUID()
        copy.origin = .manual
        copy.externalID = nil
        copy.lastSyncedAt = nil
        copy.date = nil
        store.upsert(copy, in: \.lessons)
        app.showToast("Stunde dupliziert")
    }

    private func setKind(_ kind: LessonKind, for lesson: Lesson) {
        var copy = lesson
        copy.kind = kind
        store.upsert(copy, in: \.lessons)
        store.log("\(store.subjectCode(lesson.subjectID)) als \(kind.title) markiert", symbol: kind.symbol)
        app.showToast("\(kind.title) gespeichert")
    }

    private func moveLesson(id: UUID, to weekday: Int) {
        guard let index = store.data.lessons.firstIndex(where: { $0.id == id }) else { return }
        let lesson = store.data.lessons[index]
        guard lesson.weekday != weekday else { return }
        let wasExternal = lesson.origin == .webUntis
        store.update { data in
            guard let idx = data.lessons.firstIndex(where: { $0.id == id }) else { return }
            data.lessons[idx].weekday = weekday
            if data.lessons[idx].origin == .webUntis {
                data.lessons[idx].origin = .manual
                data.lessons[idx].externalID = nil
                data.lessons[idx].lastSyncedAt = nil
                data.lessons[idx].date = nil
            }
        }
        store.log("Stunde auf \(DateKit.weekdayName(weekday)) verschoben", symbol: "arrow.left.arrow.right")
        if wasExternal {
            app.showToast("Stunde lokal nach \(DateKit.weekdayName(weekday)) verschoben", symbol: "arrow.left.arrow.right")
        } else {
            app.showToast("Stunde nach \(DateKit.weekdayName(weekday)) verschoben")
        }
    }
}

// MARK: - Sheet-Auswahl

enum ScheduleLessonSheet: Identifiable {
    case new
    case edit(Lesson)

    var id: String {
        switch self {
        case .new: return "new"
        case .edit(let lesson): return lesson.id.uuidString
        }
    }

    var lesson: Lesson? {
        switch self {
        case .new: return nil
        case .edit(let lesson): return lesson
        }
    }
}

// MARK: - Editor

struct ScheduleLessonEditorView: View {
    @Environment(SchoolStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let existing: Lesson?
    let defaultWeekday: Int
    let defaultTermID: UUID?
    let onSave: (Lesson) -> Void
    let onDelete: (Lesson) -> Void

    @State private var subjectID: UUID?
    @State private var weekday: Int
    @State private var startDate: Date
    @State private var endDate: Date
    @State private var teacherID: UUID?
    @State private var room: String
    @State private var kind: LessonKind
    @State private var termID: UUID?
    @State private var note: String
    @State private var errorMessage: String?

    init(lesson: Lesson?, defaultWeekday: Int, defaultTermID: UUID?, onSave: @escaping (Lesson) -> Void, onDelete: @escaping (Lesson) -> Void) {
        self.existing = lesson
        self.defaultWeekday = defaultWeekday
        self.defaultTermID = defaultTermID
        self.onSave = onSave
        self.onDelete = onDelete
        let today = Date()
        _subjectID = State(initialValue: lesson?.subjectID)
        _weekday = State(initialValue: lesson?.weekday ?? defaultWeekday)
        _startDate = State(initialValue: DateKit.date(on: today, minutes: lesson?.startMinutes ?? (8 * 60)))
        _endDate = State(initialValue: DateKit.date(on: today, minutes: lesson?.endMinutes ?? (9 * 60 + 30)))
        _teacherID = State(initialValue: lesson?.teacherID)
        _room = State(initialValue: lesson?.room ?? "")
        _kind = State(initialValue: lesson?.kind ?? .regular)
        _termID = State(initialValue: lesson?.termID ?? defaultTermID)
        _note = State(initialValue: lesson?.note ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.md) {
            HStack {
                Label(existing == nil ? "Neue Stunde" : "Stunde bearbeiten", systemImage: "tablecells")
                    .font(SWFont.sectionTitle)
                if existing?.isExternal == true {
                    SWBadge(text: "WebUntis", tint: .indigo, symbol: "arrow.triangle.2.circlepath")
                }
                Spacer()
                Text(existing.map { "\(DateKit.weekdayShort($0.weekday)) · \($0.timeRange)" } ?? "Wöchentlich")
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)
            }

            if existing?.isExternal == true {
                Label("Diese Stunde stammt aus WebUntis. Beim Speichern wird sie zu einer lokalen, wöchentlichen Stunde und nicht mehr automatisch aktualisiert.", systemImage: "arrow.triangle.2.circlepath")
                    .font(SWFont.caption)
                    .foregroundStyle(.indigo)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.indigo.opacity(0.08), in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
            }

            Divider().opacity(0.6)

            ScrollView {
                VStack(spacing: SWSpacing.sm) {
                    formRow("Fach") {
                        Picker("Fach", selection: $subjectID) {
                            Text("Bitte wählen").tag(UUID?.none)
                            ForEach(store.sortedSubjects) { subject in
                                Text("\(subject.shortCode) · \(subject.name)").tag(Optional(subject.id))
                            }
                        }
                        .labelsHidden()
                        .frame(maxWidth: .infinity)
                    }

                    formRow("Wochentag") {
                        Picker("Wochentag", selection: $weekday) {
                            ForEach(1...7, id: \.self) { day in
                                Text(DateKit.weekdayName(day)).tag(day)
                            }
                        }
                        .labelsHidden()
                        .frame(maxWidth: .infinity)
                    }

                    formRow("Beginn") {
                        DatePicker("", selection: $startDate, displayedComponents: .hourAndMinute)
                            .labelsHidden()
                            .datePickerStyle(.compact)
                    }

                    formRow("Ende") {
                        DatePicker("", selection: $endDate, displayedComponents: .hourAndMinute)
                            .labelsHidden()
                            .datePickerStyle(.compact)
                    }

                    formRow("Art") {
                        Picker("Art", selection: $kind) {
                            ForEach(LessonKind.allCases) { kind in
                                Text(kind.title).tag(kind)
                            }
                        }
                        .labelsHidden()
                        .frame(maxWidth: .infinity)
                    }

                    formRow("Lehrkraft") {
                        Picker("Lehrkraft", selection: $teacherID) {
                            Text("Keine Angabe").tag(UUID?.none)
                            ForEach(store.sortedTeachers) { teacher in
                                Text(teacher.name).tag(Optional(teacher.id))
                            }
                        }
                        .labelsHidden()
                        .frame(maxWidth: .infinity)
                    }

                    formRow("Raum") {
                        TextField("z. B. B 2.14", text: $room)
                            .textFieldStyle(.roundedBorder)
                    }

                    if store.data.terms.count > 1 {
                        formRow("Halbjahr") {
                            Picker("Halbjahr", selection: $termID) {
                                Text("Alle Halbjahre").tag(UUID?.none)
                                ForEach(store.sortedTerms) { term in
                                    Text(term.name).tag(Optional(term.id))
                                }
                            }
                            .labelsHidden()
                            .frame(maxWidth: .infinity)
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Notiz")
                            .font(SWFont.caption)
                            .foregroundStyle(.secondary)
                        TextField("Optional", text: $note, axis: .vertical)
                            .lineLimit(2...4)
                            .textFieldStyle(.roundedBorder)
                    }

                    if let errorMessage {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(SWFont.caption)
                            .foregroundStyle(.red)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    if teacherID != nil, let subject = store.subject(subjectID), subject.teacherID == nil {
                        Text("Hinweis: Die Lehrkraft wird nur dieser Stunde zugeordnet. Du kannst sie auch im Fach hinterlegen.")
                            .font(SWFont.tiny)
                            .foregroundStyle(.tertiary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.vertical, SWSpacing.xxs)
            }

            Divider().opacity(0.6)

            HStack {
                if let existing {
                    Button("Löschen", role: .destructive) {
                        onDelete(existing)
                    }
                    .buttonStyle(SWSecondaryButtonStyle())
                }
                Spacer()
                Button("Abbrechen") { dismiss() }
                    .buttonStyle(SWSecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button(existing == nil ? "Anlegen" : "Speichern") { save() }
                    .buttonStyle(SWPrimaryButtonStyle(tint: .indigo))
                    .keyboardShortcut(.defaultAction)
                    .disabled(subjectID == nil)
            }
        }
        .padding(SWSpacing.lg)
        .frame(width: 470, height: 560, alignment: .top)
        .background(Color.swCanvas)
    }

    private func formRow<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: SWSpacing.sm) {
            Text(title)
                .font(SWFont.body)
                .foregroundStyle(.secondary)
                .frame(width: 90, alignment: .leading)
            content()
        }
    }

    private func save() {
        guard let subjectID else {
            errorMessage = "Bitte ein Fach auswählen."
            return
        }
        let start = DateKit.minutesOfDay(startDate)
        let end = DateKit.minutesOfDay(endDate)
        guard end > start else {
            errorMessage = "Das Ende muss nach dem Beginn liegen."
            return
        }
        var lesson = existing ?? Lesson(
            termID: termID,
            weekday: weekday,
            startMinutes: start,
            endMinutes: end,
            subjectID: subjectID
        )
        lesson.subjectID = subjectID
        lesson.weekday = weekday
        lesson.startMinutes = start
        lesson.endMinutes = end
        lesson.teacherID = teacherID
        lesson.room = room.trimmingCharacters(in: .whitespaces)
        lesson.kind = kind
        lesson.termID = termID
        lesson.note = note.trimmingCharacters(in: .whitespaces)
        onSave(lesson)
        dismiss()
    }
}
