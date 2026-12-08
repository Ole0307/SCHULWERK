import SwiftUI
import Charts

struct StatisticsView: View {
    @Environment(SchoolStore.self) private var store

    @State private var yearIndex: Int?
    @State private var didSetup = false

    // MARK: - Zeitraum

    private var selectedYear: TrainingYear? {
        guard let yearIndex else { return nil }
        return store.trainingYears.first { $0.index == yearIndex }
    }

    private func inPeriod(_ date: Date) -> Bool {
        guard let year = selectedYear else { return true }
        return year.contains(date)
    }

    private var periodLabel: String {
        selectedYear?.name ?? "Gesamte Ausbildung"
    }

    private var grades: [Grade] {
        store.data.grades.filter { inPeriod($0.date) }
    }

    private var exams: [Exam] {
        store.data.exams.filter { inPeriod($0.date) }
    }

    private var attendance: [AttendanceRecord] {
        store.data.attendance.filter { inPeriod($0.date) }
    }

    private var sessions: [LearningSession] {
        store.data.learningSessions.filter { inPeriod($0.date) }
    }

    private var assignments: [Assignment] {
        store.data.assignments.filter { inPeriod($0.createdAt) }
    }

    // MARK: - Kennzahlen

    private var overallAverage: Double? {
        GradingEngine.average(grades, weighted: store.data.settings.weightingEnabled)
    }

    private var examAverage: Double? {
        let results = exams.compactMap { exam -> (Double, Double)? in
            exam.resultGrade.map { ($0, max(0.01, exam.weight)) }
        }
        guard !results.isEmpty else { return nil }
        let totalWeight = results.reduce(0) { $0 + $1.1 }
        return results.reduce(0) { $0 + $1.0 * $1.1 } / totalWeight
    }

    private var attendanceSummary: AttendanceSummary {
        var summary = AttendanceSummary()
        for record in attendance {
            switch record.status {
            case .present: summary.present += 1
            case .late: summary.late += 1
            case .excused: summary.excused += 1
            case .unexcused: summary.unexcused += 1
            case .cancelled: summary.cancelled += 1
            case .released: summary.released += 1
            }
        }
        return summary
    }

    private var totalLearningMinutes: Int {
        sessions.reduce(0) { $0 + $1.minutes }
    }

    private var completedTaskCount: Int {
        assignments.filter { $0.status == .done }.count
    }

    private var taskCompletionRate: Double? {
        guard !assignments.isEmpty else { return nil }
        return Double(completedTaskCount) / Double(assignments.count)
    }

    // MARK: - Datenreihen

    private var subjectAverages: [SubjectAveragePoint] {
        store.sortedSubjects.compactMap { subject in
            let subjectGrades = grades.filter { $0.subjectID == subject.id }
            guard let average = GradingEngine.average(subjectGrades, weighted: store.data.settings.weightingEnabled) else { return nil }
            return SubjectAveragePoint(
                id: subject.id,
                name: subject.name,
                code: subject.shortCode,
                average: average,
                count: subjectGrades.count,
                color: Color(hex: subject.colorHex)
            )
        }
    }

    private var monthlyAverages: [MonthlyGradePoint] {
        let calendar = DateKit.calendar
        let currentMonth = DateKit.startOfMonth(Date())
        var points: [MonthlyGradePoint] = []
        for offset in stride(from: 5, through: 0, by: -1) {
            guard let month = calendar.date(byAdding: .month, value: -offset, to: currentMonth) else { continue }
            let nextMonth = calendar.date(byAdding: .month, value: 1, to: month) ?? month
            let monthGrades = grades.filter { $0.date >= month && $0.date < nextMonth }
            guard let average = GradingEngine.average(monthGrades, weighted: store.data.settings.weightingEnabled) else { continue }
            points.append(MonthlyGradePoint(id: month, date: month, average: average, count: monthGrades.count))
        }
        return points
    }

    private var attendanceBars: [AttendanceBar] {
        let summary = attendanceSummary
        return [
            AttendanceBar(id: "present", title: "Anwesend", count: summary.present, color: .green),
            AttendanceBar(id: "late", title: "Verspätet", count: summary.late, color: .orange),
            AttendanceBar(id: "excused", title: "Entsch.", count: summary.excused, color: .blue),
            AttendanceBar(id: "unexcused", title: "Unentsch.", count: summary.unexcused, color: .red),
            AttendanceBar(id: "cancelled", title: "Ausfall", count: summary.cancelled, color: .gray),
            AttendanceBar(id: "released", title: "Frei", count: summary.released, color: .teal)
        ].filter { $0.count > 0 }
    }

