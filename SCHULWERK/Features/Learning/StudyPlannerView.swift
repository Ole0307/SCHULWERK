import SwiftUI

struct StudyPlannerView: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app

    @State private var selectedPlanID: UUID?
    @State private var sheet: PlannerSheet?

    private enum PlannerSheet: Identifiable {
        case newPlan
        case examPlan
        case editPlan(StudyPlan)
        case block(planID: UUID, block: StudyBlock?)
        case session(plan: StudyPlan)

        var id: String {
            switch self {
            case .newPlan: return "new"
            case .examPlan: return "exam"
            case .editPlan(let plan): return "edit-\(plan.id)"
            case .block(let planID, let block): return "block-\(planID)-\(block?.id.uuidString ?? "new")"
            case .session(let plan): return "session-\(plan.id)"
            }
        }
    }

    private var plans: [StudyPlan] {
        store.data.studyPlans.sorted { $0.createdAt > $1.createdAt }
    }

    private var selectedPlan: StudyPlan? {
        if let selectedPlanID, let plan = plans.first(where: { $0.id == selectedPlanID }) {
            return plan
        }
        return plans.first
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SWSpacing.lg) {
                SWPageHeader(
                    title: "Lernplaner",
                    subtitle: "Prüfungsvorbereitung strukturiert planen",
                    symbol: "calendar.badge.clock",
                    tint: .indigo
                ) {
                    HStack(spacing: SWSpacing.xs) {
                        Button {
                            sheet = .examPlan
                        } label: {
                            Label("Aus Prüfung planen", systemImage: "wand.and.stars")
                        }
                        .buttonStyle(SWSecondaryButtonStyle())

                        Button {
                            sheet = .newPlan
                        } label: {
                            Label("Neuer Plan", systemImage: "plus")
                        }
                        .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
                    }
                }
                overview
            if plans.isEmpty {
                SWCard {
                    SWEmptyState(
                        symbol: "calendar.badge.clock",
                        title: "Noch kein Lernplan",
                        message: "Erstelle einen Lernplan manuell oder lasse ihn automatisch aus einer anstehenden Prüfung erzeugen.",
                        actionTitle: "Lernplan aus Prüfung erstellen"
                    ) {
                        sheet = .examPlan
                    }
                }
            } else {
                HStack(alignment: .top, spacing: SWSpacing.lg) {
                    planList
                        .frame(width: 276)
                    if let plan = selectedPlan {
                        planDetail(plan)
                    } else {
                        SWCard {
                            SWEmptyState(symbol: "sidebar.left", title: "Plan auswählen", message: "Wähle links einen Lernplan aus.")
                        }
                    }
                }
            }
            }
            .padding(.horizontal, SWSpacing.xl)
            .padding(.vertical, SWSpacing.lg)
            .frame(maxWidth: 1440, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .background(Color.swCanvas)
        .sheet(item: $sheet) { sheet in
            sheetContent(sheet)
                .environment(store)
                .environment(app)
        }
        .onAppear {
            if selectedPlanID == nil { selectedPlanID = plans.first?.id }
        }
    }

    // MARK: - Übersicht

    private var overview: some View {
        HStack(spacing: SWSpacing.sm) {
            SWStatTile(
                label: "Lernpläne",
                value: "\(plans.count)",
                note: plans.isEmpty ? "Noch keine Planung" : "\(plans.filter { $0.progress < 1 }.count) aktiv",
                symbol: "calendar.badge.clock",
                tint: .indigo
            )
            SWStatTile(
                label: "Geplante Zeit",
                value: PlannerMath.duration(plans.reduce(0) { $0 + $1.totalMinutes }),
                note: "\(PlannerMath.duration(plans.reduce(0) { $0 + $1.completedMinutes })) erledigt",
                symbol: "hourglass",
                tint: .orange
            )
            SWStatTile(
                label: "Offene Blöcke",
                value: "\(plans.reduce(0) { $0 + $1.blocks.filter { !$0.isDone }.count })",
                note: overdueBlocksCount > 0 ? "\(overdueBlocksCount) überfällig" : "Alles im Zeitplan",
                symbol: "square.stack.3d.up",
                tint: overdueBlocksCount > 0 ? .red : .green
            )
            SWStatTile(
                label: "Lernzeit diese Woche",
                value: PlannerMath.duration(store.learningMinutesThisWeek),
                note: "\(store.data.learningSessions.count) Einheiten erfasst",
                symbol: "brain.head.profile",
                tint: .purple
            )
        }
    }

    private var overdueBlocksCount: Int {
        let today = DateKit.startOfDay(Date())
        return plans.reduce(0) { partial, plan in
            partial + plan.blocks.filter { !$0.isDone && $0.date < today }.count
        }
    }

    // MARK: - Planliste

    private var planList: some View {
        VStack(alignment: .leading, spacing: SWSpacing.xs) {
            SWSectionTitle(title: "Pläne", subtitle: "\(plans.count) gespeichert")
            VStack(spacing: SWSpacing.xxs) {
                ForEach(plans) { plan in
                    PlannerPlanRow(
                        plan: plan,
                        subjectName: store.subjectName(plan.subjectID),
                        subjectColor: store.subjectColor(plan.subjectID),
                        isSelected: selectedPlan?.id == plan.id
                    ) {
                        selectedPlanID = plan.id
                    }
                    .contextMenu {
                        Button("Bearbeiten") { sheet = .editPlan(plan) }
                        Button("Lernzeit erfassen") { sheet = .session(plan: plan) }
                        Divider()
                        Button("Lernplan löschen", role: .destructive) { deletePlan(plan) }
                    }
                }
            }
        }
    }

    // MARK: - Detail

    private func planDetail(_ plan: StudyPlan) -> some View {
        VStack(alignment: .leading, spacing: SWSpacing.lg) {
            SWCard {
                VStack(alignment: .leading, spacing: SWSpacing.md) {
                    HStack(alignment: .top, spacing: SWSpacing.md) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: SWSpacing.xs) {
                                SWBadge(text: store.subjectCode(plan.subjectID), tint: store.subjectColor(plan.subjectID), filled: true)
                                if plan.isAutoGenerated {
                                    SWBadge(text: "Automatisch", tint: .indigo, symbol: "wand.and.stars")
                                }
                                if plan.progress >= 1 {
                                    SWBadge(text: "Abgeschlossen", tint: .green, symbol: "checkmark")
                                }
                            }
                            Text(plan.title)
                                .font(SWFont.pageTitle)
                            Text("\(DateKit.format(plan.startDate, choice: store.data.settings.dateFormat)) – \(DateKit.format(plan.endDate, choice: store.data.settings.dateFormat))")
                                .font(SWFont.secondary)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        SWRing(
                            progress: plan.progress,
                            tint: store.subjectColor(plan.subjectID),
                            lineWidth: 8,
                            label: "\(Int((plan.progress * 100).rounded()))%",
                            sublabel: "Fortschritt"
                        )
                        .frame(width: 78, height: 78)
                    }

                    HStack(spacing: SWSpacing.md) {
                        detailMetric("Blöcke", "\(plan.blocks.count)", Color.swTextSecondary)
                        detailMetric("Gesamt", PlannerMath.duration(plan.totalMinutes), Color.swTextSecondary)
                        detailMetric("Erledigt", PlannerMath.duration(plan.completedMinutes), .green)
                        detailMetric("Offen", "\(plan.blocks.filter { !$0.isDone }.count)", .orange)
                        Spacer()
                    }

                    HStack(spacing: SWSpacing.xs) {
                        Button {
                            sheet = .block(planID: plan.id, block: nil)
                        } label: {
                            Label("Lernblock", systemImage: "plus")
                        }
                        .buttonStyle(SWSecondaryButtonStyle())

                        Button {
                            sheet = .session(plan: plan)
                        } label: {
                            Label("Lernzeit erfassen", systemImage: "timer")
                        }
                        .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))

                        Spacer()

                        Menu {
                            Button("Plan bearbeiten") { sheet = .editPlan(plan) }
                            if let examID = plan.examID, let exam = store.data.exams.first(where: { $0.id == examID }) {
                                Button("Prüfung öffnen") {
                                    app.selectedExamID = exam.id
                                    app.section = .exams
                                }
                            }
                            Button("Plan löschen", role: .destructive) { deletePlan(plan) }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                        .menuStyle(.borderlessButton)
                        .menuIndicator(.hidden)
                        .frame(width: 30)
                    }
                }
            }

            if let examID = plan.examID, let exam = store.data.exams.first(where: { $0.id == examID }) {
                examBanner(exam)
            }

            SWCard("Lernblöcke") {
                if plan.blocks.isEmpty {
                    SWEmptyState(
                        symbol: "square.stack.3d.up",
                        title: "Keine Lernblöcke",
                        message: "Füge einzelne Blöcke hinzu oder erstelle den Plan neu aus einer Prüfung.",
                        actionTitle: "Block hinzufügen"
                    ) {
                        sheet = .block(planID: plan.id, block: nil)
                    }
                } else {
                    VStack(spacing: SWSpacing.xxs) {
                        ForEach(PlannerMath.groupByDay(plan.blocks)) { group in
                            dayHeader(group.day, count: group.blocks.count)
                            ForEach(group.blocks) { block in
                                PlannerBlockRow(
                                    block: block,
                                    subjectColor: store.subjectColor(plan.subjectID),
                                    isOverdue: !block.isDone && block.date < DateKit.startOfDay(Date()),
                                    onToggle: { toggleBlock(block, in: plan) }
                                )
                                .contextMenu {
                                    Button(block.isDone ? "Als offen markieren" : "Als erledigt markieren") {
                                        toggleBlock(block, in: plan)
                                    }
                                    Button("Bearbeiten") { sheet = .block(planID: plan.id, block: block) }
                                    Button("Löschen", role: .destructive) { deleteBlock(block, from: plan) }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func examBanner(_ exam: Exam) -> some View {
        HStack(spacing: SWSpacing.md) {
            ZStack {
                RoundedRectangle(cornerRadius: SWRadius.md, style: .continuous)
                    .fill(Color.pink.opacity(0.12))
                Image(systemName: exam.kind.symbol)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.pink)
            }
            .frame(width: 38, height: 38)

            VStack(alignment: .leading, spacing: 2) {
                Text(exam.title)
                    .font(SWFont.bodyStrong)
                Text("\(exam.kind.title) · \(store.subjectName(exam.subjectID))")
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 1) {
                Text(dateCountdown(exam.date))
                    .font(SWFont.bodyStrong)
                    .foregroundStyle(exam.daysUntil <= 3 ? Color.red : Color.pink)
                Text(DateKit.format(exam.date, choice: store.data.settings.dateFormat))
                    .font(SWFont.tiny)
                    .foregroundStyle(.secondary)
            }
            SWIconButton(symbol: "arrow.up.right.square", help: "Prüfung öffnen") {
                app.selectedExamID = exam.id
                app.section = .exams
            }
        }
        .padding(SWSpacing.md)
        .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.lg, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: SWRadius.lg, style: .continuous).strokeBorder(Color.swStroke))
    }

    private func dayHeader(_ day: Date, count: Int) -> some View {
        HStack(spacing: SWSpacing.xs) {
            Text(DateKit.relativeLabel(day, choice: store.data.settings.dateFormat))
                .font(SWFont.caption)
                .foregroundStyle(DateKit.isToday(day) ? Color.accentColor : Color.secondary)
            Text("·")
                .font(SWFont.caption)
                .foregroundStyle(.tertiary)
            Text("\(count) Block\(count == 1 ? "" : "e")")
                .font(SWFont.caption)
                .foregroundStyle(.tertiary)
            Spacer()
        }
        .padding(.top, SWSpacing.xs)
    }

    private func detailMetric(_ label: String, _ value: String, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(SWFont.tiny)
                .foregroundStyle(.secondary)
            Text(value)
                .font(SWFont.number)
                .foregroundStyle(tint)
        }
    }

    // MARK: - Aktionen

    private func toggleBlock(_ block: StudyBlock, in plan: StudyPlan) {
        guard var copy = plans.first(where: { $0.id == plan.id }),
              let index = copy.blocks.firstIndex(where: { $0.id == block.id }) else { return }
        copy.blocks[index].isDone.toggle()
        store.upsert(copy, in: \.studyPlans)
        if copy.blocks[index].isDone {
            app.showToast("Lernblock erledigt")
        }
    }

    private func deleteBlock(_ block: StudyBlock, from plan: StudyPlan) {
        guard var copy = plans.first(where: { $0.id == plan.id }) else { return }
        copy.blocks.removeAll { $0.id == block.id }
        store.upsert(copy, in: \.studyPlans)
        store.log("Lernblock gelöscht", symbol: "trash")
    }

    private func deletePlan(_ plan: StudyPlan) {
        store.delete(id: plan.id, from: \.studyPlans)
        store.log("Lernplan „\(plan.title)“ gelöscht", symbol: "trash")
        app.showToast("Lernplan gelöscht")
        selectedPlanID = nil
    }

    private func saveBlock(planID: UUID, block: StudyBlock) {
        guard var plan = store.data.studyPlans.first(where: { $0.id == planID }) else { return }
        if let index = plan.blocks.firstIndex(where: { $0.id == block.id }) {
            plan.blocks[index] = block
        } else {
            plan.blocks.append(block)
        }
        plan.blocks.sort { $0.date < $1.date }
        store.upsert(plan, in: \.studyPlans)
    }

    // MARK: - Sheets

    @ViewBuilder
    private func sheetContent(_ sheet: PlannerSheet) -> some View {
        switch sheet {
        case .newPlan:
            PlannerEditorSheet(plan: nil, mode: .manual) { plan in
                store.upsert(plan, in: \.studyPlans)
                selectedPlanID = plan.id
                store.log("Lernplan „\(plan.title)“ erstellt", symbol: "calendar.badge.plus")
                app.showToast("Lernplan erstellt")
            }
        case .examPlan:
            PlannerExamSheet { plan in
                store.upsert(plan, in: \.studyPlans)
                selectedPlanID = plan.id
                store.log("Lernplan „\(plan.title)“ aus Prüfung erstellt", symbol: "wand.and.stars")
                app.showToast("Lernplan aus Prüfung erstellt")
            }
        case .editPlan(let plan):
            PlannerEditorSheet(plan: plan, mode: .edit) { updated in
                store.upsert(updated, in: \.studyPlans)
                selectedPlanID = updated.id
                app.showToast("Lernplan aktualisiert")
            }
        case .block(let planID, let block):
            PlannerBlockSheet(block: block, defaultMinutes: store.data.settings.studyBlockMinutes) { saved in
                saveBlock(planID: planID, block: saved)
                app.showToast(block == nil ? "Lernblock hinzugefügt" : "Lernblock aktualisiert")
            }
        case .session(let plan):
            PlannerSessionSheet(plan: plan) { session in
                store.upsert(session, in: \.learningSessions)
                store.log("\(session.minutes) Min. gelernt: \(plan.title)", symbol: "brain.head.profile")
                app.showToast("Lernzeit erfasst")
            }
        }
    }

    private func dateCountdown(_ date: Date) -> String {
        let days = DateKit.daysBetween(Date(), date)
        switch days {
        case 0: return "Heute"
        case 1: return "Morgen"
        case ..<0: return "Vorbei"
        default: return "in \(days) Tagen"
        }
    }
}

// MARK: - Zeilen

private struct PlannerPlanRow: View {
    let plan: StudyPlan
    let subjectName: String
    let subjectColor: Color
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(subjectColor)
                        .frame(width: 7, height: 7)
                    Text(subjectName)
                        .font(SWFont.tiny)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer()
                    if plan.progress >= 1 {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(.green)
                    }
                }
                Text(plan.title)
                    .font(SWFont.bodyStrong)
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                HStack(spacing: 5) {
                    Text("\(plan.blocks.filter { !$0.isDone }.count) offen")
                    Text("·")
                    Text(PlannerMath.duration(plan.totalMinutes))
                    Spacer()
                    Text("\(Int((plan.progress * 100).rounded())) %")
                }
                .font(SWFont.tiny)
                .foregroundStyle(.secondary)
                SWProgressBar(value: plan.progress, tint: subjectColor, height: 4)
            }
            .padding(SWSpacing.sm)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isSelected ? Color.accentColor.opacity(0.09) : Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.md, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: SWRadius.md, style: .continuous)
                    .strokeBorder(isSelected ? Color.accentColor.opacity(0.35) : Color.swStroke, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

private struct PlannerBlockRow: View {
    let block: StudyBlock
    let subjectColor: Color
    let isOverdue: Bool
    let onToggle: () -> Void

    var body: some View {
        HStack(spacing: SWSpacing.sm) {
            Button(action: onToggle) {
                Image(systemName: block.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(block.isDone ? Color.green : (isOverdue ? Color.red : Color.secondary))
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 2) {
                Text(block.topic.isEmpty ? "Lernblock" : block.topic)
                    .font(SWFont.body)
                    .strikethrough(block.isDone)
                    .foregroundStyle(block.isDone ? Color.secondary : Color.primary)
                HStack(spacing: 5) {
                    Text("\(block.minutes) Min.")
                    if isOverdue {
                        Text("· überfällig")
                            .foregroundStyle(.red)
                    }
                }
                .font(SWFont.tiny)
                .foregroundStyle(.secondary)
            }
            Spacer()
            if block.isDone {
                SWBadge(text: "Erledigt", tint: .green)
            } else {
                SWBadge(text: "\(block.minutes) Min.", tint: subjectColor)
            }
        }
        .padding(.horizontal, SWSpacing.sm)
        .padding(.vertical, 6)
        .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
    }
}

// MARK: - Editor

private struct PlannerEditorSheet: View {
    enum Mode: Equatable { case manual, edit }

    let plan: StudyPlan?
    let mode: Mode
    let onSave: (StudyPlan) -> Void

    @Environment(SchoolStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var subjectID: UUID?
    @State private var examID: UUID?
    @State private var startDate = DateKit.startOfDay(Date())
    @State private var endDate = DateKit.adding(days: 14, to: DateKit.startOfDay(Date()))
    @State private var topicsText = ""
    @State private var minutesPerBlock = 45
    @State private var distribute = true

    private var topics: [String] { PlannerMath.splitTopics(topicsText) }

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.md) {
            Text(mode == .manual ? "Neuer Lernplan" : "Lernplan bearbeiten")
                .font(SWFont.sectionTitle)
                .padding(.bottom, 2)

            formRow("Titel") {
                TextField("z. B. Netzwerktechnik wiederholen", text: $title)
                    .textFieldStyle(.plain)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
            }

            formRow("Fach") {
                Picker("", selection: $subjectID) {
                    Text("Kein Fach").tag(UUID?.none)
                    ForEach(store.sortedSubjects) { subject in
                        Text(subject.name).tag(UUID?.some(subject.id))
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 260)
            }

            formRow("Prüfung") {
                Picker("", selection: $examID) {
                    Text("Keine Verknüpfung").tag(UUID?.none)
                    ForEach(store.data.exams.sorted { $0.date < $1.date }) { exam in
                        Text("\(exam.title) · \(DateKit.format(exam.date, choice: store.data.settings.dateFormat))")
                            .tag(UUID?.some(exam.id))
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 260)
            }

            HStack(spacing: SWSpacing.md) {
                dateField("Beginn", date: $startDate)
                dateField("Ende", date: $endDate)
            }

            formRow("Minuten pro Block") {
                Stepper("\(minutesPerBlock) Min.", value: $minutesPerBlock, in: 15...180, step: 15)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Themen")
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)
                TextEditor(text: $topicsText)
                    .font(SWFont.body)
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .frame(height: 78)
                    .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous).strokeBorder(Color.swStroke))
                Text("Ein Thema pro Zeile oder durch Komma getrennt. Ohne Angabe wird ein Wiederholungsblock erstellt.")
                    .font(SWFont.tiny)
                    .foregroundStyle(.tertiary)
            }

            Toggle("Blöcke automatisch auf den Zeitraum verteilen", isOn: $distribute)
                .toggleStyle(.checkbox)
                .font(SWFont.body)

            if distribute {
                HStack(spacing: 5) {
                    Image(systemName: "info.circle")
                    Text("\(max(1, topics.count)) Blöcke · \(PlannerMath.duration(max(1, topics.count) * minutesPerBlock))")
                }
                .font(SWFont.caption)
                .foregroundStyle(.secondary)
            }

            HStack {
                Spacer()
                Button("Abbrechen") { dismiss() }
                    .buttonStyle(SWSecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button(mode == .manual ? "Erstellen" : "Speichern") { save() }
                    .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
                    .keyboardShortcut(.defaultAction)
                    .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty || endDate < startDate)
            }
        }
        .padding(SWSpacing.lg)
        .frame(width: 540)
        .background(Color.swCanvas)
        .onAppear {
            minutesPerBlock = store.data.settings.studyBlockMinutes
            if let plan {
                title = plan.title
                subjectID = plan.subjectID
                examID = plan.examID
                startDate = plan.startDate
                endDate = plan.endDate
                topicsText = plan.blocks.map(\.topic).joined(separator: "\n")
                distribute = false
            } else if let exam = store.upcomingExams.first {
                examID = exam.id
                subjectID = exam.subjectID
                if title.isEmpty { title = "Vorbereitung: \(exam.title)" }
            }
        }
    }

    private func save() {
        let cleanedTitle = title.trimmingCharacters(in: .whitespaces)
        let planTopics = topics
        var result = plan ?? StudyPlan(
            title: cleanedTitle,
            subjectID: subjectID,
            examID: examID,
            startDate: DateKit.startOfDay(startDate),
            endDate: DateKit.startOfDay(endDate),
            blocks: [],
            isAutoGenerated: false
        )
        result.title = cleanedTitle
        result.subjectID = subjectID
        result.examID = examID
        result.startDate = DateKit.startOfDay(startDate)
        result.endDate = DateKit.startOfDay(endDate)

        if distribute {
            let days = PlannerMath.days(from: result.startDate, through: result.endDate)
            result.blocks = PlannerMath.makeBlocks(
                topics: planTopics.isEmpty ? ["Wiederholung"] : planTopics,
                minutes: minutesPerBlock,
                days: days
            )
        } else if result.blocks.isEmpty {
            result.blocks = [StudyBlock(date: result.startDate, minutes: minutesPerBlock, topic: planTopics.first ?? "Wiederholung")]
        }
        onSave(result)
        dismiss()
    }

    private func formRow<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: SWSpacing.md) {
            Text(title)
                .font(SWFont.body)
                .frame(width: 140, alignment: .leading)
            content()
        }
    }

    private func dateField(_ title: String, date: Binding<Date>) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(SWFont.caption)
                .foregroundStyle(.secondary)
            DatePicker("", selection: date, displayedComponents: .date)
                .labelsHidden()
        }
    }
}

