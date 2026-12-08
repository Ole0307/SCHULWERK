import SwiftUI
import AppKit

/// Globale Schnellaufnahme mit natürlicher Sprache. Dieselbe Parser- und
/// Speicherlogik wird auch in Menüleiste und HUD verwendet.
struct SmartQuickEntryView: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss

    @State private var input = ""
    @State private var draft = SmartEntryDraft()
    @State private var hasParsed = false
    @State private var includeDate = false
    @State private var date = Date()
    @State private var context: SmartEntryContext?
    @State private var consumedSeed = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.md) {
            header
            inputField

            if hasParsed {
                previewCard
                editors
                alternatives
                footer
            } else {
                emptyState
            }
        }
        .padding(SWSpacing.lg)
        .frame(width: 640)
        .frame(minHeight: 460, alignment: .top)
        .background(Color.swCanvas)
        .onAppear(perform: consumeSeed)
    }

    // MARK: Kopf

    private var header: some View {
        HStack(spacing: SWSpacing.xs) {
            Label("Schnelleingabe", systemImage: "sparkles")
                .font(SWFont.sectionTitle)
            Text("versteht Deutsch")
                .font(SWFont.tiny)
                .foregroundStyle(.tertiary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color.swSurface, in: Capsule())
            Spacer()
            Text("⌥⌘N")
                .font(SWFont.tiny)
                .foregroundStyle(.tertiary)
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
    }

    private var inputField: some View {
        TextField("Prüfung in Netzwerktechnik nächsten Freitag", text: $input)
            .textFieldStyle(.plain)
            .font(.system(size: 18, weight: .medium))
            .padding(.horizontal, SWSpacing.md)
            .padding(.vertical, SWSpacing.sm)
            .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.md, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: SWRadius.md, style: .continuous)
                    .strokeBorder(Color.swStroke, lineWidth: 1)
            )
            .focused($focused)
            .onChange(of: input) { _, _ in parse() }
            .onSubmit { save() }
    }

    // MARK: Vorschau

    private var previewCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(store.accentColor)
                Text("ERKANNT")
                    .font(.system(size: 9, weight: .bold))
                    .tracking(0.8)
                    .foregroundStyle(store.accentColor)
                Spacer()
                Text(draft.reason)
                    .font(SWFont.tiny)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }

            HStack(spacing: 6) {
                chip(draft.kind.title, symbol: draft.kind.symbol, tint: store.accentColor)
                chip(
                    draft.subjectID == nil ? "Kein Fach" : store.subjectName(draft.subjectID),
                    symbol: "book.closed",
                    tint: draft.subjectID == nil ? .secondary : .indigo
                )
                if let date = draft.date {
                    chip(DateKit.format(date, choice: .ddMMyyyy), symbol: "calendar", tint: .orange)
                } else {
                    chip("Ohne Datum", symbol: "calendar.badge.minus", tint: .secondary)
                }
                chip(statusLabel, symbol: "circle.dashed", tint: .teal)
                Spacer(minLength: 0)
            }

            if let lesson = draft.lessonContextText.nonEmpty {
                HStack(spacing: 4) {
                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(store.accentColor)
                    Text("Aus dem Unterricht: \(lesson)")
                        .font(SWFont.tiny)
                        .foregroundStyle(.secondary)
                }
            }

            if let message = draft.validationMessage {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .font(SWFont.tiny)
                    .foregroundStyle(.orange)
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(store.accentColor.opacity(0.06), in: RoundedRectangle(cornerRadius: SWRadius.md, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: SWRadius.md, style: .continuous)
                .strokeBorder(store.accentColor.opacity(0.16), lineWidth: 1)
        )
    }

    private var statusLabel: String {
        switch draft.kind {
        case .exam: return "Geplant"
        case .task, .homework: return "Offen"
        case .reminder: return "Erinnert"
        default: return "Dokumentiert"
        }
    }

    private func chip(_ text: String, symbol: String, tint: Color) -> some View {
        HStack(spacing: 3) {
            Image(systemName: symbol)
                .font(.system(size: 8, weight: .semibold))
            Text(text)
                .font(.system(size: 10, weight: .medium))
                .lineLimit(1)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .foregroundStyle(tint)
        .background(tint.opacity(0.10), in: Capsule())
    }

    // MARK: Korrektur

    private var editors: some View {
        VStack(spacing: SWSpacing.xs) {
            HStack(spacing: SWSpacing.sm) {
                label("Titel")
                TextField("Titel", text: $draft.title)
                    .textFieldStyle(.plain)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous).strokeBorder(Color.swStroke))
            }

            HStack(spacing: SWSpacing.sm) {
                label("Typ")
                Picker("Typ", selection: kindBinding) {
                    ForEach(SmartEntryKind.allCases) { kind in
                        Label(kind.title, systemImage: kind.symbol).tag(kind)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(width: 200)

                label("Fach")
                Picker("Fach", selection: subjectBinding) {
                    Text("Kein Fach").tag(UUID?.none)
                    ForEach(store.sortedSubjects) { subject in
                        Text(subject.name).tag(UUID?.some(subject.id))
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(maxWidth: 220)
                Spacer()
            }

            HStack(spacing: SWSpacing.sm) {
                label("Datum")
                Toggle("Mit Datum", isOn: dateToggleBinding)
                    .toggleStyle(.checkbox)
                if includeDate {
                    DatePicker("", selection: dateBinding, displayedComponents: draft.kind == .reminder ? [.date, .hourAndMinute] : [.date])
                        .labelsHidden()
                        .datePickerStyle(.compact)
                }
                if draft.kind == .exam {
                    label("Art")
                    Picker("Art", selection: examKindBinding) {
                        ForEach(ExamKind.allCases) { kind in
                            Text(kind.title).tag(kind)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 150)
                }
                Spacer()
            }

            HStack(alignment: .top, spacing: SWSpacing.sm) {
                label("Details")
                    .padding(.top, 5)
                TextField("Optional", text: $draft.details, axis: .vertical)
                    .lineLimit(2...5)
                    .textFieldStyle(.plain)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous).strokeBorder(Color.swStroke))
            }
        }
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(SWFont.caption)
            .foregroundStyle(.secondary)
            .frame(width: 46, alignment: .leading)
    }

    @ViewBuilder
    private var alternatives: some View {
        if !draft.alternatives.isEmpty {
            HStack(spacing: 6) {
                Text("Auch möglich:")
                    .font(SWFont.tiny)
                    .foregroundStyle(.secondary)
                ForEach(draft.alternatives) { alternative in
                    Button(alternative.title) {
                        draft.kind = alternative
                        draft.noteCategory = alternative.noteCategory ?? .note
                        draft.alternatives = []
                    }
                    .buttonStyle(.plain)
                    .font(SWFont.tiny)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Color.swSurface, in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.swStroke))
                }
                Spacer()
            }
        }
    }

    private var footer: some View {
        HStack {
            Text("Eingabe wird lokal verarbeitet – ohne Cloud.")
                .font(SWFont.tiny)
                .foregroundStyle(.tertiary)
            Spacer()
            Button("Abbrechen") { dismiss() }
                .buttonStyle(SWSecondaryButtonStyle())
                .keyboardShortcut(.cancelAction)
            Button("Anlegen") { save() }
                .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
                .keyboardShortcut(.defaultAction)
                .disabled(!draft.canSave)
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: SWSpacing.xs) {
            Text("Beschreibe einfach, was ansteht.")
                .font(SWFont.secondary)
                .foregroundStyle(.secondary)
            HStack(spacing: SWSpacing.xs) {
                example("Prüfung 11.02.2027")
                example("Klausur in Netzwerktechnik nächsten Freitag")
                example("Hausaufgabe Seite 42 bis Montag")
            }
            HStack(spacing: SWSpacing.xs) {
                example("Heute IPv6 und Subnetting behandelt")
                example("Lernzettel für LF 8-1 erstellen")
                example("Am Donnerstag Lehrer wegen Projekt fragen")
            }
            .padding(.top, 2)
            Text("Typ, Fach und Datum erscheinen vor dem Speichern und lassen sich korrigieren.")
                .font(SWFont.tiny)
                .foregroundStyle(.tertiary)
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, SWSpacing.sm)
    }

    private func example(_ text: String) -> some View {
        Button(text) { input = text }
            .buttonStyle(.plain)
            .font(SWFont.tiny)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(Color.swSurface, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.swStroke, lineWidth: 1))
    }

    // MARK: Bindungen

    private var kindBinding: Binding<SmartEntryKind> {
        Binding(
            get: { draft.kind },
            set: { newValue in
                draft.kind = newValue
                draft.noteCategory = newValue.noteCategory ?? .note
                draft.alternatives = []
            }
        )
    }

    private var subjectBinding: Binding<UUID?> {
        Binding(
            get: { draft.subjectID },
            set: { newValue in
                draft.subjectID = newValue
                draft.subjectName = newValue.map { store.subjectName($0) } ?? ""
            }
        )
    }

    private var dateToggleBinding: Binding<Bool> {
        Binding(
            get: { includeDate },
            set: { newValue in
                includeDate = newValue
                draft.date = newValue ? DateKit.startOfDay(date) : nil
            }
        )
    }

    private var dateBinding: Binding<Date> {
        Binding(
            get: { date },
            set: { newValue in
                date = newValue
                if includeDate { draft.date = newValue }
            }
        )
    }

    private var examKindBinding: Binding<ExamKind> {
        Binding(
            get: { draft.examKind },
            set: { draft.examKind = $0 }
        )
    }

    // MARK: Aktionen

    private func consumeSeed() {
        guard !consumedSeed else { return }
        consumedSeed = true
        if let seed = app.quickEntrySeed {
            app.quickEntrySeed = nil
            context = seed.context
            if !seed.text.isEmpty {
                input = seed.text
            }
            if let subjectID = seed.subjectID {
                draft.subjectID = subjectID
                draft.subjectName = store.subjectName(subjectID)
                draft.lessonID = seed.lessonID
                draft.lessonContextText = seed.context?.label ?? ""
            }
            if let seedDate = seed.context?.date {
                date = seedDate
            }
        }
        parse()
        focused = true
    }

    private func parse() {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            hasParsed = false
            draft = SmartEntryDraft()
            draft.subjectID = context?.subjectID
            draft.lessonID = context?.lessonID
            draft.lessonContextText = context?.label ?? ""
            includeDate = false
            return
        }
        var parsed = SmartEntryParser.parse(input, store: store, context: context)
        if let context, parsed.subjectID == nil {
            parsed.subjectID = context.subjectID
            parsed.subjectName = context.subjectName
            parsed.usedLessonContext = true
            parsed.lessonID = context.lessonID
            parsed.lessonContextText = context.label
        }
        draft = parsed
        includeDate = parsed.date != nil
        if let parsedDate = parsed.date { date = parsedDate }
        hasParsed = true
    }

    private func save() {
        guard draft.canSave,
              let result = SmartEntryCommitter.save(draft, in: store) else { return }
        NotificationCenterService.shared.reschedule(store: store)
        store.saveImmediately()

        if result.isDuplicate {
            app.showToast("Bereits vorhanden", symbol: "checkmark.circle")
        } else {
            app.showToast("\(draft.kind.title) angelegt", symbol: draft.kind.symbol)
        }
        openTarget(result)
        input = ""
        hasParsed = false
        dismiss()
    }

    private func openTarget(_ result: SmartEntryResult) {
        switch result.kind {
        case .exam:
            app.selectedExamID = result.id
            app.section = .exams
        case .homework:
            app.selectedTaskID = result.id
            app.section = .homework
        case .task:
            app.selectedTaskID = result.id
            app.section = .tasks
        case .studyTask:
            app.section = .studyPlanner
        case .reminder:
            app.selectedCalendarDate = draft.date ?? Date()
            app.section = .calendar
        default:
            app.notesSubjectFilter = draft.subjectID
            app.selectedNoteID = result.id
            app.section = .notes
        }
    }
}

private extension String {
    var nonEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