    private var weeklyLearning: [WeeklyValue] {
        weeklySeries { week in
            sessions.filter { $0.date >= week && $0.date < DateKit.adding(days: 7, to: week) }
                .reduce(0) { $0 + $1.minutes }
        }
    }

    private var weeklyTasks: [WeeklyValue] {
        weeklySeries { week in
            assignments.filter {
                guard $0.status == .done, let completed = $0.completedAt else { return false }
                return completed >= week && completed < DateKit.adding(days: 7, to: week)
            }.count
        }
    }

    private var examResultPoints: [ExamResultPoint] {
        exams
            .filter { $0.resultGrade != nil }
            .sorted { $0.date < $1.date }
            .suffix(10)
            .map { exam in
                let value = exam.resultGrade ?? 0
                return ExamResultPoint(
                    id: exam.id,
                    label: shortLabel(exam.title),
                    date: exam.date,
                    value: value,
                    color: GradeColor.color(for: value)
                )
            }
    }

    private var subjectProgress: [ProgressPoint] {
        store.sortedSubjects.compactMap { subject in
            let deckValues = store.data.decks
                .filter { $0.subjectID == subject.id && !$0.cards.isEmpty }
                .map(\.progress)
            let planValues = store.data.studyPlans
                .filter { $0.subjectID == subject.id && $0.totalMinutes > 0 }
                .map(\.progress)
            let values = deckValues + planValues
            guard !values.isEmpty else { return nil }
            let average = values.reduce(0, +) / Double(values.count)
            return ProgressPoint(
                id: subject.id,
                name: subject.shortCode,
                percent: average * 100,
                color: Color(hex: subject.colorHex)
            )
        }
        .sorted { $0.percent > $1.percent }
    }

    private var deckProgress: [ProgressPoint] {
        store.data.decks
            .filter { !$0.cards.isEmpty }
            .map { deck in
                ProgressPoint(
                    id: deck.id,
                    name: deck.name,
                    percent: deck.progress * 100,
                    color: store.subjectColor(deck.subjectID)
                )
            }
            .sorted { $0.percent > $1.percent }
    }

    private var planProgress: [ProgressPoint] {
        store.data.studyPlans
            .filter { $0.totalMinutes > 0 }
            .map { plan in
                ProgressPoint(
                    id: plan.id,
                    name: plan.title,
                    percent: plan.progress * 100,
                    color: store.subjectColor(plan.subjectID)
                )
            }
            .sorted { $0.percent > $1.percent }
    }

    // MARK: - Ansicht

