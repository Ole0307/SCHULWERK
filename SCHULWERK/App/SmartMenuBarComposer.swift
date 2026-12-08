import SwiftUI

/// Kompakte intelligente Eingabe im Menüleisten-Popup. Nutzt denselben Parser
/// wie die globale Schnellaufnahme, zeigt die erkannte Absicht und erlaubt
/// Korrekturen vor dem Speichern. Das Feld ist dauerhaft sichtbar; die
/// Schnellaktionen setzen nur den passenden Einstieg.
struct SmartMenuBarComposer: View {
    @Environment(SchoolStore.self) private var store
    @Binding var draft: SmartEntryDraft
    let context: SmartEntryContext?
    var onSave: () -> Void
    var onCancel: () -> Void

    @State private var preferredKind: SmartEntryKind = .note
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let context {
                contextCard(context)
            }

            TextField("Was möchtest du festhalten?", text: $draft.rawInput, axis: .vertical)
                .textFieldStyle(.plain)
                .font(SWFont.caption)
                .lineLimit(2...5)
                .padding(7)
                .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous)
                        .strokeBorder(Color.swStroke)
                )
                .focused($focused)
                .onChange(of: draft.rawInput) { _, _ in parse() }
                .onSubmit(onSave)

            recognizedRow

            HStack(spacing: 5) {
                Picker("Typ", selection: kindBinding) {
                    ForEach(SmartEntryKind.allCases) { kind in
                        Text(kind.title).tag(kind)
                    }
                }
                .labelsHidden()
                .frame(width: 132)

                Picker("Fach", selection: subjectBinding) {
                    Text("Kein Fach").tag(UUID?.none)
                    ForEach(store.sortedSubjects) { subject in
                        Text(subject.name).tag(UUID?.some(subject.id))
                    }
                }
                .labelsHidden()
                .frame(maxWidth: .infinity)
            }

            HStack(spacing: 6) {
                Toggle("Datum", isOn: dateToggleBinding)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 10))
                if draft.date != nil {
                    DatePicker("", selection: dateBinding, displayedComponents: .date)
                        .labelsHidden()
                        .datePickerStyle(.compact)
                        .controlSize(.small)
                }
                Spacer(minLength: 0)
                if draft.kind == .exam {
                    Picker("Art", selection: examKindBinding) {
                        ForEach(ExamKind.allCases) { kind in
                            Text(kind.title).tag(kind)
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(width: 110)
                }
            }

            if !draft.alternatives.isEmpty {
                HStack(spacing: 4) {
                    Text("Auch möglich:")
                        .font(.system(size: 9))
                        .foregroundStyle(.tertiary)
                    ForEach(draft.alternatives) { alternative in
                        Button(alternative.title) {
                            apply(alternative)
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 9, weight: .medium))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.swSurface, in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.swStroke))
                    }
                    Spacer(minLength: 0)
                }
            }

            if let message = draft.validationMessage, !draft.rawInput.isEmpty {
                Text(message)
                    .font(.system(size: 9))
                    .foregroundStyle(.orange)
            }

            HStack(spacing: 6) {
                Spacer(minLength: 0)
                Button("Abbrechen", action: onCancel)
                    .buttonStyle(.link)
                    .font(SWFont.tiny)
                Button("Anlegen", action: onSave)
                    .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
                    .disabled(!draft.canSave)
            }
        }
        .padding(8)
        .background(Color.swInset, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
        .onAppear {
            preferredKind = draft.kind
            preparePristineDraft()
            focused = true
            if !draft.rawInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                parse()
            }
        }
        .onChange(of: draft.kind) { _, newValue in
            preferredKind = newValue
        }
    }

    // MARK: Erkanntes

    private var recognizedRow: some View {
        HStack(spacing: 4) {
            Text("ERKANNT")
                .font(.system(size: 8, weight: .bold))
                .tracking(0.5)
                .foregroundStyle(.tertiary)
            chip(draft.kind.title, symbol: draft.kind.symbol)
            if let subjectID = draft.subjectID {
                chip(store.subjectName(subjectID), symbol: "book.closed")
            }
            if let date = draft.date {
                chip(DateKit.format(date, choice: .ddMMyyyy), symbol: "calendar")
            }
            Spacer(minLength: 0)
            Text(statusLabel)
                .font(.system(size: 8, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .lineLimit(1)
    }

    private var statusLabel: String {
        switch draft.kind {
        case .exam: return "Geplant"
        case .note, .transcript, .lessonContent, .examPreparation: return "Dokumentiert"
        default: return draft.date == nil ? "Ohne Termin" : "Offen"
        }
    }

    private func chip(_ text: String, symbol: String) -> some View {
        HStack(spacing: 2) {
            Image(systemName: symbol)
                .font(.system(size: 7, weight: .bold))
            Text(text)
                .lineLimit(1)
        }
        .font(.system(size: 8, weight: .medium))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 4)
        .padding(.vertical, 1.5)
        .background(Color.swSurface, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.swStroke, lineWidth: 0.8))
    }

    // MARK: Erkennung

    /// Ein leerer Composer übernimmt Datum und Fach der laufenden Stunde,
    /// sofern vorhanden. Außerhalb des Unterrichts bleibt alles leer.
    private func preparePristineDraft() {
        let isPristine = draft.rawInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && draft.title.isEmpty
            && draft.details.isEmpty
            && draft.subjectID == nil
            && draft.date == nil
        guard isPristine else { return }

        draft.kind = .note
        draft.noteCategory = .note
        if let context {
            draft.subjectID = context.subjectID
            draft.subjectName = context.subjectName
            draft.date = DateKit.startOfDay(context.date)
            draft.lessonID = context.lessonID
            draft.lessonContextText = context.label
        }
    }

    private func parse() {
        let trimmed = draft.rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            draft.title = ""
            draft.details = ""
            draft.alternatives = []
            return
        }
        var parsed = SmartEntryParser.parse(draft.rawInput, store: store, context: context)
        if parsed.reason.hasPrefix("Keine eindeutigen") {
            // Der im Menü gewählte Einstieg (z. B. „Unterrichtsinhalt“) bleibt
            // erhalten, wenn der Text keine eigene Kategorie verrät.
            parsed.kind = preferredKind
            parsed.noteCategory = preferredKind.noteCategory ?? .note
        }
        parsed.rawInput = draft.rawInput
        draft = parsed
    }

    private func apply(_ kind: SmartEntryKind) {
        preferredKind = kind
        draft.kind = kind
        draft.noteCategory = kind.noteCategory ?? .note
        draft.alternatives = []
    }

    // MARK: Bindungen

    private var kindBinding: Binding<SmartEntryKind> {
        Binding(
            get: { draft.kind },
            set: { apply($0) }
        )
    }

    private var subjectBinding: Binding<UUID?> {
        Binding(
            get: { draft.subjectID },
            set: { newValue in
                draft.subjectID = newValue
                draft.subjectName = newValue.map { store.subjectName($0) } ?? ""
                if newValue != context?.subjectID {
                    draft.lessonID = nil
                    draft.lessonContextText = ""
                }
            }
        )
    }

    private var dateToggleBinding: Binding<Bool> {
        Binding(
            get: { draft.date != nil },
            set: { newValue in
                if newValue {
                    draft.date = DateKit.startOfDay(draft.date ?? Date())
                } else {
                    draft.date = nil
                }
            }
        )
    }

    private var dateBinding: Binding<Date> {
        Binding(
            get: { draft.date ?? Date() },
            set: { draft.date = $0 }
        )
    }

    private var examKindBinding: Binding<ExamKind> {
        Binding(
            get: { draft.examKind },
            set: { draft.examKind = $0 }
        )
    }

    private func contextCard(_ context: SmartEntryContext) -> some View {
        HStack(spacing: 5) {
            Image(systemName: "play.circle.fill")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(store.accentColor)
            VStack(alignment: .leading, spacing: 1) {
                Text(context.subjectName)
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
                Text(context.label)
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 2)
        }
        .padding(6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(store.accentColor.opacity(0.07), in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
    }
}

extension NoteCategory {
    /// Brücke zwischen dem bestehenden Notiz-Kategorie-Modell und der
    /// intelligenten Eingabe.
    var smartKind: SmartEntryKind {
        switch self {
        case .transcript: return .transcript
        case .content: return .lessonContent
        case .examPreparation: return .examPreparation
        default: return .note
        }
    }
}
