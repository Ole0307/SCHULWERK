import SwiftUI

/// Dashboard-Widget für WebUntis: nächste Stunde, heutige Vertretungen,
/// Synchronisationsstatus. Nutzt das bestehende Designsystem.
struct DashboardWebUntisWidget: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app
    @Environment(WebUntisCoordinator.self) private var webUntis

    private var state: WebUntisState { webUntis.state }

    private var todayChanges: [WebUntisChange] {
        store.webUntisChanges(on: Date())
    }

    private var upcomingChange: WebUntisChange? {
        store.webUntisUpcomingChanges.first { !DateKit.isSameDay($0.date, Date()) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.xs) {
            if !webUntis.isConnected {
                notConnected
            } else {
                nextLessonRow
                Divider().opacity(0.35)
                changesSection
                footer
            }
        }
    }

    // MARK: - Verbindung

    private var notConnected: some View {
        VStack(alignment: .leading, spacing: SWSpacing.xs) {
            HStack(spacing: SWSpacing.xs) {
                Image(systemName: "link.badge.plus")
                    .font(.system(size: 12))
                    .foregroundStyle(.indigo)
                Text("Noch nicht verbunden")
                    .font(SWFont.bodyStrong)
                Spacer()
                Button("Verbinden") { openIntegrationSettings() }
                    .buttonStyle(.link)
                    .font(SWFont.caption)
            }
            Text("Stundenplan und Vertretungen automatisch mit WebUntis abgleichen.")
                .font(SWFont.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 4)
    }

    // MARK: - Nächste Stunde

    /// Bevorzugt die nächste WebUntis-Stunde, fällt sonst auf den regulären
    /// Stundenplan zurück (rein lokal, ohne erfundene Daten).
    private var nextLesson: (lesson: Lesson, date: Date)? {
        store.webUntisNextLesson() ?? store.nextLesson()
    }

    @ViewBuilder
    private var nextLessonRow: some View {
        if let next = nextLesson {
            HStack(spacing: SWSpacing.xs) {
                VStack(spacing: 0) {
                    Text(DateKit.time(next.lesson.startMinutes))
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                    Text(DateKit.time(next.lesson.endMinutes))
                        .font(.system(size: 9, design: .rounded))
                        .foregroundStyle(.tertiary)
                }
                .frame(width: 42)

                RoundedRectangle(cornerRadius: 2)
                    .fill(store.subjectColor(next.lesson.subjectID))
                    .frame(width: 3, height: 30)

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        Text(store.subjectName(next.lesson.subjectID))
                            .font(SWFont.bodyStrong)
                            .lineLimit(1)
                        if next.lesson.kind == .substitution {
                            SWBadge(text: "Vertretung", tint: .orange, symbol: "arrow.triangle.swap")
                        }
                    }
                    Text(nextLessonSubtitle(next.lesson, date: next.date))
                        .font(SWFont.tiny)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                if let room = next.lesson.room.isEmpty ? nil : next.lesson.room {
                    SWBadge(text: room, tint: .secondary, symbol: "door.left.hand.open")
                }
            }
            .padding(.vertical, 2)
        } else if let lastSync = state.lastSuccessfulSyncAt {
            HStack(spacing: SWSpacing.xs) {
                Image(systemName: "cup.and.saucer.fill")
                    .foregroundStyle(.orange)
                Text("Keine weiteren WebUntis-Stunden in den nächsten drei Wochen.")
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.vertical, 3)
            .help("Zuletzt synchronisiert: \(DateKit.format(lastSync, choice: .ddMMyyyy, withTime: true))")
        } else {
            HStack(spacing: SWSpacing.xs) {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .foregroundStyle(.indigo)
                Text("Noch keine Daten synchronisiert.")
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Synchronisieren") { sync() }
                    .buttonStyle(.link)
                    .font(SWFont.caption)
                    .disabled(webUntis.isSyncing)
            }
            .padding(.vertical, 3)
        }
    }

    private func nextLessonSubtitle(_ lesson: Lesson, date: Date) -> String {
        var parts: [String] = []
        if !DateKit.isToday(date) { parts.append(DateKit.relativeLabel(date, choice: store.data.settings.dateFormat)) }
        if let teacher = store.teacher(lesson.teacherID) { parts.append(teacher.name) }
        if !lesson.studentGroup.isEmpty { parts.append(lesson.studentGroup) }
        if lesson.kind == .cancelled { parts.append("entfällt") }
        return parts.isEmpty ? "WebUntis" : parts.joined(separator: " · ")
    }

    // MARK: - Vertretungen

    @ViewBuilder
    private var changesSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Text("Heute")
                    .font(SWFont.tiny.weight(.semibold))
                    .foregroundStyle(.secondary)
                if !todayChanges.isEmpty {
                    Text("\(todayChanges.count)")
                        .font(SWFont.tiny)
                        .foregroundStyle(.tertiary)
                }
                Spacer()
                if webUntis.isSyncing {
                    ProgressView()
                        .controlSize(.mini)
                } else if let error = state.lastError {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(.red)
                        .help(error)
                }
            }

            if todayChanges.isEmpty {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(.green)
                    Text("Keine Änderungen für heute.")
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                if let upcomingChange {
                    WebUntisChangeLine(change: upcomingChange, compact: true)
                        .padding(.top, 1)
                        .help("Nächste gemeldete Änderung")
                }
            } else {
                ForEach(todayChanges.prefix(3)) { change in
                    WebUntisChangeLine(change: change, compact: true)
                    if change.id != todayChanges.prefix(3).last?.id {
                        Divider().opacity(0.25)
                    }
                }
                if todayChanges.count > 3 {
                    Button("Alle \(todayChanges.count) Änderungen") { app.section = .substitutions }
                        .buttonStyle(.link)
                        .font(SWFont.tiny)
                }
            }

            if let error = state.lastError, !webUntis.isSyncing {
                Text(error)
                    .font(SWFont.tiny)
                    .foregroundStyle(.red)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Fußzeile

    private var footer: some View {
        HStack(spacing: SWSpacing.xs) {
            Image(systemName: "clock.arrow.circlepath")
                .font(.system(size: 9))
                .foregroundStyle(.tertiary)
            Text(lastSyncLabel)
                .font(SWFont.tiny)
                .foregroundStyle(.tertiary)
            Spacer()
            if state.autoSyncEnabled, let next = state.nextSyncAt {
                Text("nächste \(DateKit.time(DateKit.minutesOfDay(next)))")
                    .font(SWFont.tiny)
                    .foregroundStyle(.quaternary)
            }
            Button {
                sync()
            } label: {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.system(size: 10, weight: .semibold))
            }
            .buttonStyle(.borderless)
            .help("Jetzt synchronisieren")
            .disabled(webUntis.isSyncing || !webUntis.hasStoredPassword)

            Button {
                app.section = .substitutions
            } label: {
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 9, weight: .semibold))
            }
            .buttonStyle(.borderless)
            .help("Vertretungsübersicht öffnen")
        }
        .padding(.top, 1)
    }

    private var lastSyncLabel: String {
        guard let date = state.lastSuccessfulSyncAt else { return "Noch nicht synchronisiert" }
        if DateKit.isToday(date) {
            let minutes = max(0, Int(Date().timeIntervalSince(date) / 60))
            if minutes < 1 { return "Gerade synchronisiert" }
            if minutes < 60 { return "Vor \(minutes) Min. synchronisiert" }
            return "Heute, \(DateKit.time(DateKit.minutesOfDay(date)))"
        }
        return "Synchronisiert \(DateKit.format(date, choice: store.data.settings.dateFormat)), \(DateKit.time(DateKit.minutesOfDay(date)))"
    }

    private func sync() {
        Task {
            let success = await webUntis.syncNow(manual: true)
            if success {
                app.showToast("WebUntis synchronisiert", symbol: "arrow.triangle.2.circlepath")
            }
        }
    }

    private func openIntegrationSettings() {
        app.settingsTarget = .integrations
        app.section = .settings
    }
}