    var body: some View {
        SWPage(
            title: "Statistiken",
            subtitle: "Noten, Anwesenheit, Lernzeit und Fortschritt analysieren",
            symbol: "chart.xyaxis.line",
            tint: .purple
        ) {
            toolbar
            if store.data.grades.isEmpty && store.data.attendance.isEmpty && store.data.learningSessions.isEmpty
                && store.data.assignments.isEmpty && store.data.decks.isEmpty && store.data.studyPlans.isEmpty {
                SWCard {
                    SWEmptyState(
                        symbol: "chart.xyaxis.line",
                        title: "Noch keine Daten",
                        message: "Sobald du Noten, Anwesenheit oder Lernzeiten erfasst, erscheinen hier aussagekräftige Auswertungen."
                    )
                }
            } else {
                kpiGrid
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 420), spacing: SWSpacing.md)], spacing: SWSpacing.md) {
                    subjectAverageCard
                    gradeTrendCard
                    attendanceCard
                    learningCard
                    taskCard
                    examResultCard
                    subjectProgressCard
                    deckCard
                    planCard
                }
            }
        }
        .onAppear {
            guard !didSetup else { return }
            didSetup = true
            yearIndex = store.activeTrainingYear?.index
        }
    }

    private var toolbar: some View {
        HStack(spacing: SWSpacing.sm) {
            Picker("Lehrjahr", selection: $yearIndex) {
                Text("Gesamte Ausbildung").tag(Int?.none)
                ForEach(store.trainingYears) { year in
                    Text(year.name).tag(Int?.some(year.index))
                }
            }
            .labelsHidden()
            .frame(width: 200)

            Text(periodLabel)
                .font(SWFont.caption)
                .foregroundStyle(.tertiary)

            Spacer()

            Label("\(grades.count) Noten · \(attendance.count) Anwesenheiten · \(totalLearningMinutes) Min. Lernzeit", systemImage: "info.circle")
                .font(SWFont.tiny)
                .foregroundStyle(.tertiary)
        }
    }

    private var kpiGrid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 155), spacing: SWSpacing.sm)], spacing: SWSpacing.sm) {
            SWStatTile(
                label: "Durchschnitt",
                value: overallAverage.map(GradingEngine.germanString) ?? "–",
                note: "\(grades.count) Leistungen",
                symbol: "chart.bar.fill",
                tint: .purple
            )
            SWStatTile(
                label: "Prüfungsschnitt",
                value: examAverage.map(GradingEngine.germanString) ?? "–",
                note: "\(exams.filter { $0.resultGrade != nil }.count) Ergebnisse",
                symbol: "doc.text.fill",
                tint: .pink
            )
            SWStatTile(
                label: "Anwesenheit",
                value: attendanceSummary.relevant > 0 ? "\(Int((attendanceSummary.quota * 100).rounded())) %" : "–",
                note: "\(attendanceSummary.missedHours) Fehlstunden",
                symbol: "person.badge.clock.fill",
                tint: .cyan
            )
            SWStatTile(
                label: "Lernzeit",
                value: formatMinutes(totalLearningMinutes),
                note: "\(sessions.count) Einheiten",
                symbol: "brain.head.profile",
                tint: .indigo
            )
            SWStatTile(
                label: "Aufgaben",
                value: taskCompletionRate.map { "\(Int(($0 * 100).rounded())) %" } ?? "–",
                note: "\(completedTaskCount) von \(assignments.count) erledigt",
                symbol: "checklist",
                tint: .blue
            )
            SWStatTile(
                label: "Karteikarten",
                value: store.dueFlashcards > 0 ? "\(store.dueFlashcards)" : "0",
                note: "fällig zur Wiederholung",
                symbol: "rectangle.on.rectangle.angled",
                tint: .orange
            )
        }
    }

    // MARK: - Karten

    private var subjectAverageCard: some View {
        StatisticsCard(
            title: "Noten pro Fach",
            symbol: "chart.bar.fill",
            subtitle: subjectAverages.isEmpty ? nil : "Ø \(overallAverage.map(GradingEngine.germanString) ?? "–") · \(subjectAverages.count) Fächer",
            hasData: !subjectAverages.isEmpty,
            emptyMessage: "Für den gewählten Zeitraum sind keine Noten vorhanden."
        ) {
            Chart {
                ForEach(subjectAverages) { point in
                    BarMark(
                        x: .value("Fach", point.code),
                        y: .value("Durchschnitt", point.average)
                    )
                    .foregroundStyle(point.color.gradient)
                    .cornerRadius(4)
                    .annotation(position: .top, spacing: 2) {
                        Text(GradingEngine.germanString(point.average))
                            .font(SWFont.tiny)
                            .foregroundStyle(.secondary)
                    }
                }
                if let overallAverage {
                    RuleMark(y: .value("Gesamtschnitt", overallAverage))
                        .foregroundStyle(Color.secondary.opacity(0.5))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                }
            }
            .chartYScale(domain: 1.0...6.0)
            .chartYAxis {
                AxisMarks(values: [1, 2, 3, 4, 5, 6])
            }
            .chartLegend(.hidden)
            .frame(height: 200)
        }
    }

    private var gradeTrendCard: some View {
        StatisticsCard(
            title: "Notenentwicklung",
            symbol: "chart.xyaxis.line",
            subtitle: "Monatsdurchschnitte",
            hasData: !monthlyAverages.isEmpty,
            emptyMessage: "Sobald Noten über mehrere Monate vorliegen, zeigt sich hier der Verlauf."
        ) {
            Chart {
                ForEach(monthlyAverages) { point in
                    LineMark(
                        x: .value("Monat", DateKit.monthNameShort(point.date)),
                        y: .value("Durchschnitt", point.average)
                    )
                    .foregroundStyle(Color.purple.gradient)
                    .interpolationMethod(.catmullRom)
                    .lineStyle(StrokeStyle(lineWidth: 2))
                    AreaMark(
                        x: .value("Monat", DateKit.monthNameShort(point.date)),
                        yStart: .value("Basis", 6),
                        yEnd: .value("Durchschnitt", point.average)
                    )
                    .foregroundStyle(Color.purple.opacity(0.12).gradient)
                    .interpolationMethod(.catmullRom)
                    PointMark(
                        x: .value("Monat", DateKit.monthNameShort(point.date)),
                        y: .value("Durchschnitt", point.average)
                    )
                    .foregroundStyle(Color.purple)
                    .annotation(position: .top, spacing: 2) {
                        Text(GradingEngine.germanString(point.average))
                            .font(SWFont.tiny)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .chartYScale(domain: 1.0...6.0)
            .chartLegend(.hidden)
            .frame(height: 200)
        }
    }

    private var attendanceCard: some View {
        StatisticsCard(
            title: "Anwesenheit",
            symbol: "person.badge.clock.fill",
            subtitle: attendanceSummary.relevant > 0 ? "Quote \(Int((attendanceSummary.quota * 100).rounded())) %" : nil,
            hasData: !attendanceBars.isEmpty,
            emptyMessage: "Erfasse Anwesenheiten, um hier die Verteilung zu sehen."
        ) {
            Chart(attendanceBars) { bar in
                BarMark(
                    x: .value("Status", bar.title),
                    y: .value("Anzahl", bar.count)
                )
                .foregroundStyle(bar.color.gradient)
                .cornerRadius(4)
                .annotation(position: .top, spacing: 2) {
                    Text("\(bar.count)")
                        .font(SWFont.tiny)
                        .foregroundStyle(.secondary)
                }
            }
            .chartLegend(.hidden)
            .frame(height: 200)
        }
    }

    private var learningCard: some View {
        StatisticsCard(
            title: "Lernzeit pro Woche",
            symbol: "brain.head.profile",
            subtitle: "Letzte 8 Wochen",
            hasData: weeklyLearning.contains { $0.value > 0 },
            emptyMessage: "Erfasste Lernzeiten erscheinen hier als Wochenverlauf."
        ) {
            Chart(weeklyLearning) { point in
                BarMark(
                    x: .value("Woche", point.label),
                    y: .value("Minuten", point.value)
                )
                .foregroundStyle(Color.indigo.gradient)
                .cornerRadius(4)
            }
            .chartLegend(.hidden)
            .frame(height: 200)
        }
    }

    private var taskCard: some View {
        StatisticsCard(
            title: "Erledigte Aufgaben",
            symbol: "checklist",
            subtitle: taskCompletionRate.map { "\(Int(($0 * 100).rounded())) % abgeschlossen" } ?? "Keine Aufgaben",
            hasData: weeklyTasks.contains { $0.value > 0 },
            emptyMessage: "Sobald Aufgaben abgeschlossen sind, zeigt sich hier der Wochenfortschritt."
        ) {
            Chart(weeklyTasks) { point in
                BarMark(
                    x: .value("Woche", point.label),
                    y: .value("Aufgaben", point.value)
                )
                .foregroundStyle(Color.blue.gradient)
                .cornerRadius(4)
            }
            .chartLegend(.hidden)
            .frame(height: 200)
        }
    }

    private var examResultCard: some View {
        StatisticsCard(
            title: "Prüfungsergebnisse",
            symbol: "doc.text.fill",
            subtitle: examAverage.map { "Ø \(GradingEngine.germanString($0))" } ?? "Noch keine Ergebnisse",
            hasData: !examResultPoints.isEmpty,
            emptyMessage: "Trage Prüfungsergebnisse ein, um sie hier zu vergleichen."
        ) {
            Chart(examResultPoints) { point in
                BarMark(
                    x: .value("Prüfung", point.label),
                    y: .value("Note", point.value)
                )
                .foregroundStyle(point.color.gradient)
                .cornerRadius(4)
                .annotation(position: .top, spacing: 2) {
                    Text(GradingEngine.germanString(point.value))
                        .font(SWFont.tiny)
                        .foregroundStyle(.secondary)
                }
            }
            .chartYScale(domain: 1.0...6.0)
            .chartLegend(.hidden)
            .frame(height: 200)
        }
    }

    private var subjectProgressCard: some View {
        StatisticsCard(
            title: "Lernfortschritt pro Fach",
            symbol: "chart.bar.xaxis",
            subtitle: "Karteikarten und Lernpläne",
            hasData: !subjectProgress.isEmpty,
            emptyMessage: "Karteikarten und Lernpläne pro Fach ergeben hier den Lernfortschritt."
        ) {
            Chart(subjectProgress) { point in
                BarMark(
                    x: .value("Fortschritt", point.percent),
                    y: .value("Fach", point.name)
                )
                .foregroundStyle(point.color.gradient)
                .cornerRadius(4)
                .annotation(position: .trailing, spacing: 3) {
                    Text("\(Int(point.percent.rounded())) %")
                        .font(SWFont.tiny)
                        .foregroundStyle(.secondary)
                }
            }
            .chartXScale(domain: 0.0...110.0)
            .chartLegend(.hidden)
            .frame(height: 200)
        }
    }

    private var deckCard: some View {
        StatisticsCard(
            title: "Karteikarten-Fortschritt",
            symbol: "rectangle.on.rectangle.angled",
            subtitle: "\(store.data.decks.count) Stapel",
            hasData: !deckProgress.isEmpty,
            emptyMessage: "Lege Karteikarten an, um deinen Lernfortschritt pro Stapel zu sehen."
        ) {
            Chart(deckProgress) { point in
                BarMark(
                    x: .value("Fortschritt", point.percent),
                    y: .value("Stapel", point.name)
                )
                .foregroundStyle(point.color.gradient)
                .cornerRadius(4)
                .annotation(position: .trailing, spacing: 3) {
                    Text("\(Int(point.percent.rounded())) %")
                        .font(SWFont.tiny)
                        .foregroundStyle(.secondary)
                }
            }
            .chartXScale(domain: 0.0...110.0)
            .chartLegend(.hidden)
            .frame(height: 200)
        }
    }

    private var planCard: some View {
        StatisticsCard(
            title: "Lernpläne",
            symbol: "calendar.badge.clock",
            subtitle: "\(store.data.studyPlans.count) Pläne",
            hasData: !planProgress.isEmpty,
            emptyMessage: "Erstelle Lernpläne, um den Fortschritt deiner Vorbereitung zu verfolgen."
        ) {
            Chart(planProgress) { point in
                BarMark(
                    x: .value("Fortschritt", point.percent),
                    y: .value("Plan", point.name)
                )
                .foregroundStyle(point.color.gradient)
                .cornerRadius(4)
                .annotation(position: .trailing, spacing: 3) {
                    Text("\(Int(point.percent.rounded())) %")
                        .font(SWFont.tiny)
                        .foregroundStyle(.secondary)
                }
            }
            .chartXScale(domain: 0.0...110.0)
            .chartLegend(.hidden)
            .frame(height: 200)
        }
    }

    // MARK: - Helfer

    private func weeklySeries(compute: (Date) -> Int) -> [WeeklyValue] {
        let calendar = DateKit.calendar
        let currentWeekStart = DateKit.startOfWeek(Date(), mondayFirst: store.data.settings.weekStartsOnMonday)
        var values: [WeeklyValue] = []
        for offset in stride(from: 7, through: 0, by: -1) {
            guard let week = calendar.date(byAdding: .day, value: -7 * offset, to: currentWeekStart) else { continue }
            if let year = selectedYear, week < DateKit.startOfDay(year.start) {
                continue
            }
            values.append(WeeklyValue(
                id: week,
                week: week,
                value: compute(week),
                label: "KW \(DateKit.isoWeek(week))"
            ))
        }
        return values
    }

    private func shortLabel(_ text: String) -> String {
        if text.count <= 12 { return text }
        return String(text.prefix(11)) + "…"
    }

    private func formatMinutes(_ minutes: Int) -> String {
        guard minutes > 0 else { return "0 Min." }
        let hours = minutes / 60
        let rest = minutes % 60
        if hours == 0 { return "\(rest) Min." }
        if rest == 0 { return "\(hours) Std." }
        return "\(hours) Std. \(rest) Min."
    }
}

// MARK: - Karten-Wrapper

private struct StatisticsCard<Content: View>: View {
    let title: String
    let symbol: String
    let subtitle: String?
    let hasData: Bool
    let emptyMessage: String
    let content: Content

    init(title: String, symbol: String, subtitle: String?, hasData: Bool, emptyMessage: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.symbol = symbol
        self.subtitle = subtitle
        self.hasData = hasData
        self.emptyMessage = emptyMessage
        self.content = content()
    }

    var body: some View {
        SWCard(title, symbol: symbol, tint: .purple) {
            if let subtitle {
                Text(subtitle)
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)
            }
            if hasData {
                content
            } else {
                SWEmptyState(
                    symbol: "chart.bar",
                    title: "Keine Daten",
                    message: emptyMessage
                )
                .frame(height: 200)
            }
        }
    }
}

// MARK: - Datenmodelle

private struct SubjectAveragePoint: Identifiable {
    let id: UUID
    let name: String
    let code: String
    let average: Double
    let count: Int
    let color: Color
}

private struct MonthlyGradePoint: Identifiable {
    let id: Date
    let date: Date
    let average: Double
    let count: Int
}

private struct AttendanceBar: Identifiable {
    let id: String
    let title: String
    let count: Int
    let color: Color
}

private struct WeeklyValue: Identifiable {
    let id: Date
    let week: Date
    let value: Int
    let label: String
}

private struct ExamResultPoint: Identifiable {
    let id: UUID
    let label: String
    let date: Date
    let value: Double
    let color: Color
}

private struct ProgressPoint: Identifiable {
    let id: UUID
    let name: String
    let percent: Double
    let color: Color
}
