import SwiftUI

struct TrainingProgressView: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app

    @State private var showTrainingEditor = false
    @State private var milestoneEditor: TrainingMilestoneContext?

    private var training: TrainingInfo { store.data.training }
    private var progress: Double { store.trainingProgress }
    private var milestones: [Milestone] {
        store.data.milestones.sorted { lhs, rhs in
            if lhs.isDone != rhs.isDone { return !lhs.isDone }
            return lhs.date < rhs.date
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SWSpacing.lg) {
                SWPageHeader(
                    title: "Ausbildung",
                    subtitle: "\(store.data.student.program) · \(training.company.isEmpty ? "Betrieb ergänzen" : training.company)",
                    symbol: "flag.checkered",
                    tint: .green
                ) {
                    HStack(spacing: SWSpacing.xs) {
                        Button {
                            showTrainingEditor = true
                        } label: {
                            Label("Bearbeiten", systemImage: "square.and.pencil")
                        }
                        .buttonStyle(SWSecondaryButtonStyle())

                        Button {
                            milestoneEditor = TrainingMilestoneContext(milestone: nil)
                        } label: {
                            Label("Meilenstein", systemImage: "plus")
                        }
                        .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
                    }
                }

                hero
                statsRow
                termsSection
                HStack(alignment: .top, spacing: SWSpacing.lg) {
                    milestonesSection
                    VStack(alignment: .leading, spacing: SWSpacing.lg) {
                        examsSection
                        reportSection
                    }
                    .frame(width: 330)
                }
            }
            .padding(.horizontal, SWSpacing.xl)
            .padding(.vertical, SWSpacing.lg)
            .frame(maxWidth: 1280, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .background(Color.swCanvas)
        .sheet(isPresented: $showTrainingEditor) {
            TrainingEditorSheet(training: training)
                .environment(store)
                .environment(app)
        }
        .sheet(item: $milestoneEditor) { context in
            MilestoneEditorSheet(milestone: context.milestone)
                .environment(store)
                .environment(app)
        }
    }

    // MARK: - Hero

    private var hero: some View {
        SWCard {
            HStack(alignment: .center, spacing: SWSpacing.xl) {
                SWRing(
                    progress: progress,
                    tint: progress >= 1 ? .green : store.accentColor,
                    lineWidth: 11,
                    label: "\(Int((progress * 100).rounded()))%",
                    sublabel: "absolviert"
                )
                .frame(width: 132, height: 132)

                VStack(alignment: .leading, spacing: SWSpacing.xs) {
                    HStack(spacing: SWSpacing.xs) {
                        SWBadge(text: "Ausbildungsjahr \(store.trainingYear)", tint: .green, filled: true)
                        SWBadge(text: "Seit \(DateKit.format(training.startDate, choice: store.data.settings.dateFormat))", tint: .secondary)
                    }
                    Text(training.company.isEmpty ? "Ausbildungsbetrieb" : training.company)
                        .font(SWFont.pageTitle)
                        .foregroundStyle(training.company.isEmpty ? Color.secondary : Color.primary)
                    Text(store.data.student.program)
                        .font(SWFont.body)
                        .foregroundStyle(.secondary)

                    HStack(spacing: SWSpacing.md) {
                        dateBlock("Ausbildungsbeginn", training.startDate, .green)
                        Image(systemName: "arrow.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.tertiary)
                        dateBlock("Voraussichtliches Ende", training.endDate, .red)
                    }
                    .padding(.top, SWSpacing.xxs)

                    HStack(spacing: SWSpacing.sm) {
                        SWProgressBar(value: progress, tint: store.accentColor, height: 7)
                            .frame(maxWidth: 380)
                        Text("\(store.trainingDaysRemaining) Tage verbleibend")
                            .font(SWFont.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, SWSpacing.xxs)

                    HStack(spacing: SWSpacing.lg) {
                        bigMetric("\(elapsedDays)", "vergangene Tage", "calendar", Color.swTextSecondary)
                        bigMetric("\(store.trainingDaysRemaining)", "verbleibende Tage", "hourglass", .orange)
                        bigMetric(totalYearsText, "Ausbildungsdauer", "clock", .purple)
                    }
                    .padding(.top, SWSpacing.xxs)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var elapsedDays: Int {
        max(0, DateKit.daysBetween(training.startDate, min(Date(), training.endDate)))
    }

    private var totalYearsText: String {
        let days = max(1, training.totalDays)
        let years = Double(days) / 365.0
        if abs(years.rounded() - years) < 0.08 {
            return "\(Int(years.rounded())) Jahre"
        }
        return String(format: "%.1f Jahre", years)
    }

    private func dateBlock(_ label: String, _ date: Date, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(SWFont.tiny)
                .foregroundStyle(.secondary)
            Text(DateKit.format(date, choice: .longGerman))
                .font(SWFont.bodyStrong)
                .foregroundStyle(tint)
        }
    }

    private func bigMetric(_ value: String, _ label: String, _ symbol: String, _ tint: Color) -> some View {
        HStack(spacing: SWSpacing.xs) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 18)
            VStack(alignment: .trailing, spacing: 0) {
                Text(value)
                    .font(SWFont.number)
                Text(label)
                    .font(SWFont.tiny)
                    .foregroundStyle(.secondary)
            }
            .frame(width: 130, alignment: .trailing)
        }
    }

    private var statsRow: some View {
        HStack(spacing: SWSpacing.sm) {
            SWStatTile(
                label: "Ausbildungsjahr",
                value: "\(store.trainingYear). Jahr",
                note: training.year() >= 4 ? "Letztes Jahr" : "von 3,5 Jahren",
                symbol: "calendar",
                tint: .green
            )
            SWStatTile(
                label: "Halbjahre",
                value: "\(store.data.terms.count)",
                note: activeTermName,
                symbol: "rectangle.split.2x1",
                tint: .teal
            )
            SWStatTile(
                label: "Meilensteine",
                value: "\(milestones.filter { $0.isDone }.count) / \(milestones.count)",
                note: "erreicht",
                symbol: "flag.checkered",
                tint: .purple
            )
            SWStatTile(
                label: "Nächste Prüfung",
                value: nextExamShort,
                note: store.upcomingExams.first.map { store.subjectName($0.subjectID) } ?? "Keine geplant",
                symbol: "graduationcap",
                tint: .pink
            )
            SWStatTile(
                label: "Berichtsheft",
                value: reportBookText,
                note: "letzter Eintrag",
                symbol: "text.book.closed",
                tint: .brown
            )
        }
    }

    private var activeTermName: String {
        store.activeTerm?.name ?? "Kein Halbjahr"
    }

    private var nextExamShort: String {
        guard let exam = store.upcomingExams.first else { return "–" }
        return DateKit.relativeShort(exam.date)
    }

    private var reportBookText: String {
        if let date = training.reportBookLastEntry {
            return DateKit.format(date, choice: .ddMMyy)
        }
        return "–"
    }

    // MARK: - Halbjahre

    private var termsSection: some View {
        VStack(alignment: .leading, spacing: SWSpacing.sm) {
            HStack {
                Text("Berufsschulhalbjahre")
                    .font(SWFont.sectionTitle)
                Spacer()
                Text("\(store.schoolDaysRemainingInTerm) Schultage bis zum Halbjahresende")
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)
            }
            if store.sortedTerms.isEmpty {
                SWCard {
                    SWEmptyState(symbol: "calendar.badge.plus", title: "Keine Halbjahre", message: "Lege in den Einstellungen Halbjahre an, um den Fortschritt zu sehen.")
                }
            } else {
                HStack(spacing: SWSpacing.sm) {
                    ForEach(store.sortedTerms) { term in
                        termCard(term)
                    }
                }
            }
        }
    }

    private func termCard(_ term: SchoolTerm) -> some View {
        let termProgress = progress(in: term)
        let remaining = DateKit.countSchoolDays(
            from: max(DateKit.startOfDay(Date()), term.start),
            to: term.end,
            weekdays: store.schoolWeekdays,
            holidays: store.data.holidays
        )
        let isActive = store.activeTerm?.id == term.id
        let isPast = term.end < DateKit.startOfDay(Date())
        return VStack(alignment: .leading, spacing: SWSpacing.xs) {
            HStack {
                Text(term.name)
                    .font(SWFont.bodyStrong)
                    .lineLimit(1)
                Spacer()
                if isActive {
                    SWBadge(text: "Aktiv", tint: .green, filled: true)
                } else if isPast {
                    SWBadge(text: "Vergangen", tint: .secondary)
                } else {
                    SWBadge(text: "Geplant", tint: .blue)
                }
            }
            Text("\(DateKit.format(term.start, choice: .ddMMyy)) – \(DateKit.format(term.end, choice: .ddMMyy))")
                .font(SWFont.tiny)
                .foregroundStyle(.secondary)
            SWProgressBar(value: termProgress, tint: isActive ? store.accentColor : Color.secondary, height: 4)
                .padding(.top, 2)
            HStack {
                Text(isPast ? "Abgeschlossen" : isActive ? "\(Int((termProgress * 100).rounded())) % · läuft" : "Beginnt in \(DateKit.daysBetween(Date(), term.start)) Tagen")
                    .font(SWFont.tiny)
                    .foregroundStyle(.secondary)
                Spacer()
                if !isPast {
                    Text("\(remaining) Schultage")
                        .font(SWFont.tiny)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(SWSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: SWRadius.md, style: .continuous)
                .strokeBorder(isActive ? store.accentColor.opacity(0.35) : Color.swStroke, lineWidth: 1)
        )
    }

    private func progress(in term: SchoolTerm, now: Date = Date()) -> Double {
        if now <= term.start { return 0 }
        if now >= term.end { return 1 }
        let total = max(1, DateKit.daysBetween(term.start, term.end))
        return min(1, max(0, Double(DateKit.daysBetween(term.start, now)) / Double(total)))
    }

    // MARK: - Meilensteine

    private var milestonesSection: some View {
        SWCard("Meilensteine") {
            if milestones.isEmpty {
                SWEmptyState(
                    symbol: "flag.checkered",
                    title: "Keine Meilensteine",
                    message: "Halte Zwischenprüfung, Berichtsheft-Abgaben und weitere Etappen fest.",
                    actionTitle: "Meilenstein anlegen"
                ) {
                    milestoneEditor = TrainingMilestoneContext(milestone: nil)
                }
            } else {
                VStack(spacing: 0) {
                    ForEach(milestones) { milestone in
                        milestoneRow(milestone)
                        if milestone.id != milestones.last?.id {
                            Divider().opacity(0.4)
                        }
                    }
                }
            }
        }
    }

    private func milestoneRow(_ milestone: Milestone) -> some View {
        HStack(alignment: .top, spacing: SWSpacing.sm) {
            Button {
                toggleMilestone(milestone)
            } label: {
                Image(systemName: milestone.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 15))
                    .foregroundStyle(milestone.isDone ? Color.green : Color.secondary)
            }
            .buttonStyle(.plain)
            .padding(.top, 1)

            ZStack {
                RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous)
                    .fill(milestoneTint(milestone.kind).opacity(0.12))
                Image(systemName: milestone.kind.symbol)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(milestoneTint(milestone.kind))
            }
            .frame(width: 24, height: 24)

            VStack(alignment: .leading, spacing: 1) {
                Text(milestone.title)
                    .font(SWFont.body)
                    .strikethrough(milestone.isDone)
                    .foregroundStyle(milestone.isDone ? Color.secondary : Color.primary)
                HStack(spacing: 5) {
                    Text(DateKit.format(milestone.date, choice: store.data.settings.dateFormat))
                    Text("·")
                    Text(milestone.kind.title)
                    if !milestone.isDone {
                        Text("·")
                        Text(milestoneCountdown(milestone.date))
                            .foregroundStyle(DateKit.daysBetween(Date(), milestone.date) <= 14 ? Color.orange : Color.secondary)
                    }
                }
                .font(SWFont.tiny)
                .foregroundStyle(.secondary)
                if !milestone.note.isEmpty {
                    Text(milestone.note)
                        .font(SWFont.caption)
                        .foregroundStyle(.tertiary)
                        .lineLimit(2)
                        .padding(.top, 1)
                }
            }
            Spacer()
            Menu {
                Button(milestone.isDone ? "Als offen markieren" : "Als erreicht markieren") {
                    toggleMilestone(milestone)
                }
                Button("Bearbeiten") {
                    milestoneEditor = TrainingMilestoneContext(milestone: milestone)
                }
                Divider()
                Button("Löschen", role: .destructive) { deleteMilestone(milestone) }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 22, height: 22)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .frame(width: 24)
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .onTapGesture {
            milestoneEditor = TrainingMilestoneContext(milestone: milestone)
        }
    }

    private func milestoneTint(_ kind: TrainingMilestoneKind) -> Color {
        switch kind {
        case .milestone: return .green
        case .exam: return .pink
        case .report: return .brown
        case .other: return .secondary
        }
    }

    private func milestoneCountdown(_ date: Date) -> String {
        let days = DateKit.daysBetween(Date(), date)
        switch days {
        case 0: return "heute"
        case 1: return "morgen"
        case 2...: return "in \(days) Tagen"
        default: return "überfällig"
        }
    }

    private func toggleMilestone(_ milestone: Milestone) {
        guard var copy = store.data.milestones.first(where: { $0.id == milestone.id }) else { return }
        copy.isDone.toggle()
        store.upsert(copy, in: \.milestones)
        if copy.isDone {
            app.showToast("Meilenstein erreicht")
        }
    }

    private func deleteMilestone(_ milestone: Milestone) {
        store.delete(id: milestone.id, from: \.milestones)
        store.log("Meilenstein „\(milestone.title)“ gelöscht", symbol: "trash")
        app.showToast("Meilenstein gelöscht")
    }

    // MARK: - Prüfungen & Berichtsheft

    private var examsSection: some View {
        SWCard("Nächste Prüfungen") {
            if store.upcomingExams.isEmpty {
                SWEmptyState(symbol: "graduationcap", title: "Keine Prüfung geplant", message: "Prüfungstermine erscheinen hier automatisch.")
            } else {
                VStack(spacing: SWSpacing.xxs) {
                    ForEach(store.upcomingExams.prefix(4)) { exam in
                        Button {
                            app.selectedExamID = exam.id
                            app.section = .exams
                        } label: {
                            HStack(spacing: SWSpacing.xs) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous)
                                        .fill(Color.pink.opacity(0.12))
                                    Image(systemName: exam.kind.symbol)
                                        .font(.system(size: 10))
                                        .foregroundStyle(.pink)
                                }
                                .frame(width: 24, height: 24)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(exam.title)
                                        .font(SWFont.caption)
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Text(store.subjectName(exam.subjectID))
                                        .font(SWFont.tiny)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(DateKit.format(exam.date, choice: .ddMMyy))
                                    .font(SWFont.tiny)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 3)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var reportSection: some View {
        SWCard("Berichtsheft") {
            VStack(alignment: .leading, spacing: SWSpacing.xs) {
                if let date = training.reportBookLastEntry {
                    Text("Letzter Eintrag am \(DateKit.format(date, choice: .longGerman))")
                        .font(SWFont.body)
                    Text("Vor \(max(0, DateKit.daysBetween(date, Date()))) Tagen aktualisiert")
                        .font(SWFont.caption)
                        .foregroundStyle(DateKit.daysBetween(date, Date()) > 7 ? Color.orange : Color.secondary)
                } else {
                    Text("Noch kein Eintrag erfasst")
                        .font(SWFont.body)
                    Text("Trage regelmäßig deine Tätigkeiten ein.")
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                }
                Button {
                    updateReportBook()
                } label: {
                    Label("Heute eingetragen", systemImage: "checkmark")
                }
                .buttonStyle(SWSecondaryButtonStyle())
                .padding(.top, 2)
            }
        }
    }

    private func updateReportBook() {
        store.update { data in
            data.training.reportBookLastEntry = Date()
        }
        store.log("Berichtsheft aktualisiert", symbol: "text.book.closed.fill")
        app.showToast("Berichtsheft eingetragen")
    }
}

// MARK: - Bearbeitung

private struct TrainingMilestoneContext: Identifiable {
    let id = UUID()
    let milestone: Milestone?
}

private struct TrainingEditorSheet: View {
    let training: TrainingInfo

    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss

    @State private var company = ""
    @State private var startDate = Date()
    @State private var endDate = Date()
    @State private var notes = ""
    @State private var hasReportBook = false
    @State private var reportBookDate = Date()

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.md) {
            Text("Ausbildung bearbeiten")
                .font(SWFont.sectionTitle)

            HStack(spacing: SWSpacing.md) {
                Text("Betrieb")
                    .font(SWFont.body)
                    .frame(width: 130, alignment: .leading)
                TextField("Ausbildungsbetrieb", text: $company)
                    .textFieldStyle(.plain)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous).strokeBorder(Color.swStroke))
            }

            HStack(spacing: SWSpacing.md) {
                Text("Beginn")
                    .font(SWFont.body)
                    .frame(width: 130, alignment: .leading)
                DatePicker("", selection: $startDate, displayedComponents: .date)
                    .labelsHidden()
                Spacer()
            }

            HStack(spacing: SWSpacing.md) {
                Text("Voraussichtliches Ende")
                    .font(SWFont.body)
                    .frame(width: 130, alignment: .leading)
                DatePicker("", selection: $endDate, in: startDate..., displayedComponents: .date)
                    .labelsHidden()
                Spacer()
            }

            HStack(spacing: SWSpacing.md) {
                Text("Dauer")
                    .font(SWFont.body)
                    .frame(width: 130, alignment: .leading)
                let months = max(1, DateKit.daysBetween(startDate, endDate) / 30)
                Text("\(months / 12) Jahre, \(months % 12) Monate")
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)
                Spacer()
            }

            Toggle("Berichtsheft-Eintrag vorhanden", isOn: $hasReportBook)
                .toggleStyle(.checkbox)
                .font(SWFont.body)
            if hasReportBook {
                HStack(spacing: SWSpacing.md) {
                    Text("Letzter Eintrag")
                        .font(SWFont.body)
                        .frame(width: 130, alignment: .leading)
                    DatePicker("", selection: $reportBookDate, displayedComponents: .date)
                        .labelsHidden()
                    Spacer()
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Notizen")
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)
                TextEditor(text: $notes)
                    .font(SWFont.body)
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .frame(height: 70)
                    .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous).strokeBorder(Color.swStroke))
            }

            HStack {
                Spacer()
                Button("Abbrechen") { dismiss() }
                    .buttonStyle(SWSecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button("Speichern") { save() }
                    .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
                    .keyboardShortcut(.defaultAction)
                    .disabled(endDate < startDate)
            }
            .padding(.top, SWSpacing.xs)
        }
        .padding(SWSpacing.lg)
        .frame(width: 520)
        .background(Color.swCanvas)
        .onAppear {
            company = training.company
            startDate = training.startDate
            endDate = training.endDate
            notes = training.notes
            hasReportBook = training.reportBookLastEntry != nil
            reportBookDate = training.reportBookLastEntry ?? Date()
        }
    }

    private func save() {
        store.update { data in
            data.training.company = company.trimmingCharacters(in: .whitespacesAndNewlines)
            data.training.startDate = DateKit.startOfDay(startDate)
            data.training.endDate = DateKit.startOfDay(endDate)
            data.training.notes = notes
            data.training.reportBookLastEntry = hasReportBook ? DateKit.startOfDay(reportBookDate) : nil
        }
        store.log("Ausbildungsdaten aktualisiert", symbol: "briefcase.fill")
        app.showToast("Ausbildung gespeichert")
        dismiss()
    }
}

