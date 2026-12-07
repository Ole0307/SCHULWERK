import SwiftUI

enum SubstitutionScope: String, CaseIterable, Identifiable {
    case today
    case tomorrow
    case week
    case all

    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: return "Heute"
        case .tomorrow: return "Morgen"
        case .week: return "Diese Woche"
        case .all: return "Alle"
        }
    }

    func contains(_ date: Date) -> Bool {
        let today = DateKit.startOfDay(Date())
        switch self {
        case .today:
            return DateKit.isSameDay(date, today)
        case .tomorrow:
            return DateKit.isSameDay(date, DateKit.adding(days: 1, to: today))
        case .week:
            let end = DateKit.adding(days: 6, to: today)
            return date >= today && date <= end
        case .all:
            let start = DateKit.adding(days: -14, to: today)
            return date >= start
        }
    }
}

struct SubstitutionsView: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app
    @Environment(WebUntisCoordinator.self) private var webUntis

    @State private var scope: SubstitutionScope = .week
    @State private var kindFilter: WebUntisChangeKind?

    private var state: WebUntisState { webUntis.state }

    private var filteredChanges: [WebUntisChange] {
        state.changes
            .filter { scope.contains($0.date) }
            .filter { kindFilter == nil || $0.kind == kindFilter }
            .sorted { ($0.date, $0.startMinutes, $0.kind.priority) < ($1.date, $1.startMinutes, $1.kind.priority) }
    }

    private var groupedChanges: [(day: Date, items: [WebUntisChange])] {
        let grouped = Dictionary(grouping: filteredChanges) { DateKit.startOfDay($0.date) }
        return grouped.keys.sorted().map { ($0, grouped[$0] ?? []) }
    }

    private var availableKinds: [WebUntisChangeKind] {
        let kinds = Set(state.changes.filter { scope.contains($0.date) }.map(\.kind))
        return WebUntisChangeKind.allCases.filter { kinds.contains($0) }
    }

    var body: some View {
        SWPage(
            title: "Vertretungen",
            subtitle: subtitle,
            symbol: "arrow.triangle.swap",
            tint: .pink
        ) {
            statusBar

            if !webUntis.isConnected && state.changes.isEmpty {
                SWCard {
                    SWEmptyState(
                        symbol: "link.badge.plus",
                        title: "WebUntis ist nicht verbunden",
                        message: "Verbinde dein WebUntis-Konto, um Stundenplan und Vertretungen automatisch zu synchronisieren.",
                        actionTitle: "Integration einrichten",
                        action: openIntegrationSettings
                    )
                }
            } else if state.changes.isEmpty {
                SWCard {
                    SWEmptyState(
                        symbol: state.lastSuccessfulSyncAt == nil ? "arrow.triangle.2.circlepath" : "checkmark.seal",
                        title: state.lastSuccessfulSyncAt == nil ? "Noch keine Vertretungen geladen" : "Keine Vertretungen",
                        message: state.lastSuccessfulSyncAt == nil
                            ? "Starte die erste Synchronisation, um den aktuellen Vertretungsplan zu laden."
                            : emptyMessage,
                        actionTitle: "Jetzt synchronisieren",
                        action: sync
                    )
                }
            } else {
                if !webUntis.isConnected {
                    SettingsExplanation(
                        symbol: "wifi.slash",
                        text: "Offline-Ansicht: Die Verbindung ist getrennt. Angezeigt wird der zuletzt synchronisierte Stand (\(state.lastSuccessfulSyncAt.map { syncStamp($0) } ?? "unbekannt")). Neue Änderungen werden erst nach dem erneuten Verbinden geladen.",
                        tint: .orange
                    )
                }

                filterBar

                if groupedChanges.isEmpty {
                    SWCard {
                        SWEmptyState(
                            symbol: "line.3.horizontal.decrease.circle",
                            title: "Keine Treffer",
                            message: "Für die gewählte Auswahl liegen keine Vertretungen vor.",
                            actionTitle: "Filter zurücksetzen",
                            action: {
                                scope = .week
                                kindFilter = nil
                            }
                        )
                    }
                } else {
                    ForEach(groupedChanges, id: \.day) { group in
                        dayGroup(group.day, changes: group.items)
                    }
                }

                if let permissionNote = state.permissionNote {
                    SettingsExplanation(symbol: "info.circle.fill", text: permissionNote, tint: .orange)
                }

                SettingsExplanation(
                    symbol: "clock.arrow.circlepath",
                    text: "Änderungen werden bei jeder Synchronisation mit WebUntis abgeglichen. „Neu“ markiert Einträge, die seit der letzten Synchronisation hinzugekommen sind. Manuelle Stunden in SCHULWERK bleiben unverändert.",
                    tint: .secondary
                )
            }
        }
        .onChange(of: state.changes.count) { _, _ in
            if let kind = kindFilter, !availableKinds.contains(kind) {
                kindFilter = nil
            }
        }
    }

    // MARK: - Kopf

    private var subtitle: String {
        if !webUntis.isConnected {
            if let date = state.lastSuccessfulSyncAt {
                return "Offline · letzter Stand \(syncStamp(date))"
            }
            return "WebUntis-Verbindung erforderlich"
        }
        if webUntis.isSyncing { return "Synchronisiert mit WebUntis …" }
        if let date = state.lastSuccessfulSyncAt {
            return "Stand \(syncStamp(date)) · Quelle: \(state.changesSource.title)"
        }
        return "Noch nicht synchronisiert"
    }

    private var statusBar: some View {
        HStack(spacing: SWSpacing.sm) {
            HStack(spacing: 5) {
                Circle()
                    .fill(webUntis.isConnected ? (state.status == .failed ? Color.red : Color.green) : Color.secondary)
                    .frame(width: 6, height: 6)
                Text(webUntis.isConnected ? state.schoolDisplayName.isEmpty ? state.school : state.schoolDisplayName : "Nicht verbunden")
                    .font(SWFont.caption)
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.swSurface, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.swStroke))

            if let summary = state.lastSummary {
                SWBadge(text: "\(summary.newChanges) neu", tint: summary.newChanges > 0 ? .pink : .secondary, symbol: "sparkles")
                Text("\(summary.changesFound) Änderungen · \(summary.lessonsImported) Stunden")
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if let next = state.nextSyncAt, state.autoSyncEnabled {
                Text("Nächste Synchronisation \(syncStamp(next))")
                    .font(SWFont.tiny)
                    .foregroundStyle(.tertiary)
            }

            Button {
                sync()
            } label: {
                Label(webUntis.isSyncing ? "Synchronisiert …" : "Synchronisieren", systemImage: "arrow.triangle.2.circlepath")
            }
            .buttonStyle(SWSecondaryButtonStyle())
            .disabled(webUntis.isSyncing || !webUntis.isConnected || !webUntis.hasStoredPassword)

            Button {
                openIntegrationSettings()
            } label: {
                Label("Einstellungen", systemImage: "gearshape")
            }
            .buttonStyle(SWSecondaryButtonStyle())
        }
        .padding(SWSpacing.sm)
        .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.md, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: SWRadius.md, style: .continuous).strokeBorder(Color.swStroke))
    }

    private var filterBar: some View {
        HStack(spacing: SWSpacing.xs) {
            Picker("Zeitraum", selection: $scope) {
                ForEach(SubstitutionScope.allCases) { item in
                    Text(item.title).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 290)

            if !availableKinds.isEmpty {
                Menu {
                    Button("Alle Arten") { kindFilter = nil }
                    Divider()
                    ForEach(availableKinds) { kind in
                        Button {
                            kindFilter = kind
                        } label: {
                            Label(kind.title, systemImage: kind.symbol)
                        }
                    }
                } label: {
                    Label(kindFilter?.title ?? "Alle Arten", systemImage: "line.3.horizontal.decrease.circle")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }

            Spacer()

            Text("\(filteredChanges.count) \(filteredChanges.count == 1 ? "Eintrag" : "Einträge")")
                .font(SWFont.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func dayGroup(_ day: Date, changes: [WebUntisChange]) -> some View {
        VStack(alignment: .leading, spacing: SWSpacing.xs) {
            HStack(spacing: SWSpacing.xs) {
                Text(dayTitle(day))
                    .font(SWFont.sectionTitle)
                Text(DateKit.format(day, choice: store.data.settings.dateFormat))
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)
                if DateKit.isToday(day) {
                    SWBadge(text: "Heute", tint: .pink, filled: true)
                }
                Spacer()
                Text("\(changes.count)")
                    .font(SWFont.tiny)
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 2)

            VStack(spacing: 0) {
                ForEach(changes) { change in
                    changeRow(change)
                    if change.id != changes.last?.id {
                        Divider().padding(.leading, 42)
                    }
                }
            }
            .background(Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.md, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: SWRadius.md, style: .continuous).strokeBorder(Color.swStroke))
        }
    }

    private func changeRow(_ change: WebUntisChange) -> some View {
        HStack(alignment: .top, spacing: SWSpacing.sm) {
            RoundedRectangle(cornerRadius: 2)
                .fill(change.kind.tint)
                .frame(width: 3, height: 42)
                .padding(.leading, SWSpacing.md)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: SWSpacing.xs) {
                    Label(change.kind.title, systemImage: change.kind.symbol)
                        .font(SWFont.caption)
                        .foregroundStyle(change.kind.tint)
                    if change.isNew {
                        SWBadge(text: "Neu", tint: .pink, filled: true)
                    }
                    if change.source == .timetable {
                        SWBadge(text: "aus Stundenplan", tint: .secondary)
                    }
                    Spacer()
                    Text(change.timeRange)
                        .font(SWFont.monoSmall)
                        .foregroundStyle(.secondary)
                }

                Text(change.headline)
                    .font(SWFont.bodyStrong)
                    .lineLimit(2)

                let detail = change.detail
                if !detail.isEmpty {
                    Text(detail)
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                }

                HStack(spacing: SWSpacing.sm) {
                    if !change.className.isEmpty {
                        Label(change.className, systemImage: "person.3.fill")
                    }
                    if let reschedule = change.rescheduleLabel {
                        Label("Neu: \(reschedule)", systemImage: "calendar.badge.clock")
                    }
                    Label("Erkannt \(syncStamp(change.firstSeenAt))", systemImage: "eye")
                }
                .font(SWFont.tiny)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
            }
            .padding(.trailing, SWSpacing.md)
        }
        .padding(.vertical, 9)
    }

    // MARK: - Hilfen

    private var emptyMessage: String {
        if state.changesSource == .timetable {
            return "Der offizielle Vertretungsplan ist für dieses Konto nicht freigegeben. Ausfälle und Vertretungstexte werden aus dem Stundenplan übernommen – dort ist aktuell nichts gemeldet."
        }
        return "WebUntis meldet für den gewählten Zeitraum keine Ausfälle, Vertretungen oder Raumänderungen."
    }

    private func dayTitle(_ day: Date) -> String {
        if DateKit.isToday(day) { return "Heute" }
        if DateKit.isSameDay(day, DateKit.adding(days: 1, to: Date())) { return "Morgen" }
        return DateKit.weekdayName(DateKit.weekdayNumber(day))
    }

    private func syncStamp(_ date: Date) -> String {
        if DateKit.isToday(date) {
            return "heute, \(DateKit.time(DateKit.minutesOfDay(date)))"
        }
        if DateKit.isSameDay(date, DateKit.adding(days: 1, to: Date())) {
            return "morgen, \(DateKit.time(DateKit.minutesOfDay(date)))"
        }
        return "\(DateKit.format(date, choice: store.data.settings.dateFormat)), \(DateKit.time(DateKit.minutesOfDay(date)))"
    }

    private func sync() {
        Task {
            let success = await webUntis.syncNow(manual: true)
            if success {
                app.showToast("Vertretungen aktualisiert", symbol: "arrow.triangle.2.circlepath")
            } else if webUntis.lastActionFailed {
                app.showToast("Synchronisation fehlgeschlagen", symbol: "exclamationmark.triangle.fill")
            }
        }
    }

    private func openIntegrationSettings() {
        app.settingsTarget = .integrations
        app.section = .settings
    }
}
