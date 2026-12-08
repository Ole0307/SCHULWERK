import SwiftUI
import Charts

struct GradesView: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app

    @State private var yearIndex: Int?
    @State private var didSetup = false
    @State private var subjectFilter: UUID?
    @State private var showNewGrade = false
    @State private var listMode: GradeListMode = .date
    @State private var editingGrade: Grade?
    @State private var deletingGrade: Grade?
    @State private var targetGrade = 2.0
    @State private var remainingWeight = 1.0
    @State private var expectedGrade = 2.5

    var body: some View {
        SWPage(
            title: "Noten",
            subtitle: subjectFilter == nil ? "Alle Leistungsnachweise im Überblick" : store.subjectName(subjectFilter),
            symbol: "chart.bar.doc.horizontal.fill",
            tint: .purple
        ) {
            toolbar
            if store.sortedSubjects.isEmpty {
                SWCard {
                    SWEmptyState(
                        symbol: "book.closed",
                        title: "Noch keine Fächer",
                        message: "Lege zuerst deine Unterrichtsfächer an, um Noten eintragen zu können.",
                        actionTitle: "Zu den Fächern",
                        action: { app.section = .subjects }
                    )
                }
            } else {
                heroCard
                subjectOverviewCard
                developmentCard
                gradeListCard
                prognosisCard
                yearHistoryCard
            }
        }
        .sheet(isPresented: $showNewGrade) {
            GradeEditorSheet(
                existing: nil,
                initialSubjectID: subjectFilter ?? store.sortedSubjects.first?.id
            )
            .environment(store)
            .environment(app)
        }
        .sheet(item: $editingGrade) { grade in
            GradeEditorSheet(existing: grade, initialSubjectID: grade.subjectID)
                .environment(store)
                .environment(app)
        }
        .alert("Note löschen?", isPresented: deleteAlertBinding) {
            Button("Löschen", role: .destructive) {
                if let grade = deletingGrade {
                    store.delete(id: grade.id, from: \.grades)
                    store.log("Note „\(grade.title)“ gelöscht", symbol: "trash")
                    app.showToast("Note gelöscht", symbol: "trash")
                }
                deletingGrade = nil
            }
            Button("Abbrechen", role: .cancel) { deletingGrade = nil }
        } message: {
            Text(deletingGrade.map { "„\($0.title)“ wird dauerhaft entfernt." } ?? "")
        }
        .onAppear(perform: setup)
    }

    private var deleteAlertBinding: Binding<Bool> {
        Binding(
            get: { deletingGrade != nil },
            set: { if !$0 { deletingGrade = nil } }
        )
    }

    private func setup() {
        guard !didSetup else { return }
        didSetup = true
        yearIndex = store.activeTrainingYear?.index
        targetGrade = store.data.settings.prognosisTarget
        expectedGrade = overall.map { min(6, max(1, $0)) } ?? 2.5
        if let preset = app.selectedSubjectID {
            subjectFilter = preset
            app.selectedSubjectID = nil
        }
    }

    // MARK: - Daten

    private var periodGrades: [Grade] {
        guard let index = yearIndex,
              let year = store.trainingYears.first(where: { $0.index == index }) else {
            return store.data.grades
        }
        return store.grades(in: year)
    }

    private var visibleGrades: [Grade] {
        guard let subjectFilter else { return periodGrades }
        return periodGrades.filter { $0.subjectID == subjectFilter }
    }

    private var sortedGrades: [Grade] {
        visibleGrades.sorted { $0.date > $1.date }
    }

    private var overall: Double? {
        GradingEngine.average(visibleGrades, weighted: store.data.settings.weightingEnabled)
    }

    private var gradeStats: GradeStats {
        GradingEngine.stats(
            visibleGrades,
            weighted: store.data.settings.weightingEnabled,
            passGrade: store.data.settings.passGrade
        )
    }

    private var yearLabel: String {
        guard let index = yearIndex else { return "Alle Lehrjahre" }
        return store.trainingYears.first { $0.index == index }?.name ?? "Alle Lehrjahre"
    }

    private var availableSubjects: [Subject] {
        store.sortedSubjects.filter { subject in
            periodGrades.contains { $0.subjectID == subject.id }
        }
    }

    // MARK: - Kopfzeile

    private var toolbar: some View {
        HStack(spacing: SWSpacing.sm) {
            Picker("Lehrjahr", selection: $yearIndex) {
                Text("Alle Lehrjahre").tag(Int?.none)
                ForEach(store.trainingYears) { year in
                    Text(year.name).tag(Int?.some(year.index))
                }
            }
            .labelsHidden()
            .frame(width: 200)

            Menu {
                Button("Alle Fächer") { subjectFilter = nil }
                if !availableSubjects.isEmpty { Divider() }
                ForEach(availableSubjects) { subject in
                    Button(subject.name) { subjectFilter = subject.id }
                }
            } label: {
                Label(subjectFilter == nil ? "Alle Fächer" : store.subjectName(subjectFilter), systemImage: "line.3.horizontal.decrease.circle")
                    .font(SWFont.body)
            }
            .menuStyle(.borderlessButton)
            .frame(width: 180)

            Spacer()

            if subjectFilter != nil {
                Button("Filter löschen") { subjectFilter = nil }
                    .buttonStyle(SWSecondaryButtonStyle())
            }
            Button {
                showNewGrade = true
            } label: {
                Label("Note eintragen", systemImage: "plus")
            }
            .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
        }
    }

    // MARK: - Durchschnitt

    private var heroCard: some View {
        SWCard {
            HStack(alignment: .center, spacing: SWSpacing.xl) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Durchschnitt")
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(overall.map(GradingEngine.germanString) ?? "–")
                            .font(.system(size: 46, weight: .bold, design: .rounded))
                            .foregroundStyle(overall.map(GradeColor.color(for:)) ?? Color.secondary)
                        Text("von 6,0")
                            .font(SWFont.caption)
                            .foregroundStyle(.tertiary)
                    }
                    HStack(spacing: SWSpacing.xs) {
                        SWBadge(text: store.data.settings.gradeSystem.shortTitle, tint: .purple)
                        if store.data.settings.weightingEnabled {
                            SWBadge(text: "Gewichtet", tint: .secondary)
                        }
                        Text(yearLabel)
                            .font(SWFont.tiny)
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }
                }

                Divider().frame(height: 80)

                VStack(alignment: .leading, spacing: SWSpacing.sm) {
                    metricLine(label: "Leistungen", value: "\(gradeStats.count)")
                    metricLine(label: "Beste Note", value: gradeStats.best.map { GradingEngine.display($0.value, system: store.gradeSystem) } ?? "–")
                    metricLine(
                        label: "Entwicklung",
                        value: trendLabel,
                        tint: trendColor
                    )
                    metricLine(label: "Bestehensquote", value: gradeStats.count > 0 ? "\(Int((gradeStats.passRate * 100).rounded())) %" : "–")
                }
                .frame(maxWidth: 260, alignment: .leading)

                Spacer(minLength: SWSpacing.md)

                SWRing(
                    progress: overall.map { max(0.02, min(1, (6 - $0) / 5)) } ?? 0.02,
                    tint: overall.map(GradeColor.color(for:)) ?? store.accentColor,
                    lineWidth: 9,
                    label: overall.map { GradingEngine.germanString($0) } ?? "–",
                    sublabel: "Schnitt"
                )
                .frame(width: 92, height: 92)
            }
        }
    }

    private var trendLabel: String {
        guard let trend = gradeStats.trend else { return "–" }
        let formatted = String(format: "%.1f", abs(trend)).replacingOccurrences(of: ".", with: ",")
        if abs(trend) < 0.05 { return "unverändert" }
        return trend > 0 ? "↑ \(formatted) besser" : "↓ \(formatted) schlechter"
    }

    private var trendColor: Color {
        guard let trend = gradeStats.trend, abs(trend) >= 0.05 else { return .secondary }
        return trend > 0 ? .green : .red
    }

    private func metricLine(label: String, value: String, tint: Color = .primary) -> some View {
        HStack(spacing: SWSpacing.xs) {
            Text(label)
                .font(SWFont.caption)
                .foregroundStyle(.secondary)
                .frame(width: 100, alignment: .leading)
            Text(value)
                .font(SWFont.bodyStrong)
                .foregroundStyle(tint)
                .lineLimit(1)
        }
    }

    // MARK: - Fächer

    private var subjectOverviewCard: some View {
        SWCard("Fächer", symbol: "book.closed.fill", tint: .purple) {
            if availableSubjects.isEmpty {
                Text("Noch keine Noten im gewählten Zeitraum.")
                    .font(SWFont.secondary)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, SWSpacing.md)
            } else {
                VStack(spacing: 0) {
                    ForEach(availableSubjects) { subject in
                        subjectRow(subject)
                        if subject.id != availableSubjects.last?.id {
                            Divider().opacity(0.6)
                        }
                    }
                }
            }
        }
    }

    private func subjectRow(_ subject: Subject) -> some View {
        let grades = periodGrades.filter { $0.subjectID == subject.id }
        let stats = GradingEngine.stats(grades, weighted: store.data.settings.weightingEnabled, passGrade: store.data.settings.passGrade)
        let average = stats.average
        let isSelected = subjectFilter == subject.id
        return Button {
            subjectFilter = isSelected ? nil : subject.id
        } label: {
            HStack(spacing: SWSpacing.sm) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color(hex: subject.colorHex))
                    .frame(width: 4, height: 26)
                Text(subject.shortCode)
                    .font(SWFont.tiny)
                    .foregroundStyle(.secondary)
                    .frame(width: 42, alignment: .leading)
                Text(subject.name)
                    .font(SWFont.body)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                if isSelected {
                    Text("gefiltert")
                        .font(SWFont.tiny)
                        .foregroundStyle(.tertiary)
                }
                Spacer()
                Text("\(stats.count) \(stats.count == 1 ? "Note" : "Noten")")
                    .font(SWFont.tiny)
                    .foregroundStyle(.tertiary)
                if let trend = stats.trend, abs(trend) >= 0.05 {
                    Image(systemName: trend > 0 ? "arrow.up.right" : "arrow.down.right")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(trend > 0 ? Color.green : Color.red)
                }
                SWGradeBadge(grade: average, system: store.gradeSystem, size: 28)
            }
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Notenliste

    private var gradeListCard: some View {
        SWCard("Leistungsnachweise", symbol: "list.bullet.rectangle", tint: .purple) {
            if sortedGrades.isEmpty {
                SWEmptyState(
                    symbol: "chart.bar.doc.horizontal",
                    title: "Noch keine Noten",
                    message: subjectFilter == nil
                        ? "Trage deine erste Note ein, um Durchschnitt und Entwicklung zu sehen."
                        : "Für dieses Fach sind im gewählten Zeitraum keine Noten hinterlegt.",
                    actionTitle: "Note eintragen",
                    action: { showNewGrade = true }
                )
            } else {
                VStack(alignment: .leading, spacing: SWSpacing.xs) {
                    HStack(spacing: SWSpacing.sm) {
                        Text("\(sortedGrades.count) \(sortedGrades.count == 1 ? "Eintrag" : "Einträge")")
                            .font(SWFont.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Picker("Sortierung", selection: $listMode) {
                            ForEach(GradeListMode.allCases) { mode in
                                Text(mode.title).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 150)
                        .help("Noten nach Datum oder Fach sortieren")
                    }
                    .padding(.bottom, 2)

                    if listMode == .date {
                        VStack(spacing: 0) {
                            ForEach(sortedGrades) { grade in
                                gradeRow(grade)
                                if grade.id != sortedGrades.last?.id {
                                    Divider().opacity(0.6)
                                }
                            }
                        }
                    } else {
                        VStack(alignment: .leading, spacing: SWSpacing.sm) {
                            ForEach(subjectsWithVisibleGrades) { subject in
                                subjectGradeGroup(subject)
                                if subject.id != subjectsWithVisibleGrades.last?.id {
                                    Divider().opacity(0.5)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private var subjectsWithVisibleGrades: [Subject] {
        store.sortedSubjects.filter { subject in
            visibleGrades.contains { $0.subjectID == subject.id }
        }
    }

    private func subjectGradeGroup(_ subject: Subject) -> some View {
        let groupGrades = visibleGrades
            .filter { $0.subjectID == subject.id }
            .sorted { $0.date > $1.date }
        let average = GradingEngine.average(groupGrades, weighted: store.data.settings.weightingEnabled)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: SWSpacing.xs) {
                Circle()
                    .fill(Color(hex: subject.colorHex))
                    .frame(width: 7, height: 7)
                Text(subject.name)
                    .font(SWFont.bodyStrong)
                Text("\(groupGrades.count)")
                    .font(SWFont.tiny)
                    .foregroundStyle(.tertiary)
                Spacer()
                SWGradeBadge(grade: average, system: store.gradeSystem, size: 26)
            }
            .padding(.vertical, 5)
            ForEach(groupGrades) { grade in
                gradeRow(grade)
                if grade.id != groupGrades.last?.id {
                    Divider().opacity(0.6)
                }
            }
        }
    }

    private func gradeRow(_ grade: Grade) -> some View {
        let subject = store.subject(grade.subjectID)
        let impact = GradingEngine.impact(of: grade, in: periodGrades.filter { $0.subjectID == grade.subjectID })
        return HStack(spacing: SWSpacing.sm) {
            RoundedRectangle(cornerRadius: 2)
                .fill(subject.map { Color(hex: $0.colorHex) } ?? Color.gray)
                .frame(width: 4, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                Text(grade.title)
                    .font(SWFont.body)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                HStack(spacing: 4) {
                    Text(subject?.shortCode ?? "–")
                    Text("·")
                    Text(grade.kind.title)
                    Text("·")
                    Text(DateKit.format(grade.date, choice: store.data.settings.dateFormat))
                    if store.data.settings.weightingEnabled {
                        Text("·")
                        Text("Gewichtung \(weightString(grade.weight))")
                    }
                }
                .font(SWFont.tiny)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
            }

            Spacer(minLength: SWSpacing.xs)

            if let impact, abs(impact) >= 0.02 {
                Text(impactLabel(impact))
                    .font(SWFont.tiny)
                    .foregroundStyle(impact > 0 ? Color.red : Color.green)
                    .help("Einfluss dieser Note auf den Fachdurchschnitt")
            }

            if !grade.countsTowardAverage {
                SWBadge(text: "zählt nicht", tint: .secondary)
            }

            SWGradeBadge(grade: grade.value, system: store.gradeSystem, size: 32)

            HStack(spacing: 2) {
                SWIconButton(symbol: "pencil", help: "Note bearbeiten") {
                    editingGrade = grade
                }
                SWIconButton(symbol: "trash", help: "Note löschen", tint: .red.opacity(0.8)) {
                    deletingGrade = grade
                }
            }
        }
        .padding(.vertical, 4)
        .contextMenu {
            Button("Bearbeiten") { editingGrade = grade }
            Button("Löschen", role: .destructive) { deletingGrade = grade }
        }
    }

    private func weightString(_ value: Double) -> String {
        String(format: "%.1f", value).replacingOccurrences(of: ".", with: ",")
    }

    private func impactLabel(_ impact: Double) -> String {
        let value = String(format: "%.1f", abs(impact)).replacingOccurrences(of: ".", with: ",")
        return impact > 0 ? "+\(value)" : "−\(value)"
    }

    // MARK: - Entwicklung

    private var developmentCard: some View {
        SWCard("Notenentwicklung", symbol: "chart.xyaxis.line", tint: .purple) {
            if chartPoints.isEmpty {
                SWEmptyState(
                    symbol: "chart.line.uptrend.xyaxis",
                    title: "Keine Entwicklung sichtbar",
                    message: "Sobald Noten mit Datum erfasst sind, erscheint hier der Verlauf."
                )
            } else {
                Chart {
                    ForEach(chartPoints) { point in
                        LineMark(
                            x: .value("Datum", point.date),
                            y: .value("Note", point.value)
                        )
                        .foregroundStyle(by: .value("Fach", point.subjectName))
                        .interpolationMethod(.catmullRom)
                        .lineStyle(StrokeStyle(lineWidth: 2))
                        PointMark(
                            x: .value("Datum", point.date),
                            y: .value("Note", point.value)
                        )
                        .foregroundStyle(by: .value("Fach", point.subjectName))
                        .symbolSize(28)
                    }
                    if let average = overall {
                        RuleMark(y: .value("Durchschnitt", average))
                            .foregroundStyle(Color.secondary.opacity(0.5))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                            .annotation(position: .top, alignment: .trailing) {
                                Text("Ø \(GradingEngine.germanString(average))")
                                    .font(SWFont.tiny)
                                    .foregroundStyle(.secondary)
                            }
                    }
                }
                .chartYScale(domain: 1.0...6.0)
                .chartYAxis {
                    AxisMarks(values: [1, 2, 3, 4, 5, 6]) { value in
                        AxisGridLine()
                        AxisValueLabel {
                            if let number = value.as(Int.self) {
                                Text("\(number)")
                            }
                        }
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 5)) { value in
                        AxisGridLine()
                        AxisValueLabel(format: .dateTime.month(.abbreviated))
                    }
                }
                .chartForegroundStyleScale(domain: chartSubjectNames, range: chartSubjectColors)
                .chartLegend(position: .bottom, alignment: .leading, spacing: 8)
                .frame(height: 210)
                .padding(.top, SWSpacing.xs)
            }
        }
    }

    private var chartSubjectList: [Subject] {
        if let subjectFilter, let subject = store.subject(subjectFilter) {
            return [subject]
        }
        return Array(availableSubjects.prefix(6))
    }

    private var chartSubjectNames: [String] {
        chartSubjectList.map(\.name)
    }

    private var chartSubjectColors: [Color] {
        chartSubjectList.map { Color(hex: $0.colorHex) }
    }

    private var chartPoints: [GradePoint] {
        var points: [GradePoint] = []
        for subject in chartSubjectList {
            let grades = periodGrades
                .filter { $0.subjectID == subject.id && $0.countsTowardAverage }
                .sorted { $0.date < $1.date }
            for grade in grades {
                points.append(GradePoint(date: grade.date, value: grade.value, subjectName: subject.name, gradeTitle: grade.title))
            }
        }
        return points.sorted { $0.date < $1.date }
    }

    // MARK: - Prognose

    private var prognosisCard: some View {
        SWCard("Notenprognose", symbol: "target", tint: .purple) {
            HStack(alignment: .top, spacing: SWSpacing.xl) {
                VStack(alignment: .leading, spacing: SWSpacing.sm) {
                    Text("Zielnote")
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                    HStack(spacing: SWSpacing.sm) {
                        Slider(value: $targetGrade, in: 1...6, step: 0.1)
                            .frame(width: 170)
                        Text(GradingEngine.germanString(targetGrade))
                            .font(SWFont.number)
                            .foregroundStyle(GradeColor.color(for: targetGrade))
                            .frame(width: 34)
                    }
                    Text("Restgewichtung")
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                    HStack(spacing: SWSpacing.sm) {
                        Stepper(value: $remainingWeight, in: 0.5...20, step: 0.5) {
                            Text("\(weightString(remainingWeight))")
                                .font(SWFont.number)
                        }
                        .frame(width: 130)
                        Text("weitere Leistungen")
                            .font(SWFont.tiny)
                            .foregroundStyle(.tertiary)
                    }
                }
                .frame(width: 230, alignment: .leading)

                Divider().frame(height: 100)

                VStack(alignment: .leading, spacing: SWSpacing.xs) {
                    if let average = overall {
                        Text("Aktueller Schnitt \(GradingEngine.germanString(average)) bei \(weightString(gradeStats.totalWeight)) Gewichtung.")
                            .font(SWFont.secondary)
                            .foregroundStyle(.secondary)
                        if average <= targetGrade {
                            Label("Dein Ziel ist bereits erreicht.", systemImage: "checkmark.seal.fill")
                                .font(SWFont.bodyStrong)
                                .foregroundStyle(.green)
                        } else if let required = requiredGrade {
                            Text("Für einen Schnitt von \(GradingEngine.germanString(targetGrade)) brauchst du in den restlichen Leistungen im Schnitt:")
                                .font(SWFont.secondary)
                                .foregroundStyle(.secondary)
                            HStack(spacing: SWSpacing.xs) {
                                Text(GradingEngine.germanString(required))
                                    .font(.system(size: 30, weight: .bold, design: .rounded))
                                    .foregroundStyle(GradeColor.color(for: required))
                                Text("(\(GradingEngine.displayLong(required, system: store.gradeSystem)))")
                                    .font(SWFont.caption)
                                    .foregroundStyle(.secondary)
                                if required > store.data.settings.passGrade {
                                    SWBadge(text: "unter Bestehensgrenze", tint: .orange)
                                }
                            }
                        } else {
                            Label("Dieses Ziel ist mit der verbleibenden Gewichtung nicht mehr erreichbar.", systemImage: "exclamationmark.triangle.fill")
                                .font(SWFont.bodyStrong)
                                .foregroundStyle(.orange)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    } else {
                        Text("Trage Noten ein, um eine Prognose zu berechnen.")
                            .font(SWFont.secondary)
                            .foregroundStyle(.secondary)
                    }
                }

                Divider().frame(height: 100)

                VStack(alignment: .leading, spacing: SWSpacing.xs) {
                    Text("Erwartete Restnote")
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                    HStack(spacing: SWSpacing.sm) {
                        Slider(value: $expectedGrade, in: 1...6, step: 0.1)
                            .frame(width: 110)
                        Text(GradingEngine.germanString(expectedGrade))
                            .font(SWFont.number)
                            .foregroundStyle(GradeColor.color(for: expectedGrade))
                    }
                    if let average = overall {
                        let projected = GradingEngine.projectedAverage(
                            currentAverage: average,
                            currentWeight: gradeStats.totalWeight,
                            expectedRemainingGrade: expectedGrade,
                            remainingWeight: remainingWeight
                        )
                        Text("Prognose")
                            .font(SWFont.caption)
                            .foregroundStyle(.secondary)
                            .padding(.top, SWSpacing.xs)
                        HStack(spacing: SWSpacing.xs) {
                            Text(GradingEngine.germanString(projected))
                                .font(.system(size: 30, weight: .bold, design: .rounded))
                                .foregroundStyle(GradeColor.color(for: projected))
                            SWBadge(
                                text: projected <= store.data.settings.passGrade ? "bestanden" : "nicht bestanden",
                                tint: projected <= store.data.settings.passGrade ? .green : .red
                            )
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var requiredGrade: Double? {
        guard let average = overall else { return nil }
        return GradingEngine.requiredGrade(
            currentAverage: average,
            target: targetGrade,
            currentWeight: gradeStats.totalWeight,
            remainingWeight: remainingWeight
        )
    }

    // MARK: - Lehrjahre

    private var yearHistoryCard: some View {
        let years = store.trainingYears
        let activeIndex = store.activeTrainingYear?.index
        return SWCard("Lehrjahresdurchschnitte", symbol: "calendar", tint: .purple) {
            HStack(spacing: SWSpacing.sm) {
                ForEach(years) { year in
                    let grades = visibleGrades.filter { year.contains($0.date) }
                    let average = GradingEngine.average(grades, weighted: store.data.settings.weightingEnabled)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 4) {
                            Text(year.name)
                                .font(SWFont.tiny)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            if year.index == activeIndex {
                                Text("aktuell")
                                    .font(.system(size: 8, weight: .semibold))
                                    .foregroundStyle(Color.purple)
                            }
                        }
                        HStack(spacing: SWSpacing.xs) {
                            Text(average.map(GradingEngine.germanString) ?? "–")
                                .font(.system(size: 20, weight: .semibold, design: .rounded))
                                .foregroundStyle(average.map(GradeColor.color(for:)) ?? Color.secondary)
                            Text("\(grades.count) Noten")
                                .font(SWFont.tiny)
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .padding(SWSpacing.sm)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
                }
            }
        }
    }
}

// MARK: - Sortierung

private enum GradeListMode: String, CaseIterable, Identifiable {
    case date, subject
    var id: String { rawValue }
    var title: String {
        switch self {
        case .date: return "Datum"
        case .subject: return "Fach"
        }
    }
}

// MARK: - Diagrammpunkt

private struct GradePoint: Identifiable {
    let id = UUID()
    let date: Date
    let value: Double
    let subjectName: String
    let gradeTitle: String
}

// MARK: - Editor

private struct GradeEditorSheet: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss

    let existing: Grade?
    @State private var draft: Grade
    @State private var gradeText: String
    @State private var percentText: String
    @State private var weightText: String
    @State private var validationMessage: String?

    init(existing: Grade?, initialSubjectID: UUID?) {
        self.existing = existing
        let initial = existing ?? Grade(
            subjectID: initialSubjectID ?? UUID(),
            title: "",
            value: 2.0,
            weight: 1.0,
            date: Date(),
            kind: .written
        )
        _draft = State(initialValue: initial)
        _gradeText = State(initialValue: GradingEngine.germanString(initial.value))
        _percentText = State(initialValue: initial.percent.map { String(format: "%.0f", $0) } ?? "")
        _weightText = State(initialValue: String(format: "%.1f", initial.weight))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label(existing == nil ? "Neue Note" : "Note bearbeiten", systemImage: "chart.bar.doc.horizontal")
                    .font(SWFont.sectionTitle)
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .background(Color.swInset, in: Circle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
            }
            .padding(SWSpacing.lg)

            Divider().opacity(0.6)

            ScrollView {
                VStack(alignment: .leading, spacing: SWSpacing.md) {
                    field("Titel") {
                        TextField("z. B. Subnetting-Test", text: $draft.title)
                            .textFieldStyle(.roundedBorder)
                    }

                    field("Fach") {
                        Picker("Fach", selection: $draft.subjectID) {
                            ForEach(store.sortedSubjects) { subject in
                                Text(subject.name).tag(subject.id)
                            }
                        }
                        .labelsHidden()
                        .frame(maxWidth: .infinity)
                    }

                    SWFormRow("Note", note: "1,0 = sehr gut, 6,0 = ungenügend") {
                        HStack(spacing: SWSpacing.sm) {
                            TextField("2,0", text: $gradeText)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 62)
                                .onSubmit(applyGradeText)
                            Slider(value: $draft.value, in: 1...6, step: 0.1)
                                .frame(width: 160)
                        }
                    }

                    if store.data.settings.showPercentGrades {
                        SWFormRow("Prozent", note: "Optional – wird automatisch umgerechnet") {
                            HStack(spacing: 6) {
                                TextField("z. B. 85", text: $percentText)
                                    .textFieldStyle(.roundedBorder)
                                    .frame(width: 90)
                                    .onSubmit(applyPercent)
                                Text("%")
                                    .font(SWFont.caption)
                                    .foregroundStyle(.secondary)
                                if !percentText.isEmpty {
                                    Text("≈ \(GradingEngine.displayLong(GradingEngine.germanGrade(fromPercent: Double(percentText.replacingOccurrences(of: ",", with: ".")) ?? 0), system: store.gradeSystem))")
                                        .font(SWFont.tiny)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                        }
                    }

                    SWFormRow("Art") {
                        Picker("Art", selection: $draft.kind) {
                            ForEach(GradeKind.allCases) { kind in
                                Text(kind.title).tag(kind)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 200)
                    }

                    SWFormRow("Datum") {
                        DatePicker("", selection: $draft.date, displayedComponents: .date)
                            .labelsHidden()
                    }

                    if store.data.settings.weightingEnabled {
                        SWFormRow("Gewichtung", note: "z. B. 2,0 für doppelt gewichtete Arbeiten") {
                            HStack(spacing: SWSpacing.xs) {
                                TextField("1,0", text: $weightText)
                                    .textFieldStyle(.roundedBorder)
                                    .frame(width: 66)
                                    .onSubmit(applyWeight)
                                Stepper("", value: $draft.weight, in: 0.5...10, step: 0.5)
                                    .labelsHidden()
                            }
                        }
                    }

                    Toggle("Zählt für den Durchschnitt", isOn: $draft.countsTowardAverage)
                        .toggleStyle(.switch)
                        .font(SWFont.body)

                    field("Kommentar") {
                        TextField("Optional", text: $draft.note, axis: .vertical)
                            .lineLimit(2...4)
                            .textFieldStyle(.roundedBorder)
                    }

                    if let validationMessage {
                        Label(validationMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(SWFont.caption)
                            .foregroundStyle(.orange)
                    }

                    HStack {
                        Text("Vorschau")
                            .font(SWFont.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(GradingEngine.displayLong(draft.value, system: store.gradeSystem))
                            .font(SWFont.bodyStrong)
                            .foregroundStyle(GradeColor.color(for: draft.value))
                        SWGradeBadge(grade: draft.value, system: store.gradeSystem, size: 30)
                    }
                    .padding(SWSpacing.sm)
                    .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
                }
                .padding(SWSpacing.lg)
            }

            Divider().opacity(0.6)

            HStack {
                if existing != nil {
                    Button("Löschen", role: .destructive) {
                        if let existing {
                            store.delete(id: existing.id, from: \.grades)
                            store.log("Note „\(existing.title)“ gelöscht", symbol: "trash")
                            app.showToast("Note gelöscht", symbol: "trash")
                        }
                        dismiss()
                    }
                    .buttonStyle(SWSecondaryButtonStyle())
                }
                Spacer()
                Button("Abbrechen") { dismiss() }
                    .buttonStyle(SWSecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button(existing == nil ? "Speichern" : "Aktualisieren") { save() }
                    .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
                    .keyboardShortcut(.defaultAction)
            }
            .padding(SWSpacing.lg)
        }
        .frame(width: 520, height: 640)
        .background(Color.swCanvas)
        .onChange(of: gradeText) { _, _ in
            // Textfeld hat Vorrang, bis der Slider bewegt wird.
        }
        .onChange(of: draft.value) { _, newValue in
            let formatted = GradingEngine.germanString(newValue)
            if gradeText != formatted {
                gradeText = formatted
            }
            if !percentText.isEmpty,
               let percent = Double(percentText.replacingOccurrences(of: ",", with: ".")),
               abs(GradingEngine.germanGrade(fromPercent: percent) - newValue) > 0.05 {
                percentText = ""
            }
        }
        .onChange(of: percentText) { _, _ in
            syncPercent()
        }
        .onChange(of: draft.weight) { _, newValue in
            weightText = String(format: "%.1f", newValue)
        }
        .onAppear {
            if store.subject(draft.subjectID) == nil, let first = store.sortedSubjects.first {
                draft.subjectID = first.id
            }
        }
    }

    private func field<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(SWFont.caption)
                .foregroundStyle(.secondary)
            content()
        }
    }

    private func applyGradeText() {
        let normalized = gradeText.replacingOccurrences(of: ",", with: ".")
        guard let value = Double(normalized), (1.0...6.0).contains(value) else {
            validationMessage = "Die Note muss zwischen 1,0 und 6,0 liegen."
            return
        }
        validationMessage = nil
        draft.value = (value * 10).rounded() / 10
        gradeText = GradingEngine.germanString(draft.value)
    }

    private func syncPercent() {
        let normalized = percentText.replacingOccurrences(of: ",", with: ".")
            .replacingOccurrences(of: "%", with: "")
            .trimmingCharacters(in: .whitespaces)
        guard let percent = Double(normalized), (0...100).contains(percent) else { return }
        let grade = GradingEngine.germanGrade(fromPercent: percent)
        if abs(draft.value - grade) > 0.001 {
            draft.value = grade
        }
        draft.percent = percent
    }

    private func applyPercent() {
        let normalized = percentText.replacingOccurrences(of: ",", with: ".").replacingOccurrences(of: "%", with: "").trimmingCharacters(in: .whitespaces)
        guard !normalized.isEmpty else { return }
        guard let percent = Double(normalized), (0...100).contains(percent) else {
            validationMessage = "Prozent muss zwischen 0 und 100 liegen."
            return
        }
        validationMessage = nil
        let grade = GradingEngine.germanGrade(fromPercent: percent)
        draft.value = grade
        draft.percent = percent
        gradeText = GradingEngine.germanString(grade)
    }

    private func applyWeight() {
        let normalized = weightText.replacingOccurrences(of: ",", with: ".")
        guard let weight = Double(normalized), weight > 0 else {
            validationMessage = "Die Gewichtung muss größer als 0 sein."
            return
        }
        validationMessage = nil
        draft.weight = weight
        weightText = String(format: "%.1f", weight)
    }

    private func save() {
        let normalizedGrade = gradeText.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        guard let gradeValue = Double(normalizedGrade), (1.0...6.0).contains(gradeValue) else {
            validationMessage = "Die Note muss zwischen 1,0 und 6,0 liegen."
            return
        }
        let normalizedWeight = weightText.replacingOccurrences(of: ",", with: ".")
        guard let weight = Double(normalizedWeight), weight > 0 else {
            validationMessage = "Die Gewichtung muss größer als 0 sein."
            return
        }
        validationMessage = nil
        let trimmedPercent = percentText.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        var parsedPercent: Double?
        if !trimmedPercent.isEmpty {
            guard let percent = Double(trimmedPercent), (0...100).contains(percent) else {
                validationMessage = "Prozent muss zwischen 0 und 100 liegen."
                return
            }
            parsedPercent = percent
        }
        let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else {
            validationMessage = "Bitte gib einen Titel für die Note ein."
            return
        }
        guard store.subject(draft.subjectID) != nil else {
            validationMessage = "Bitte wähle ein Fach aus."
            return
        }
        var grade = draft
        grade.title = title
        grade.value = (gradeValue * 10).rounded() / 10
        grade.weight = weight
        grade.percent = parsedPercent
        store.upsert(grade, in: \.grades)
        store.log(existing == nil ? "Note „\(title)“ eingetragen" : "Note „\(title)“ bearbeitet", symbol: "chart.bar.doc.horizontal")
        app.showToast(existing == nil ? "Note eingetragen" : "Note aktualisiert")
        dismiss()
    }
}