// MARK: - Automatischer Plan

private struct PlannerExamSheet: View {
    let onSave: (StudyPlan) -> Void

    @Environment(SchoolStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var examID: UUID?
    @State private var startDate = DateKit.startOfDay(Date())
    @State private var topicsText = ""
    @State private var minutesPerBlock = 45
    @State private var blocksPerTopic = 1

    private var selectedExam: Exam? {
        store.data.exams.first { $0.id == examID }
    }

    private var topics: [String] {
        PlannerMath.splitTopics(topicsText)
    }

    private var endDate: Date {
        guard let exam = selectedExam else { return startDate }
        return DateKit.adding(days: -1, to: DateKit.startOfDay(exam.date))
    }

    private var availableDays: [Date] {
        PlannerMath.days(from: startDate, through: max(startDate, endDate))
    }

    private var plannedBlocks: [StudyBlock] {
        let finalTopics = topics.isEmpty ? ["Wiederholung"] : topics
        let expanded = finalTopics.flatMap { topic in
            (0..<max(1, blocksPerTopic)).map { index in
                blocksPerTopic > 1 ? "\(topic) · Teil \(index + 1)" : topic
            }
        }
        return PlannerMath.makeBlocks(topics: expanded, minutes: minutesPerBlock, days: availableDays)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.md) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Lernplan aus Prüfung")
                        .font(SWFont.sectionTitle)
                    Text("Themen und Lernzeit werden automatisch verteilt.")
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "wand.and.stars")
                    .font(.system(size: 18))
                    .foregroundStyle(.indigo)
            }

            if store.upcomingExams.isEmpty {
                SWEmptyState(
                    symbol: "doc.text.magnifyingglass",
                    title: "Keine anstehende Prüfung",
                    message: "Lege zuerst unter „Prüfungen“ einen Termin an. Danach kann SCHULWERK die Vorbereitung planen."
                )
            } else {
                formRow("Prüfung") {
                    Picker("", selection: $examID) {
                        ForEach(store.upcomingExams) { exam in
                            Text("\(exam.title) · \(store.subjectName(exam.subjectID))")
                                .tag(UUID?.some(exam.id))
                        }
                    }
                    .labelsHidden()
                    .frame(maxWidth: 300)
                }

                if let exam = selectedExam {
                    HStack(spacing: SWSpacing.md) {
                        infoPill("Prüfung", DateKit.format(exam.date, choice: store.data.settings.dateFormat), .pink)
                        infoPill("Verbleibend", "\(max(0, DateKit.daysBetween(Date(), exam.date))) Tage", .indigo)
                        infoPill("Lernfenster", "\(availableDays.count) Tage", .teal)
                    }
                }

                formRow("Lernbeginn") {
                    DatePicker("", selection: $startDate, displayedComponents: .date)
                        .labelsHidden()
                }

                formRow("Blöcke pro Thema") {
                    Stepper("\(blocksPerTopic)", value: $blocksPerTopic, in: 1...5)
                }

                formRow("Minuten pro Block") {
                    Stepper("\(minutesPerBlock) Min.", value: $minutesPerBlock, in: 15...180, step: 15)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Themen (aus der Prüfung übernommen)")
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                    TextEditor(text: $topicsText)
                        .font(SWFont.body)
                        .scrollContentBackground(.hidden)
                        .padding(6)
                        .frame(height: 84)
                        .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous).strokeBorder(Color.swStroke))
                }

                HStack(spacing: SWSpacing.md) {
                    SWStatTile(
                        label: "Lernblöcke",
                        value: "\(plannedBlocks.count)",
                        note: "\(availableDays.count) verfügbare Tage",
                        symbol: "square.stack.3d.up",
                        tint: .indigo
                    )
                    SWStatTile(
                        label: "Lernzeit",
                        value: PlannerMath.duration(plannedBlocks.reduce(0) { $0 + $1.minutes }),
                        note: "\(plannedBlocks.count) Blöcke",
                        symbol: "hourglass",
                        tint: .orange
                    )
                }

                if plannedBlocks.count > 0 {
                    previewList
                }

                HStack {
                    Spacer()
                    Button("Abbrechen") { dismiss() }
                        .buttonStyle(SWSecondaryButtonStyle())
                        .keyboardShortcut(.cancelAction)
                    Button("Plan erstellen") { createPlan() }
                        .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
                        .keyboardShortcut(.defaultAction)
                        .disabled(selectedExam == nil || plannedBlocks.isEmpty || endDate < startDate)
                }
            }
        }
        .padding(SWSpacing.lg)
        .frame(width: 620)
        .frame(minHeight: 480)
        .background(Color.swCanvas)
        .onAppear {
            minutesPerBlock = store.data.settings.studyBlockMinutes
            if examID == nil { examID = store.upcomingExams.first?.id }
            loadExam()
        }
        .onChange(of: examID) { _, _ in loadExam() }
    }

    private var previewList: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Vorschau")
                .font(SWFont.caption)
                .foregroundStyle(.secondary)
            ScrollView {
                VStack(spacing: 3) {
                    ForEach(Array(plannedBlocks.prefix(8))) { block in
                        HStack(spacing: SWSpacing.xs) {
                            Text(DateKit.format(block.date, choice: .ddMMyy))
                                .font(SWFont.monoSmall)
                                .foregroundStyle(.secondary)
                                .frame(width: 62, alignment: .leading)
                            Text(block.topic)
                                .font(SWFont.caption)
                                .lineLimit(1)
                            Spacer()
                            Text("\(block.minutes) Min.")
                                .font(SWFont.tiny)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                    }
                    if plannedBlocks.count > 8 {
                        Text("… und \(plannedBlocks.count - 8) weitere Blöcke")
                            .font(SWFont.tiny)
                            .foregroundStyle(.tertiary)
                            .padding(.top, 2)
                    }
                }
            }
            .frame(maxHeight: 130)
        }
    }

    private func loadExam() {
        guard let exam = selectedExam else { return }
        if topicsText.isEmpty {
            topicsText = exam.topics
        }
    }

    private func createPlan() {
        guard let exam = selectedExam else { return }
        let plan = StudyPlan(
            title: "Vorbereitung: \(exam.title)",
            subjectID: exam.subjectID,
            examID: exam.id,
            startDate: DateKit.startOfDay(min(startDate, exam.date)),
            endDate: DateKit.startOfDay(max(startDate, endDate)),
            blocks: plannedBlocks,
            isAutoGenerated: true
        )
        onSave(plan)
        dismiss()
    }

    private func formRow<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: SWSpacing.md) {
            Text(title)
                .font(SWFont.body)
                .frame(width: 150, alignment: .leading)
            content()
            Spacer(minLength: 0)
        }
    }

    private func infoPill(_ label: String, _ value: String, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(SWFont.tiny)
                .foregroundStyle(.secondary)
            Text(value)
                .font(SWFont.caption)
                .foregroundStyle(tint)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(tint.opacity(0.08), in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
    }
}

