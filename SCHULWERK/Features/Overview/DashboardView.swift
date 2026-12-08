import SwiftUI

struct DashboardView: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app
    @Environment(\.openWindow) private var openWindow

    @State private var widgetSettingsPresented = false
    @State private var noticeEditorPresented = false
    @State private var editingNotice: Notice?
    @State private var noticeToDelete: Notice?

    private var orderedWidgets: [DashboardWidgetID] {
        store.data.settings.dashboard.visibleWidgets
    }

    private var widgetRows: [[DashboardWidgetID]] {
        var rows: [[DashboardWidgetID]] = []
        var pending: DashboardWidgetID?
        for id in orderedWidgets {
            if id.isWideDashboardWidget {
                if let waiting = pending { rows.append([waiting]) }
                pending = nil
                rows.append([id])
            } else if let waiting = pending {
                rows.append([waiting, id])
                pending = nil
            } else {
                pending = id
            }
        }
        if let waiting = pending { rows.append([waiting]) }
        return rows
    }

    var body: some View {
        SWPage(
            title: "Dashboard",
            subtitle: store.dashboardSubtitle,
            symbol: "square.grid.2x2.fill",
            tint: store.accentColor
        ) {
            hero

            HStack(spacing: SWSpacing.xs) {
                Button {
                    app.section = .tasks
                    app.pendingNewAssignment += 1
                } label: {
                    Label("Aufgabe", systemImage: "plus.circle.fill")
                }
                .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))

                Button {
                    openWindow(id: "quickEntry")
                } label: {
                    Label("Schnelleingabe", systemImage: "bolt.fill")
                }
                .buttonStyle(SWSecondaryButtonStyle())

                Button {
                    app.section = .notes
                } label: {
                    Label("Notiz", systemImage: "note.text")
                }
                .buttonStyle(SWSecondaryButtonStyle())

                Spacer()

                Button {
                    widgetSettingsPresented = true
                } label: {
                    Label("Widgets anpassen", systemImage: "slider.horizontal.3")
                }
                .buttonStyle(SWSecondaryButtonStyle())
                .accessibilityLabel("Dashboard-Widgets anpassen")
            }

            DashboardSchoolDayCard()

            if let overview = SmartOverview.build(store: store) {
                overviewCard(overview)
            }

            if orderedWidgets.isEmpty {
                SWCard {
                    SWEmptyState(
                        symbol: "square.grid.2x2",
                        title: "Alle Widgets sind ausgeblendet",
                        message: "Blende Widgets ein, um deinen Berufsschulalltag auf einen Blick zu sehen.",
                        actionTitle: "Widgets einblenden",
                        action: { widgetSettingsPresented = true }
                    )
                }
            } else {
                ForEach(Array(widgetRows.enumerated()), id: \.offset) { _, row in
                    HStack(alignment: .top, spacing: SWSpacing.lg) {
                        ForEach(row) { id in
                            dashboardWidget(id)
                                .frame(maxWidth: .infinity, alignment: .topLeading)
                        }
                        if row.count == 1, !row[0].isWideDashboardWidget {
                            Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $widgetSettingsPresented) {
            DashWidgetSettingsSheet()
                .environment(store)
                .environment(app)
        }
        .sheet(isPresented: $noticeEditorPresented) {
            DashNoticeEditor(notice: editingNotice)
                .environment(store)
                .environment(app)
        }
        .confirmationDialog(
            "Mitteilung löschen?",
            isPresented: Binding(
                get: { noticeToDelete != nil },
                set: { if !$0 { noticeToDelete = nil } }
            ),
            presenting: noticeToDelete
        ) { notice in
            Button("„\(notice.title)“ löschen", role: .destructive) {
                store.delete(id: notice.id, from: \.notices)
                store.log("Mitteilung gelöscht", symbol: "trash")
                app.showToast("Mitteilung gelöscht", symbol: "trash")
                noticeToDelete = nil
            }
            Button("Abbrechen", role: .cancel) { noticeToDelete = nil }
        } message: { _ in
            Text("Diese Aktion kann nicht rückgängig gemacht werden.")
        }
    }

    // MARK: - Hero

    private var hero: some View {
        VStack(alignment: .leading, spacing: SWSpacing.lg) {
            HStack(alignment: .top, spacing: SWSpacing.lg) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(DateKit.format(Date(), choice: .longGerman))
                        .font(SWFont.caption)
                        .foregroundStyle(.white.opacity(0.7))
                    Text(greeting)
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(.white)
                    Text(heroSubtitle)
                        .font(SWFont.secondary)
                        .foregroundStyle(.white.opacity(0.68))
                        .lineLimit(2)
                }
                Spacer(minLength: SWSpacing.md)
                trainingBadge
            }

            Rectangle()
                .fill(Color.white.opacity(0.12))
                .frame(height: 1)

            HStack(spacing: 0) {
                heroMetric(
                    title: "Nächster Schultag",
                    value: store.nextSchoolDay.map { DateKit.relativeShort($0) } ?? "–",
                    detail: nextSchoolDayDetail,
                    symbol: "calendar.badge.clock"
                ) {
                    app.section = .schedule
                }
                heroDivider
                heroMetric(
                    title: "Nächste Prüfung",
                    value: nextExamValue,
                    detail: store.upcomingExams.first.map { store.subjectName($0.subjectID) } ?? "Keine geplant",
                    symbol: "doc.text.fill"
                ) {
                    app.section = .exams
                }
                heroDivider
                heroMetric(
                    title: "Offene Aufgaben",
                    value: "\(store.openAssignments.count)",
                    detail: store.overdueAssignments.isEmpty ? "Nichts überfällig" : "\(store.overdueAssignments.count) überfällig",
                    symbol: "checklist"
                ) {
                    app.section = .tasks
                }
                heroDivider
                heroMetric(
                    title: "Durchschnitt",
                    value: GradingEngine.display(store.overallAverage, system: store.gradeSystem),
                    detail: store.overallAverage == nil ? "Noch keine Noten" : "Aktuelles Lehrjahr",
                    symbol: "chart.bar.fill"
                ) {
                    app.section = .grades
                }
            }
        }
        .padding(SWSpacing.xl)
        .background(
            ZStack {
                LinearGradient(
                    colors: [Color(hex: "#1B2547"), Color(hex: "#2E3D72"), store.accentColor.opacity(0.82)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Circle()
                    .fill(Color.white.opacity(0.06))
                    .frame(width: 320, height: 320)
                    .offset(x: 300, y: -180)
                Circle()
                    .fill(Color.white.opacity(0.045))
                    .frame(width: 260, height: 260)
                    .offset(x: -240, y: 170)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: SWRadius.xl, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: SWRadius.xl, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.18), radius: 18, x: 0, y: 8)
    }

    private var heroSubtitle: String {
        if let year = store.activeTrainingYear {
            return "\(year.name) · \(store.data.student.program)"
        }
        return store.data.student.program
    }

    private var greeting: String {
        let hour = DateKit.calendar.component(.hour, from: Date())
        let prefix = hour < 11 ? "Guten Morgen" : (hour < 18 ? "Guten Tag" : "Guten Abend")
        let name = store.data.student.firstName.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "\(prefix)!" : "\(prefix), \(name)."
    }

    private var nextExamValue: String {
        guard let exam = store.upcomingExams.first else { return "–" }
        return DateKit.relativeShort(exam.date)
    }

    private var nextSchoolDayDetail: String {
        guard let next = store.nextSchoolDay else { return "Keine Schultage konfiguriert" }
        let lessons = store.lessons(on: next)
        if lessons.isEmpty { return "Keine Stunden eingetragen" }
        let first = DateKit.time(lessons[0].startMinutes, use24h: store.data.settings.use24HourClock)
        return "\(lessons.count) Stunden ab \(first)"
    }

    private var trainingBadge: some View {
        VStack(spacing: 5) {
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.18), lineWidth: 6)
                Circle()
                    .trim(from: 0, to: max(0.001, min(1, store.trainingProgress)))
                    .stroke(Color.white, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(Int((store.trainingProgress * 100).rounded())) %")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
            }
            .frame(width: 68, height: 68)
            Text("Ausbildung")
                .font(SWFont.tiny)
                .foregroundStyle(.white.opacity(0.72))
            Text("noch \(store.trainingDaysRemaining) Tage")
                .font(.system(size: 9))
                .foregroundStyle(.white.opacity(0.5))
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Ausbildungsfortschritt \(Int(store.trainingProgress * 100)) Prozent")
    }

    private var heroDivider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.12))
            .frame(width: 1, height: 40)
            .padding(.horizontal, SWSpacing.md)
    }

    private func heroMetric(title: String, value: String, detail: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Image(systemName: symbol)
                        .font(.system(size: 9, weight: .semibold))
                    Text(title)
                        .font(SWFont.tiny)
                        .lineLimit(1)
                }
                .foregroundStyle(.white.opacity(0.6))
                Text(value)
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(detail)
                    .font(.system(size: 9.5))
                    .foregroundStyle(.white.opacity(0.48))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Widgets

    private func dashboardWidget(_ id: DashboardWidgetID) -> some View {
        SWCard(padding: SWSpacing.md) {
            HStack(spacing: SWSpacing.xs) {
                Image(systemName: id.symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(id.dashboardTint(store: store))
                Text(id.title)
                    .font(SWFont.sectionTitle)
                Spacer()
                Menu {
                    Button("Ausblenden", systemImage: "eye.slash") {
                        hideWidget(id)
                    }
                    Button("Widgets anpassen …", systemImage: "slider.horizontal.3") {
                        widgetSettingsPresented = true
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.tertiary)
                        .frame(width: 20, height: 18)
                        .contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("Optionen für \(id.title)")
            }
            widgetContent(id)
        }
    }

    @ViewBuilder
    private func widgetContent(_ id: DashboardWidgetID) -> some View {
        switch id {
        case .nextSchoolDay: nextSchoolDayWidget
        case .webUntis: DashboardWebUntisWidget()
        case .todaySchedule: todayScheduleWidget
        case .upcomingExams: upcomingExamsWidget
        case .openTasks: openTasksWidget
        case .gradeOverview: gradeOverviewWidget
        case .learningProgress: learningProgressWidget
        case .recentActivity: recentActivityWidget
        case .notices: noticesWidget
        }
    }

    private var nextSchoolDayWidget: some View {
        Group {
            if let next = store.nextSchoolDay {
                HStack(spacing: SWSpacing.md) {
                    VStack(spacing: 0) {
                        Text(DateKit.weekdayShort(DateKit.weekdayNumber(next)).uppercased())
                            .font(SWFont.tiny)
                            .foregroundStyle(store.accentColor)
                        Text("\(DateKit.calendar.component(.day, from: next))")
                            .font(.system(size: 30, weight: .bold, design: .rounded))
                        Text(DateKit.monthNameShort(next))
                            .font(SWFont.tiny)
                            .foregroundStyle(.secondary)
                    }
                    .frame(width: 54)
                    .padding(.vertical, 6)
                    .background(store.accentColor.opacity(0.09), in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))

                    VStack(alignment: .leading, spacing: 3) {
                        Text(DateKit.relativeShort(next))
                            .font(SWFont.bodyStrong)
                        Text(DateKit.format(next, choice: store.data.settings.dateFormat))
                            .font(SWFont.caption)
                            .foregroundStyle(.secondary)
                        let lessons = store.lessons(on: next)
                        if lessons.isEmpty {
                            Text("Keine Stunden eingetragen")
                                .font(SWFont.tiny)
                                .foregroundStyle(.tertiary)
                        } else {
                            Text("\(lessons.count) Stunden · \(store.subjectName(lessons[0].subjectID))")
                                .font(SWFont.tiny)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                    SWIconButton(symbol: "arrow.up.right", help: "Stundenplan öffnen", tint: store.accentColor) {
                        app.section = .schedule
                    }
                }
                if let holiday = store.holidayName(on: next) {
                    HStack(spacing: 4) {
                        Image(systemName: "beach.umbrella.fill")
                        Text(holiday)
                    }
                    .font(SWFont.tiny)
                    .foregroundStyle(.orange)
                }
            } else {
                SWEmptyState(
                    symbol: "calendar.badge.exclamationmark",
                    title: "Keine Schultage",
                    message: "Verbinde WebUntis oder lege Berufsschultage in den Einstellungen fest.",
                    actionTitle: "Einstellungen",
                    action: { app.section = .settings }
                )
            }
        }
    }

    private var todayScheduleWidget: some View {
        let day = store.isSchoolDay(Date()) ? Date() : store.nextSchoolDay
        let lessons = day.map { store.lessons(on: $0) } ?? []
        return VStack(alignment: .leading, spacing: SWSpacing.xs) {
            if let day, !DateKit.isToday(day) {
                Text("Nächster Berufsschultag: \(DateKit.relativeLabel(day, choice: store.data.settings.dateFormat))")
                    .font(SWFont.tiny)
                    .foregroundStyle(.secondary)
            } else if let next = store.nextLesson(), DateKit.isToday(next.date) {
                HStack(spacing: SWSpacing.xs) {
                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(store.accentColor)
                    Text("Nächste Stunde")
                        .font(SWFont.tiny)
                        .foregroundStyle(.secondary)
                    Text("\(DateKit.time(DateKit.minutesOfDay(next.date), use24h: store.data.settings.use24HourClock)) · \(store.subjectName(next.lesson.subjectID))")
                        .font(SWFont.tiny.weight(.semibold))
                        .foregroundStyle(.primary)
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(store.accentColor.opacity(0.08), in: Capsule())
            }
            if lessons.isEmpty {
                HStack(spacing: SWSpacing.xs) {
                    Image(systemName: "cup.and.saucer.fill")
                        .foregroundStyle(.orange)
                    Text(day == nil ? "Keine Schultage konfiguriert." : "Kein Unterricht eingetragen.")
                        .font(SWFont.secondary)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, SWSpacing.xs)
            } else {
                ForEach(lessons.prefix(6)) { lesson in
                    HStack(spacing: SWSpacing.xs) {
                        Text(DateKit.time(lesson.startMinutes, use24h: store.data.settings.use24HourClock))
                            .font(SWFont.monoSmall)
                            .foregroundStyle(.secondary)
                            .frame(width: 40, alignment: .leading)
                        RoundedRectangle(cornerRadius: 2)
                            .fill(store.subjectColor(lesson.subjectID))
                            .frame(width: 3, height: 22)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(store.subjectName(lesson.subjectID))
                                .font(SWFont.bodyStrong)
                                .lineLimit(1)
                            Text(lessonSubtitle(lesson))
                                .font(SWFont.tiny)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        Text(DateKit.time(lesson.endMinutes, use24h: store.data.settings.use24HourClock))
                            .font(SWFont.tiny)
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.vertical, 2)
                    if lesson.id != lessons.prefix(6).last?.id {
                        Divider().opacity(0.35)
                    }
                }
                HStack {
                    Spacer()
                    Button("Stundenplan öffnen") { app.section = .schedule }
                        .buttonStyle(.link)
                        .font(SWFont.caption)
                }
                .padding(.top, 2)
            }
        }
    }

    private var upcomingExamsWidget: some View {
        Group {
            if store.upcomingExams.isEmpty {
                SWEmptyState(
                    symbol: "doc.text",
                    title: "Keine Prüfungen geplant",
                    message: "Trage Klassenarbeiten und Prüfungen ein, um den Countdown im Blick zu behalten.",
                    actionTitle: "Prüfung anlegen",
                    action: { app.section = .exams }
                )
            } else {
                VStack(spacing: SWSpacing.xs) {
                    ForEach(store.upcomingExams.prefix(3)) { exam in
                        Button {
                            app.selectedExamID = exam.id
                            app.section = .exams
                        } label: {
                            HStack(spacing: SWSpacing.xs) {
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(store.subjectColor(exam.subjectID))
                                    .frame(width: 3, height: 28)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(exam.title)
                                        .font(SWFont.bodyStrong)
                                        .lineLimit(1)
                                    Text("\(exam.kind.title) · \(store.subjectName(exam.subjectID))")
                                        .font(SWFont.tiny)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 4)
                                SWBadge(text: examCountdown(exam), tint: exam.daysUntil <= 3 ? .orange : .secondary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    HStack {
                        Spacer()
                        Button("Alle Prüfungen") { app.section = .exams }
                            .buttonStyle(.link)
                            .font(SWFont.caption)
                    }
                }
            }
        }
    }

    private var openTasksWidget: some View {
        Group {
            if store.openAssignments.isEmpty {
                SWEmptyState(
                    symbol: "checkmark.circle",
                    title: "Alles erledigt",
                    message: "Es sind keine offenen Aufgaben vorhanden.",
                    actionTitle: "Aufgabe anlegen",
                    action: {
                        app.section = .tasks
                        app.pendingNewAssignment += 1
                    }
                )
            } else {
                VStack(spacing: SWSpacing.xs) {
                    ForEach(store.openAssignments.prefix(5)) { task in
                        HStack(spacing: SWSpacing.xs) {
                            Button {
                                complete(task)
                            } label: {
                                Image(systemName: "circle")
                                    .font(.system(size: 13))
                                    .foregroundStyle(task.isOverdue ? Color.red : Color.secondary)
                            }
                            .buttonStyle(.plain)
                            .help("Als erledigt markieren")
                            .accessibilityLabel("\(task.title) als erledigt markieren")
                            VStack(alignment: .leading, spacing: 1) {
                                Text(task.title)
                                    .font(SWFont.body)
                                    .lineLimit(1)
                                Text(taskSubtitle(task))
                                    .font(SWFont.tiny)
                                    .foregroundStyle(task.isOverdue ? Color.red : Color.secondary)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 4)
                            if task.priority == .high {
                                Image(systemName: "exclamationmark.2")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(.orange)
                                    .help("Hohe Priorität")
                            }
                        }
                        .padding(.vertical, 1)
                    }
                    HStack {
                        Text("\(store.openAssignments.count) offen")
                            .font(SWFont.tiny)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Alle Aufgaben") { app.section = .tasks }
                            .buttonStyle(.link)
                            .font(SWFont.caption)
                    }
                }
            }
        }
    }

    private var gradeOverviewWidget: some View {
        Group {
            if store.data.grades.isEmpty {
                SWEmptyState(
                    symbol: "chart.bar.doc.horizontal",
                    title: "Noch keine Noten",
                    message: "Sobald du Noten einträgst, erscheint hier dein Durchschnitt.",
                    actionTitle: "Note eintragen",
                    action: { app.section = .grades }
                )
            } else {
                VStack(alignment: .leading, spacing: SWSpacing.sm) {
                    HStack(spacing: SWSpacing.sm) {
                        SWGradeBadge(grade: store.overallAverage, system: store.gradeSystem, size: 52)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Lehrjahresdurchschnitt")
                                .font(SWFont.caption)
                                .foregroundStyle(.secondary)
                            Text(GradingEngine.displayLong(store.overallAverage ?? 0, system: store.gradeSystem))
                                .font(SWFont.bodyStrong)
                            if let trend = GradingEngine.trend(store.data.grades) {
                                HStack(spacing: 3) {
                                    Image(systemName: trend > 0.01 ? "arrow.up.right" : (trend < -0.01 ? "arrow.down.right" : "arrow.right"))
                                        .font(.system(size: 8, weight: .bold))
                                    Text(trend > 0.01 ? "Verbesserung" : (trend < -0.01 ? "Rückgang" : "stabil"))
                                        .font(SWFont.tiny)
                                }
                                .foregroundStyle(trend > 0.01 ? Color.green : (trend < -0.01 ? Color.orange : Color.secondary))
                            }
                        }
                        Spacer()
                    }

                    ForEach(gradeSubjects.prefix(5)) { subject in
                        HStack(spacing: SWSpacing.xs) {
                            Text(subject.shortCode)
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(store.subjectColor(subject.id))
                                .frame(width: 34, alignment: .leading)
                            SWProgressBar(value: gradeBarValue(for: subject), tint: store.subjectColor(subject.id), height: 5)
                            Text(GradingEngine.display(store.average(for: subject.id), system: store.gradeSystem))
                                .font(SWFont.monoSmall)
                                .foregroundStyle(.secondary)
                                .frame(width: 34, alignment: .trailing)
                        }
                    }

                    HStack {
                        Spacer()
                        Button("Notenübersicht") { app.section = .grades }
                            .buttonStyle(.link)
                            .font(SWFont.caption)
                    }
                }
            }
        }
    }

    private var learningProgressWidget: some View {
        VStack(alignment: .leading, spacing: SWSpacing.sm) {
            HStack(spacing: SWSpacing.md) {
                learningMetric(
                    value: learningTimeLabel,
                    label: "Lernzeit Woche",
                    symbol: "clock.fill",
                    tint: .indigo
                )
                learningMetric(
                    value: "\(store.dueFlashcards)",
                    label: "Karten fällig",
                    symbol: "rectangle.on.rectangle.angled",
                    tint: .orange
                )
                learningMetric(
                    value: "\(Int((store.taskCompletionRate * 100).rounded())) %",
                    label: "Aufgaben erledigt",
                    symbol: "checkmark.seal.fill",
                    tint: .green
                )
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text("Karteikartenfortschritt")
                        .font(SWFont.tiny)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(Int((store.averageDeckProgress * 100).rounded())) %")
                        .font(SWFont.tiny)
                        .foregroundStyle(.secondary)
                }
                SWProgressBar(value: store.averageDeckProgress, tint: .orange, height: 5)
            }

            HStack {
                Button("Lernplaner") { app.section = .studyPlanner }
                    .buttonStyle(.link)
                    .font(SWFont.caption)
                Spacer()
                Button("Karteikarten") { app.section = .flashcards }
                    .buttonStyle(.link)
                    .font(SWFont.caption)
            }
        }
    }

    private func learningMetric(value: String, label: String, symbol: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(tint)
            Text(value)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label)
                .font(.system(size: 9))
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var recentActivityWidget: some View {
        Group {
            if store.data.activities.isEmpty {
                SWEmptyState(
                    symbol: "clock.arrow.circlepath",
                    title: "Noch keine Aktivitäten",
                    message: "Aktionen in SCHULWERK werden hier chronologisch festgehalten."
                )
            } else {
                VStack(alignment: .leading, spacing: SWSpacing.xs) {
                    ForEach(store.data.activities.prefix(5)) { activity in
                        HStack(spacing: SWSpacing.xs) {
                            Image(systemName: activity.symbol)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(store.accentColor)
                                .frame(width: 22, height: 22)
                                .background(store.accentColor.opacity(0.09), in: Circle())
                            VStack(alignment: .leading, spacing: 0) {
                                Text(activity.text)
                                    .font(SWFont.secondary)
                                    .lineLimit(1)
                                Text(DateKit.relativeShort(activity.date))
                                    .font(SWFont.tiny)
                                    .foregroundStyle(.tertiary)
                            }
                            Spacer()
                        }
                    }
                }
            }
        }
    }

    private var noticesWidget: some View {
        VStack(alignment: .leading, spacing: SWSpacing.sm) {
            if store.data.notices.isEmpty {
                SWEmptyState(
                    symbol: "megaphone",
                    title: "Keine Mitteilungen",
                    message: "Halte wichtige Hinweise von der Berufsschule oder aus dem Betrieb fest.",
                    actionTitle: "Mitteilung anlegen",
                    action: {
                        editingNotice = nil
                        noticeEditorPresented = true
                    }
                )
            } else {
                ForEach(sortedNotices.prefix(4)) { notice in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            if notice.isPinned {
                                Image(systemName: "pin.fill")
                                    .font(.system(size: 8))
                                    .foregroundStyle(.orange)
                            }
                            Text(notice.title)
                                .font(SWFont.bodyStrong)
                                .lineLimit(1)
                            Spacer()
                            Text(DateKit.format(notice.date, choice: .ddMMyy))
                                .font(SWFont.tiny)
                                .foregroundStyle(.tertiary)
                        }
                        if !notice.body.isEmpty {
                            Text(notice.body)
                                .font(SWFont.secondary)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                    }
                    .padding(.vertical, 3)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        editingNotice = notice
                        noticeEditorPresented = true
                    }
                    .contextMenu {
                        Button("Bearbeiten", systemImage: "pencil") {
                            editingNotice = notice
                            noticeEditorPresented = true
                        }
                        Button("Anpinnen", systemImage: notice.isPinned ? "pin.slash" : "pin") {
                            var copy = notice
                            copy.isPinned.toggle()
                            store.upsert(copy, in: \.notices)
                        }
                        Divider()
                        Button("Löschen", systemImage: "trash", role: .destructive) {
                            noticeToDelete = notice
                        }
                    }
                }
                HStack {
                    Button {
                        editingNotice = nil
                        noticeEditorPresented = true
                    } label: {
                        Label("Mitteilung", systemImage: "plus")
                    }
                    .buttonStyle(.link)
                    .font(SWFont.caption)
                    Spacer()
                }
            }
        }
    }

    // MARK: - Dein Überblick

    private func overviewCard(_ summary: SmartOverview.Summary) -> some View {
        SWCard(padding: SWSpacing.md) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(store.accentColor)
                    Text("DEIN ÜBERBLICK")
                        .font(.system(size: 9, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(summary.totalOpenCount) offen")
                        .font(SWFont.tiny)
                        .foregroundStyle(.tertiary)
                }

                ForEach(summary.items) { item in
                    Button {
                        openOverviewItem(item)
                    } label: {
                        HStack(spacing: SWSpacing.xs) {
                            Image(systemName: item.symbol)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(overviewTint(item.kind))
                                .frame(width: 18, height: 18)
                                .background(overviewTint(item.kind).opacity(0.10), in: Circle())
                            VStack(alignment: .leading, spacing: 1) {
                                Text(item.title)
                                    .font(SWFont.bodyStrong)
                                    .lineLimit(1)
                                Text(item.subtitle)
                                    .font(SWFont.tiny)
                                    .foregroundStyle(item.kind == .overdue ? Color.red : Color.secondary)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 4)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.vertical, 3)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                if summary.hiddenCount > 0 {
                    HStack {
                        Text("+ \(summary.hiddenCount) weitere offene Einträge")
                            .font(SWFont.tiny)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Aufgaben") { app.section = .tasks }
                            .buttonStyle(.link)
                            .font(SWFont.tiny)
                    }
                    .padding(.top, 2)
                }
            }
        }
    }

    private func overviewTint(_ kind: SmartOverview.Kind) -> Color {
        switch kind {
        case .overdue: return .red
        case .dueSoon: return .orange
        case .exam: return .pink
        case .task: return .blue
        case .reminder: return .teal
        }
    }

    private func openOverviewItem(_ item: SmartOverview.Item) {
        switch item.target {
        case .tasks:
            app.selectedTaskID = item.targetID
            app.section = .tasks
        case .homework:
            app.selectedTaskID = item.targetID
            app.section = .homework
        case .exams:
            app.selectedExamID = item.targetID
            app.section = .exams
        case .calendar:
            app.selectedCalendarDate = item.date ?? Date()
            app.section = .calendar
        }
    }

    // MARK: - Helpers

    private var sortedNotices: [Notice] {
        store.data.notices.sorted {
            if $0.isPinned != $1.isPinned { return $0.isPinned }
            return $0.date > $1.date
        }
    }

    private var gradeSubjects: [Subject] {
        store.sortedSubjects
            .filter { !store.grades(for: $0.id).isEmpty }
            .sorted { (store.average(for: $0.id) ?? 6) < (store.average(for: $1.id) ?? 6) }
    }

    private var learningTimeLabel: String {
        let minutes = store.learningMinutesThisWeek
        if minutes >= 60 { return "\(minutes / 60) h \(minutes % 60) m" }
        return "\(minutes) min"
    }

    private func gradeBarValue(for subject: Subject) -> Double {
        guard let average = store.average(for: subject.id) else { return 0 }
        return max(0.05, min(1, (6 - average) / 5))
    }

    private func lessonSubtitle(_ lesson: Lesson) -> String {
        var parts: [String] = []
        if !lesson.room.isEmpty { parts.append("Raum \(lesson.room)") }
        if lesson.kind != .regular { parts.append(lesson.kind.title) }
        return parts.joined(separator: " · ")
    }

    private func examCountdown(_ exam: Exam) -> String {
        switch exam.daysUntil {
        case 0: return "Heute"
        case 1: return "Morgen"
        default: return "in \(exam.daysUntil) T."
        }
    }

    private func taskSubtitle(_ task: Assignment) -> String {
        var parts: [String] = []
        if task.kind == .homework { parts.append("Hausaufgabe") }
        if let due = task.dueDate { parts.append(DateKit.relativeShort(due)) }
        if let subject = store.subject(task.subjectID) { parts.append(subject.shortCode) }
        return parts.isEmpty ? "Ohne Fälligkeit" : parts.joined(separator: " · ")
    }

    private func complete(_ task: Assignment) {
        var copy = task
        copy.status = .done
        copy.completedAt = Date()
        store.upsert(copy, in: \.assignments)
        store.log("Aufgabe „\(task.title)“ erledigt", symbol: "checkmark.circle.fill")
        app.showToast("Aufgabe erledigt")
        NotificationCenterService.shared.reschedule(store: store)
        DockBadge.update(store: store)
    }

    private func hideWidget(_ id: DashboardWidgetID) {
        withAnimation(.easeInOut(duration: 0.2)) {
            store.update { data in
                data.settings.dashboard.setVisible(false, for: id)
            }
        }
        app.showToast("Widget ausgeblendet", symbol: "eye.slash")
    }
}

// MARK: - Widget-Einstellungen

private struct DashWidgetSettingsSheet: View {
    @Environment(SchoolStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var configs: [DashboardWidgetConfig] = []

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Dashboard-Widgets")
                        .font(SWFont.sectionTitle)
                    Text("Sichtbarkeit festlegen und Reihenfolge ändern.")
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Fertig") { dismiss() }
                    .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
                    .keyboardShortcut(.defaultAction)
            }
            .padding(SWSpacing.lg)

            Divider().opacity(0.5)

            List {
                Section {
                    ForEach(Array(configs.enumerated()), id: \.element.id) { index, config in
                        HStack(spacing: SWSpacing.sm) {
                            Image(systemName: config.id.symbol)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(config.isVisible ? store.accentColor : Color.secondary)
                                .frame(width: 22)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(config.id.title)
                                    .font(SWFont.body)
                                    .foregroundStyle(config.isVisible ? Color.primary : Color.secondary)
                                Text(config.isVisible ? "Sichtbar" : "Ausgeblendet")
                                    .font(SWFont.tiny)
                                    .foregroundStyle(.tertiary)
                            }
                            Spacer()
                            Toggle("", isOn: visibilityBinding(index))
                                .labelsHidden()
                                .toggleStyle(.switch)
                                .controlSize(.mini)
                                .accessibilityLabel("\(config.id.title) anzeigen")
                            VStack(spacing: 1) {
                                Button {
                                    move(index, by: -1)
                                } label: {
                                    Image(systemName: "chevron.up")
                                        .font(.system(size: 8, weight: .bold))
                                }
                                .buttonStyle(.plain)
                                .disabled(index == 0)
                                Button {
                                    move(index, by: 1)
                                } label: {
                                    Image(systemName: "chevron.down")
                                        .font(.system(size: 8, weight: .bold))
                                }
                                .buttonStyle(.plain)
                                .disabled(index >= configs.count - 1)
                            }
                            .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 2)
                    }
                    .onMove { source, destination in
                        configs.move(fromOffsets: source, toOffset: destination)
                        persist()
                    }
                } footer: {
                    Text("Die Reihenfolge gilt für die Anordnung im Dashboard.")
                        .font(SWFont.tiny)
                        .foregroundStyle(.tertiary)
                }
            }
            .listStyle(.inset)

            Divider().opacity(0.5)

            HStack {
                Button("Alle einblenden") {
                    configs = configs.map { config in
                        var copy = config
                        copy.isVisible = true
                        return copy
                    }
                    persist()
                }
                .buttonStyle(.link)
                Button("Zurücksetzen") {
                    configs = DashboardConfig().widgets.sorted { $0.order < $1.order }
                    persist()
                }
                .buttonStyle(.link)
                Spacer()
                Text("\(configs.filter(\.isVisible).count) sichtbar")
                    .font(SWFont.tiny)
                    .foregroundStyle(.tertiary)
            }
            .font(SWFont.caption)
            .padding(SWSpacing.lg)
        }
        .frame(width: 500, height: 500)
        .background(Color.swCanvas)
        .onAppear(perform: load)
    }

    private func load() {
        configs = store.data.settings.dashboard.widgets.sorted { $0.order < $1.order }
        if configs.isEmpty {
            configs = DashboardConfig().widgets
        }
    }

    private func visibilityBinding(_ index: Int) -> Binding<Bool> {
        Binding(
            get: {
                guard configs.indices.contains(index) else { return false }
                return configs[index].isVisible
            },
            set: { value in
                guard configs.indices.contains(index) else { return }
                configs[index].isVisible = value
                persist()
            }
        )
    }

    private func move(_ index: Int, by offset: Int) {
        let target = index + offset
        guard configs.indices.contains(target) else { return }
        withAnimation(.easeInOut(duration: 0.15)) {
            configs.swapAt(index, target)
        }
        persist()
    }

    private func persist() {
        var normalized = configs
        for index in normalized.indices {
            normalized[index].order = index
        }
        configs = normalized
        store.update { data in
            data.settings.dashboard.widgets = normalized
        }
    }
}