private struct MilestoneEditorSheet: View {
    let milestone: Milestone?

    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var date = Date()
    @State private var kind: TrainingMilestoneKind = .milestone
    @State private var isDone = false
    @State private var note = ""

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.md) {
            Text(milestone == nil ? "Neuer Meilenstein" : "Meilenstein bearbeiten")
                .font(SWFont.sectionTitle)

            row("Titel") {
                TextField("z. B. Zwischenprüfung", text: $title)
                    .textFieldStyle(.plain)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous).strokeBorder(Color.swStroke))
            }

            row("Datum") {
                DatePicker("", selection: $date, displayedComponents: .date)
                    .labelsHidden()
                Spacer()
            }

            row("Art") {
                Picker("", selection: $kind) {
                    ForEach(TrainingMilestoneKind.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }
                .labelsHidden()
                .frame(width: 180)
                Spacer()
            }

            Toggle("Bereits erreicht", isOn: $isDone)
                .toggleStyle(.checkbox)
                .font(SWFont.body)

            VStack(alignment: .leading, spacing: 4) {
                Text("Notiz")
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)
                TextEditor(text: $note)
                    .font(SWFont.body)
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .frame(height: 66)
                    .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous).strokeBorder(Color.swStroke))
            }

            HStack {
                if milestone != nil {
                    Button("Löschen", role: .destructive) {
                        if let milestone {
                            store.delete(id: milestone.id, from: \.milestones)
                            app.showToast("Meilenstein gelöscht")
                        }
                        dismiss()
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.red)
                    .font(SWFont.body)
                }
                Spacer()
                Button("Abbrechen") { dismiss() }
                    .buttonStyle(SWSecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button("Speichern") { save() }
                    .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
                    .keyboardShortcut(.defaultAction)
                    .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(.top, SWSpacing.xs)
        }
        .padding(SWSpacing.lg)
        .frame(width: 480)
        .background(Color.swCanvas)
        .onAppear {
            if let milestone {
                title = milestone.title
                date = milestone.date
                kind = milestone.kind
                isDone = milestone.isDone
                note = milestone.note
            }
        }
    }

    private func row<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: SWSpacing.md) {
            Text(label)
                .font(SWFont.body)
                .frame(width: 80, alignment: .leading)
            content()
        }
    }

    private func save() {
        var result = milestone ?? Milestone(title: title, date: date)
        result.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        result.date = DateKit.startOfDay(date)
        result.kind = kind
        result.isDone = isDone
        result.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        store.upsert(result, in: \.milestones)
        store.log("Meilenstein „\(result.title)“ gespeichert", symbol: "flag.checkered")
        app.showToast("Meilenstein gespeichert")
        dismiss()
    }
}