// MARK: - Block-Editor

private struct PlannerBlockSheet: View {
    let block: StudyBlock?
    let defaultMinutes: Int
    let onSave: (StudyBlock) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var date = DateKit.startOfDay(Date())
    @State private var minutes = 45
    @State private var topic = ""
    @State private var isDone = false

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.md) {
            Text(block == nil ? "Lernblock hinzufügen" : "Lernblock bearbeiten")
                .font(SWFont.sectionTitle)

            HStack(spacing: SWSpacing.md) {
                Text("Datum")
                    .font(SWFont.body)
                    .frame(width: 100, alignment: .leading)
                DatePicker("", selection: $date, displayedComponents: .date)
                    .labelsHidden()
            }
            HStack(spacing: SWSpacing.md) {
                Text("Dauer")
                    .font(SWFont.body)
                    .frame(width: 100, alignment: .leading)
                Stepper("\(minutes) Minuten", value: $minutes, in: 15...240, step: 15)
            }
            HStack(spacing: SWSpacing.md) {
                Text("Thema")
                    .font(SWFont.body)
                    .frame(width: 100, alignment: .leading)
                TextField("z. B. Subnetting Übungen", text: $topic)
                    .textFieldStyle(.plain)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
            }
            Toggle("Bereits erledigt", isOn: $isDone)
                .toggleStyle(.checkbox)
                .font(SWFont.body)

            HStack {
                Spacer()
                Button("Abbrechen") { dismiss() }
                    .buttonStyle(SWSecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button("Speichern") {
                    var result = block ?? StudyBlock(date: DateKit.startOfDay(date), minutes: minutes, topic: topic)
                    result.date = DateKit.startOfDay(date)
                    result.minutes = minutes
                    result.topic = topic.trimmingCharacters(in: .whitespacesAndNewlines)
                    result.isDone = isDone
                    onSave(result)
                    dismiss()
                }
                .buttonStyle(SWPrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(SWSpacing.lg)
        .frame(width: 460)
        .background(Color.swCanvas)
        .onAppear {
            if let block {
                date = block.date
                minutes = block.minutes
                topic = block.topic
                isDone = block.isDone
            } else {
                minutes = defaultMinutes
            }
        }
    }
}

// MARK: - Lernzeit

private struct PlannerSessionSheet: View {
    let plan: StudyPlan
    let onSave: (LearningSession) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var minutes = 45
    @State private var note = ""
    @State private var date = Date()

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.md) {
            Text("Lernzeit erfassen")
                .font(SWFont.sectionTitle)
            Text(plan.title)
                .font(SWFont.caption)
                .foregroundStyle(.secondary)

            HStack(spacing: SWSpacing.md) {
                Text("Dauer")
                    .font(SWFont.body)
                    .frame(width: 90, alignment: .leading)
                Stepper("\(minutes) Minuten", value: $minutes, in: 5...480, step: 5)
            }
            HStack(spacing: SWSpacing.md) {
                Text("Datum")
                    .font(SWFont.body)
                    .frame(width: 90, alignment: .leading)
                DatePicker("", selection: $date, displayedComponents: [.date, .hourAndMinute])
                    .labelsHidden()
            }
            HStack(spacing: SWSpacing.md) {
                Text("Notiz")
                    .font(SWFont.body)
                    .frame(width: 90, alignment: .leading)
                TextField("Was wurde gelernt?", text: $note)
                    .textFieldStyle(.plain)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
            }

            HStack {
                Spacer()
                Button("Abbrechen") { dismiss() }
                    .buttonStyle(SWSecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button("Speichern") {
                    let session = LearningSession(
                        date: date,
                        minutes: minutes,
                        subjectID: plan.subjectID,
                        note: note.trimmingCharacters(in: .whitespacesAndNewlines),
                        source: "Lernplan"
                    )
                    onSave(session)
                    dismiss()
                }
                .buttonStyle(SWPrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(SWSpacing.lg)
        .frame(width: 460)
        .background(Color.swCanvas)
        .onAppear { minutes = plan.blocks.first?.minutes ?? 45 }
    }
}

// MARK: - Rechenhilfen

private struct PlannerDayGroup: Identifiable {
    var id: Date { day }
    let day: Date
    var blocks: [StudyBlock]
}

private enum PlannerMath {
    static func splitTopics(_ text: String) -> [String] {
        text
            .components(separatedBy: CharacterSet(charactersIn: "\n,;•"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    static func days(from start: Date, through end: Date) -> [Date] {
        let first = DateKit.startOfDay(min(start, end))
        let last = DateKit.startOfDay(max(start, end))
        let count = DateKit.daysBetween(first, last)
        guard count >= 0, count < 400 else { return [first] }
        return (0...count).map { DateKit.adding(days: $0, to: first) }
    }

    /// Verteilt Themen gleichmäßig über die verfügbaren Tage.
    static func makeBlocks(topics: [String], minutes: Int, days: [Date]) -> [StudyBlock] {
        let cleanTopics = topics.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard !cleanTopics.isEmpty, !days.isEmpty else { return [] }
        let available = days.sorted()
        return cleanTopics.enumerated().map { index, topic in
            let position = cleanTopics.count == 1
                ? 0
                : Int((Double(index) / Double(max(1, cleanTopics.count - 1))) * Double(available.count - 1))
            let day = available[min(max(0, position), available.count - 1)]
            return StudyBlock(date: day, minutes: max(5, minutes), topic: topic)
        }
    }

    static func groupByDay(_ blocks: [StudyBlock]) -> [PlannerDayGroup] {
        let sorted = blocks.sorted { $0.date < $1.date }
        var result: [(Date, [StudyBlock])] = []
        for block in sorted {
            let day = DateKit.startOfDay(block.date)
            if let index = result.firstIndex(where: { $0.0 == day }) {
                result[index].1.append(block)
            } else {
                result.append((day, [block]))
            }
        }
        return result.map { PlannerDayGroup(day: $0.0, blocks: $0.1) }
    }

    static func duration(_ minutes: Int) -> String {
        guard minutes > 0 else { return "0 Min." }
        let hours = minutes / 60
        let rest = minutes % 60
        if hours == 0 { return "\(rest) Min." }
        if rest == 0 { return "\(hours) Std." }
        return "\(hours) Std. \(rest) Min."
    }
}