// MARK: - Mitteilungseditor

private struct DashNoticeEditor: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss

    let notice: Notice?

    @State private var title: String
    @State private var text: String
    @State private var isPinned: Bool

    init(notice: Notice?) {
        self.notice = notice
        _title = State(initialValue: notice?.title ?? "")
        _text = State(initialValue: notice?.body ?? "")
        _isPinned = State(initialValue: notice?.isPinned ?? false)
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.md) {
            HStack {
                Text(notice == nil ? "Neue Mitteilung" : "Mitteilung bearbeiten")
                    .font(SWFont.sectionTitle)
                Spacer()
                Button("Schließen") { dismiss() }
                    .buttonStyle(.link)
                    .font(SWFont.caption)
            }

            VStack(alignment: .leading, spacing: SWSpacing.xs) {
                Text("Titel").font(SWFont.caption).foregroundStyle(.secondary)
                TextField("z. B. Prüfungstermin verschoben", text: $title)
                    .textFieldStyle(.plain)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 7)
                    .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous).strokeBorder(Color.swStroke))
            }

            VStack(alignment: .leading, spacing: SWSpacing.xs) {
                Text("Inhalt").font(SWFont.caption).foregroundStyle(.secondary)
                TextEditor(text: $text)
                    .font(SWFont.body)
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .frame(minHeight: 120)
                    .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous).strokeBorder(Color.swStroke))
            }

            Toggle("Oben anpinnen", isOn: $isPinned)
                .toggleStyle(.switch)
                .font(SWFont.body)

            Spacer(minLength: 0)

            HStack {
                if let notice {
                    Button("Löschen", role: .destructive) {
                        store.delete(id: notice.id, from: \.notices)
                        app.showToast("Mitteilung gelöscht", symbol: "trash")
                        dismiss()
                    }
                    .buttonStyle(.link)
                    .foregroundStyle(.red)
                }
                Spacer()
                Button("Abbrechen") { dismiss() }
                    .buttonStyle(SWSecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button("Speichern") { save() }
                    .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSave)
            }
        }
        .padding(SWSpacing.lg)
        .frame(width: 480, height: 380)
        .background(Color.swCanvas)
    }

    private func save() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var item = notice ?? Notice(title: trimmed)
        item.title = trimmed
        item.body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        item.isPinned = isPinned
        item.isRead = true
        if notice == nil {
            item.date = Date()
        }
        store.upsert(item, in: \.notices)
        store.log("Mitteilung „\(trimmed)“ gespeichert", symbol: "megaphone.fill")
        app.showToast("Mitteilung gespeichert")
        dismiss()
    }
}

private extension DashboardWidgetID {
    var isWideDashboardWidget: Bool {
        switch self {
        case .todaySchedule, .notices, .webUntis:
            return true
        default:
            return false
        }
    }

    func dashboardTint(store: SchoolStore) -> Color {
        switch self {
        case .nextSchoolDay: return store.accentColor
        case .webUntis: return .indigo
        case .todaySchedule: return .indigo
        case .upcomingExams: return .pink
        case .openTasks: return .blue
        case .gradeOverview: return .purple
        case .learningProgress: return .orange
        case .recentActivity: return .teal
        case .notices: return .green
        }
    }
}
