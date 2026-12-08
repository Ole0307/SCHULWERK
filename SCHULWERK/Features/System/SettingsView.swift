import SwiftUI
import AppKit
import UserNotifications

// MARK: - Aufbau

enum SettingsSection: String, CaseIterable, Identifiable, Hashable {
    case general, appearance, dashboard, notifications, formats, school, integrations, backup, data, about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: return "Allgemein"
        case .appearance: return "Darstellung"
        case .dashboard: return "Dashboard"
        case .notifications: return "Benachrichtigungen"
        case .formats: return "Formate & Noten"
        case .school: return "Schule & Ausbildung"
        case .integrations: return "Integrationen"
        case .backup: return "Sicherung"
        case .data: return "Daten"
        case .about: return "Über SCHULWERK"
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape.2.fill"
        case .appearance: return "paintbrush.fill"
        case .dashboard: return "square.grid.2x2.fill"
        case .notifications: return "bell.badge.fill"
        case .formats: return "slider.horizontal.3"
        case .school: return "building.columns.fill"
        case .integrations: return "puzzlepiece.extension.fill"
        case .backup: return "externaldrive.fill"
        case .data: return "arrow.up.arrow.down.square.fill"
        case .about: return "info.circle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .general: return .blue
        case .appearance: return .purple
        case .dashboard: return .blue
        case .notifications: return .orange
        case .formats: return .teal
        case .school: return .indigo
        case .integrations: return .cyan
        case .backup: return .green
        case .data: return .red
        case .about: return .secondary
        }
    }
}

extension SettingsSection {
    /// Erlaubt automatisierte Screenshots eines bestimmten Bereichs.
    static var initial: SettingsSection {
#if DEBUG
        if let raw = ProcessInfo.processInfo.environment["SCHULWERK_SETTINGS_SECTION"],
           let section = SettingsSection(rawValue: raw) {
            return section
        }
#endif
        return .appearance
    }
}

struct SettingsView: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app
    @Environment(WebUntisCoordinator.self) private var webUntis
    @State private var section: SettingsSection = SettingsSection.initial

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().opacity(0.6)
            HStack(spacing: 0) {
                sectionList
                    .frame(width: 220)
                    .background(Color.swCanvas)
                Divider().opacity(0.4)
                ScrollView {
                    VStack(alignment: .leading, spacing: SWSpacing.lg) {
                        detail
                    }
                    .padding(.horizontal, 30)
                    .padding(.vertical, SWSpacing.lg)
                    .frame(maxWidth: 760, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .center)
                }
                .background(Color.swCanvas)
            }
        }
        .background(Color.swCanvas)
        .frame(minWidth: 860, minHeight: 580)
        .tint(store.accentColor)
        .onAppear {
            webUntis.refreshStoredPasswordState()
            if let target = app.settingsTarget {
                section = target
                app.settingsTarget = nil
            }
        }
        .onChange(of: app.settingsTarget) { _, target in
            guard let target else { return }
            withAnimation(.easeInOut(duration: 0.16)) { section = target }
            app.settingsTarget = nil
        }
    }

    private var header: some View {
        HStack(spacing: SWSpacing.md) {
            ZStack {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(store.accentColor.opacity(0.12))
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(store.accentColor)
            }
            .frame(width: 38, height: 38)

            VStack(alignment: .leading, spacing: 2) {
                Text("Einstellungen")
                    .font(SWFont.pageTitle)
                Text("SCHULWERK an deinen Alltag anpassen")
                    .font(SWFont.secondary)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            HStack(spacing: 5) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(.green)
                Text("Automatisch gespeichert")
                    .font(SWFont.caption)
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(Color.swSurface, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.swStroke, lineWidth: 1))
        }
        .padding(.horizontal, SWSpacing.lg)
        .padding(.vertical, SWSpacing.md)
        .background(Color.swSurface)
    }

    private var sectionList: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(SettingsSection.allCases) { item in
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) { section = item }
                } label: {
                    HStack(spacing: SWSpacing.xs) {
                        Image(systemName: item.symbol)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(section == item ? item.tint : item.tint.opacity(0.75))
                            .frame(width: 17)
                        Text(item.title)
                            .font(.system(size: 12, weight: section == item ? .semibold : .regular))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        if section == item {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous)
                            .fill(section == item ? Color.swSurface : Color.clear)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous)
                            .strokeBorder(section == item ? Color.swStroke : Color.clear, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }
            Spacer()
            VStack(alignment: .leading, spacing: 3) {
                Text("SCHULWERK 1.1.0")
                    .font(SWFont.tiny)
                    .foregroundStyle(.tertiary)
                Text("Lokal · Offline · Privat")
                    .font(SWFont.tiny)
                    .foregroundStyle(.quaternary)
            }
            .padding(.horizontal, 9)
        }
        .padding(.horizontal, SWSpacing.sm)
        .padding(.vertical, SWSpacing.md)
    }

    @ViewBuilder
    private var detail: some View {
        switch section {
        case .general:
            SettingsGeneralSection()
        case .appearance:
            SettingsAppearanceSection()
        case .dashboard:
            SettingsDashboardSection()
        case .notifications:
            SettingsNotificationsSection()
        case .formats:
            SettingsFormatsSection()
        case .school:
            SettingsSchoolSection()
        case .integrations:
            SettingsIntegrationsSection()
        case .backup:
            SettingsBackupSection()
        case .data:
            SettingsDataSection()
        case .about:
            SettingsAboutSection()
        }
    }
}

// MARK: - Gemeinsame Bausteine

struct SettingsFieldRow<Content: View>: View {
    var title: String
    var note: String?
    @ViewBuilder var content: Content

    init(_ title: String, note: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.note = note
        self.content = content()
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: SWSpacing.md) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(SWFont.body)
                if let note {
                    Text(note)
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: SWSpacing.md)
            content
                .frame(maxWidth: 330, alignment: .trailing)
        }
        .padding(.vertical, 3)
    }
}

struct SettingsExplanation: View {
    var symbol: String
    var text: String
    var tint: Color = .secondary

    var body: some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(tint)
                .padding(.top, 1)
            Text(text)
                .font(SWFont.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(9)
        .background(Color.swInset, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
    }
}

// MARK: - Allgemein

private struct SettingsGeneralSection: View {
    @Environment(SchoolStore.self) private var store
    @State private var behavior = AppBehaviorController.shared

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.lg) {
            SWCard("App-Verhalten", symbol: "macwindow", tint: .blue) {
                VStack(alignment: .leading, spacing: SWSpacing.sm) {
                    SettingsFieldRow(
                        "Darstellung",
                        note: "Im Hintergrundmodus verschwindet das Dock-Symbol. Das Menüleistensymbol bleibt dauerhaft verfügbar."
                    ) {
                        Picker("Darstellung", selection: backgroundModeBinding) {
                            Text("Normal").tag(false)
                            Text("Hintergrund").tag(true)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 190)
                    }

                    Divider().opacity(0.5)

                    Toggle("Hauptfenster beim Schließen im Hintergrund behalten", isOn: keepInBackgroundBinding)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                    Toggle("Hintergrundsynchronisation aktiv", isOn: backgroundSyncBinding)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                    Toggle("Synchronisationsstatus in der Menüleiste anzeigen", isOn: showSyncStatusBinding)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                }
            }

            SWCard("Beim Anmelden", symbol: "power", tint: .green) {
                VStack(alignment: .leading, spacing: SWSpacing.sm) {
                    Toggle("SCHULWERK beim Anmelden starten", isOn: launchAtLoginBinding)
                        .toggleStyle(.switch)
                        .controlSize(.small)

                    HStack(spacing: 5) {
                        Image(systemName: launchAtLoginSymbol)
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(launchAtLoginSymbol == "checkmark.circle.fill" ? .green : .secondary)
                        Text(behavior.launchAtLoginStatusText)
                            .font(SWFont.caption)
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 0)
                        if behavior.launchAtLoginStatus == .requiresApproval {
                            Button("Systemeinstellungen öffnen") {
                                behavior.openLoginItemsSettings()
                            }
                            .buttonStyle(.link)
                            .font(SWFont.caption)
                        }
                    }

                    if let error = behavior.lastError {
                        Text(error)
                            .font(SWFont.caption)
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            SettingsExplanation(
                symbol: "info.circle",
                text: "Im Hintergrundmodus läuft SCHULWERK als ein einziger Prozess ohne Dock-Symbol weiter. Scheduler, WebUntis-Synchronisation, Erinnerungen und Unterrichtsereignisse sind nicht vom Hauptfenster abhängig. Beenden lässt sich die App jederzeit über das Menüleistensymbol."
            )
        }
        .onAppear { behavior.refreshLaunchAtLogin() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            behavior.refreshLaunchAtLogin()
        }
    }

    private var launchAtLoginSymbol: String {
        behavior.launchAtLoginStatus == .enabled ? "checkmark.circle.fill" : "circle"
    }

    private func update(_ mutate: (inout AppBehaviorSettings) -> Void) {
        var settings = store.effectiveAppBehavior
        mutate(&settings)
        store.data.settings.appBehavior = settings
    }

    private var backgroundModeBinding: Binding<Bool> {
        Binding(
            get: { store.effectiveAppBehavior.backgroundMode },
            set: { newValue in
                update { $0.backgroundMode = newValue }
                AppBehaviorController.shared.apply(store: store)
                AppRuntime.shared.applyBackgroundSyncPreference()
            }
        )
    }

    private var keepInBackgroundBinding: Binding<Bool> {
        Binding(
            get: { store.effectiveAppBehavior.keepInBackgroundOnClose },
            set: { newValue in update { $0.keepInBackgroundOnClose = newValue } }
        )
    }

    private var backgroundSyncBinding: Binding<Bool> {
        Binding(
            get: { store.effectiveAppBehavior.backgroundSyncEnabled },
            set: { newValue in
                update { $0.backgroundSyncEnabled = newValue }
                AppRuntime.shared.applyBackgroundSyncPreference()
            }
        )
    }

    private var showSyncStatusBinding: Binding<Bool> {
        Binding(
            get: { store.effectiveAppBehavior.showSyncStatus },
            set: { newValue in update { $0.showSyncStatus = newValue } }
        )
    }

    private var launchAtLoginBinding: Binding<Bool> {
        Binding(
            get: { behavior.launchAtLoginEnabled },
            set: { behavior.setLaunchAtLogin($0) }
        )
    }
}

// MARK: - Darstellung

private struct SettingsAppearanceSection: View {
    @Environment(SchoolStore.self) private var store

    var body: some View {
        @Bindable var store = store
        VStack(alignment: .leading, spacing: SWSpacing.lg) {
            SWCard("Erscheinungsbild", symbol: "circle.lefthalf.filled", tint: .purple) {
                VStack(alignment: .leading, spacing: SWSpacing.sm) {
                    Picker("Erscheinungsbild", selection: $store.data.settings.appearance) {
                        ForEach(AppearanceMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    Text("„System“ folgt automatisch dem Erscheinungsbild deines Macs.")
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                }
            }

            SWCard("Akzentfarbe", symbol: "paintpalette.fill", tint: .pink) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 58), spacing: SWSpacing.sm)], alignment: .leading, spacing: SWSpacing.sm) {
                    ForEach(AccentChoice.allCases) { choice in
                        Button {
                            store.data.settings.accent = choice
                        } label: {
                            VStack(spacing: 4) {
                                ZStack {
                                    Circle()
                                        .fill(accentColor(for: choice))
                                        .frame(width: 24, height: 24)
                                    if store.data.settings.accent == choice {
                                        Circle()
                                            .strokeBorder(Color.primary.opacity(0.7), lineWidth: 1.5)
                                            .frame(width: 31, height: 31)
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 9, weight: .bold))
                                            .foregroundStyle(.white)
                                    }
                                }
                                .frame(width: 32, height: 32)
                                Text(choice.title)
                                    .font(SWFont.tiny)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }
                            .frame(maxWidth: .infinity)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(choice.title)
                    }
                }
                Text("Die Akzentfarbe gilt für Auswahl, Buttons und Diagramme.")
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)
            }

            SWCard("Oberfläche", symbol: "macwindow", tint: .blue) {
                VStack(spacing: SWSpacing.sm) {
                    SettingsFieldRow("Liquid Glass", note: "Glaseffekte für schwebende Elemente (macOS 26).") {
                        Toggle("", isOn: $store.data.settings.usesLiquidGlass)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                    Divider().opacity(0.5)
                    SettingsFieldRow("Zähler in der Seitenleiste", note: "Zeigt offene Aufgaben und fällige Karten.") {
                        Toggle("", isOn: $store.data.settings.sidebarShowsBadges)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                    Divider().opacity(0.5)
                    SettingsFieldRow("Dock-Symbol mit Zähler", note: "Zeigt überfällige Aufgaben am Dock-Symbol.") {
                        Toggle("", isOn: $store.data.settings.showsDockBadge)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .onChange(of: store.data.settings.showsDockBadge) { _, _ in
                                DockBadge.update(store: store)
                            }
                    }
                }
            }

            SWCard("Vorschau", symbol: "eye.fill", tint: .teal) {
                SettingsAppearancePreview()
                Text("Die Vorschau verwendet die gewählte Akzentfarbe.")
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func accentColor(for choice: AccentChoice) -> Color {
        if let hex = choice.hex { return Color(hex: hex) }
        return Color(nsColor: .controlAccentColor)
    }
}

private struct SettingsAppearancePreview: View {
    @Environment(SchoolStore.self) private var store

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            content
        }
        .frame(height: 158)
        .clipShape(RoundedRectangle(cornerRadius: SWRadius.md, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: SWRadius.md, style: .continuous).strokeBorder(Color.swStroke))
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: "graduationcap.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(store.accentColor)
                Text("SCHULWERK")
                    .font(.system(size: 8, weight: .bold))
                    .tracking(0.6)
            }
            SettingsPreviewRow(title: "Dashboard", isActive: true)
            SettingsPreviewRow(title: "Stundenplan", isActive: false)
            SettingsPreviewRow(title: "Aufgaben", isActive: false)
            SettingsPreviewRow(title: "Noten", isActive: false)
            Spacer()
        }
        .padding(10)
        .frame(width: 120)
        .background(Color.swSurfaceAlt)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("Dashboard")
                .font(.system(size: 11, weight: .bold))
            HStack(spacing: 7) {
                tile
                tile
            }
            RoundedRectangle(cornerRadius: 4)
                .fill(Color.swSurfaceAlt)
                .frame(height: 34)
            Spacer()
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.swSurface)
    }

    private var tile: some View {
        VStack(alignment: .leading, spacing: 3) {
            RoundedRectangle(cornerRadius: 2)
                .fill(store.accentColor.opacity(0.7))
                .frame(width: 16, height: 4)
            RoundedRectangle(cornerRadius: 2)
                .fill(Color.secondary.opacity(0.25))
                .frame(width: 36, height: 4)
        }
        .padding(7)
        .frame(width: 62, alignment: .leading)
        .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: 5))
    }
}

private struct SettingsPreviewRow: View {
    let title: String
    let isActive: Bool
    @Environment(SchoolStore.self) private var store

    var body: some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 1.5)
                .fill(isActive ? store.accentColor : Color.secondary.opacity(0.35))
                .frame(width: 8, height: 8)
            Text(title)
                .font(.system(size: 8))
                .foregroundStyle(isActive ? Color.primary : Color.secondary)
            Spacer()
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 3)
        .background(isActive ? store.accentColor.opacity(0.1) : Color.clear, in: RoundedRectangle(cornerRadius: 3))
    }
}

// MARK: - Dashboard

private struct SettingsDashboardSection: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app

    private var orderedWidgets: [DashboardWidgetConfig] {
        store.data.settings.dashboard.widgets.sorted { $0.order < $1.order }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SWSpacing.lg) {
            SWCard("Dashboard-Widgets", symbol: "square.grid.2x2.fill", tint: .blue) {
                VStack(alignment: .leading, spacing: SWSpacing.sm) {
                    Text("Blende Widgets ein oder aus und lege ihre Reihenfolge fest. Die Reihenfolge bestimmt auch die Anordnung auf dem Dashboard.")
                        .font(SWFont.secondary)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    VStack(spacing: 0) {
                        ForEach(orderedWidgets) { config in
                            widgetRow(config)
                            if config.id != orderedWidgets.last?.id {
                                Divider().opacity(0.5).padding(.leading, 30)
                            }
                        }
                    }
                    .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.md, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: SWRadius.md, style: .continuous).strokeBorder(Color.swStroke))
                }
            }

            SWCard("Aktionen", symbol: "wand.and.stars", tint: .teal) {
                HStack(spacing: SWSpacing.xs) {
                    Button("Alle einblenden") {
                        store.update { data in
                            for index in data.settings.dashboard.widgets.indices {
                                data.settings.dashboard.widgets[index].isVisible = true
                            }
                        }
                        app.showToast("Alle Widgets eingeblendet")
                    }
                    .buttonStyle(SWSecondaryButtonStyle())

                    Button("Standard wiederherstellen") {
                        store.update { $0.settings.dashboard = DashboardConfig() }
                        app.showToast("Dashboard zurückgesetzt")
                    }
                    .buttonStyle(SWSecondaryButtonStyle())

                    Spacer()
                    Text("\(orderedWidgets.filter(\.isVisible).count) von \(orderedWidgets.count) sichtbar")
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                }
            }

            SettingsExplanation(
                symbol: "hand.draw.fill",
                text: "Widgets lassen sich zusätzlich direkt auf dem Dashboard über das Menü „Widgets“ ein- und ausblenden."
            )
        }
        .onAppear { normalizeWidgets() }
    }

    private func normalizeWidgets() {
        let existing = Set(store.data.settings.dashboard.widgets.map(\.id))
        guard existing.count != DashboardWidgetID.allCases.count else { return }
        store.update { data in
            var widgets = data.settings.dashboard.widgets
            for id in DashboardWidgetID.allCases where !existing.contains(id) {
                widgets.append(DashboardWidgetConfig(id: id, isVisible: true, order: widgets.count))
            }
            for index in widgets.indices {
                widgets[index].order = index
            }
            data.settings.dashboard.widgets = widgets
        }
    }

    private func widgetRow(_ config: DashboardWidgetConfig) -> some View {
        HStack(spacing: SWSpacing.xs) {
            Image(systemName: config.id.symbol)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(config.isVisible ? Color.blue : Color.secondary)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(config.id.title)
                    .font(SWFont.body)
                Text(config.isVisible ? "Sichtbar" : "Ausgeblendet")
                    .font(SWFont.tiny)
                    .foregroundStyle(.tertiary)
            }
            Spacer()
            Button {
                move(config.id, by: -1)
            } label: {
                Image(systemName: "chevron.up")
                    .font(.system(size: 9, weight: .bold))
            }
            .buttonStyle(.borderless)
            .disabled(orderedWidgets.first?.id == config.id)
            .help("Nach oben")

            Button {
                move(config.id, by: 1)
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .bold))
            }
            .buttonStyle(.borderless)
            .disabled(orderedWidgets.last?.id == config.id)
            .help("Nach unten")

            Toggle("", isOn: Binding(
                get: { config.isVisible },
                set: { newValue in
                    store.update { data in
                        if let index = data.settings.dashboard.widgets.firstIndex(where: { $0.id == config.id }) {
                            data.settings.dashboard.widgets[index].isVisible = newValue
                        }
                    }
                }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.small)
            .padding(.leading, 4)
        }
        .padding(.horizontal, SWSpacing.sm)
        .padding(.vertical, 7)
    }

    private func move(_ id: DashboardWidgetID, by direction: Int) {
        store.update { data in
            var ordered = data.settings.dashboard.widgets.sorted { $0.order < $1.order }
            guard let index = ordered.firstIndex(where: { $0.id == id }) else { return }
            let destination = index + direction
            guard ordered.indices.contains(destination) else { return }
            let item = ordered.remove(at: index)
            ordered.insert(item, at: destination)
            for position in ordered.indices {
                ordered[position].order = position
            }
            data.settings.dashboard.widgets = ordered
        }
    }
}

// MARK: - Benachrichtigungen

private struct SettingsNotificationsSection: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app

    private var service: NotificationCenterService { .shared }

    /// Der Unterrichtsassistent ist optional gespeichert, damit ältere
    /// Sicherungen weiterhin laden.
    private var lessonSettings: Binding<LessonNotificationSettings> {
        Binding(
            get: { store.effectiveLessonNotifications },
            set: { newValue in
                store.update { data in
                    data.settings.lessonNotifications = newValue
                }
            }
        )
    }

    var body: some View {
        @Bindable var store = store
        VStack(alignment: .leading, spacing: SWSpacing.lg) {
            SWCard("Systembenachrichtigungen", symbol: "bell.badge.fill", tint: .orange) {
                VStack(spacing: SWSpacing.sm) {
                    SettingsFieldRow("Benachrichtigungen", note: "Erinnerungen an Prüfungen, Aufgaben und Berufsschultage.") {
                        Toggle("", isOn: $store.data.settings.notificationsEnabled)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                    Divider().opacity(0.5)
                    SettingsFieldRow("Berechtigung", note: statusDetail) {
                        HStack(spacing: SWSpacing.xs) {
                            SWBadge(text: statusLabel, tint: statusTint, symbol: statusSymbol)
                            Button("Anfordern") {
                                Task {
                                    _ = await service.requestAuthorization()
                                    service.reschedule(store: store)
                                }
                            }
                            .buttonStyle(SWSecondaryButtonStyle())
                        }
                    }
                    Divider().opacity(0.5)
                    SettingsFieldRow("Test", note: "Sendet nach zwei Sekunden eine Testmitteilung.") {
                        Button("Test senden") {
                            Task {
                                await service.sendTestNotification()
                                service.refreshAuthorizationStatus()
                            }
                        }
                        .buttonStyle(SWSecondaryButtonStyle())
                    }
                    if service.pendingCount > 0 {
                        Divider().opacity(0.5)
                        SettingsFieldRow("Geplant", note: "Ausstehende Mitteilungen in macOS.") {
                            Text("\(service.pendingCount)")
                                .font(SWFont.number)
                        }
                    }
                }
            }

            SWCard("Erinnerungen", symbol: "clock.badge.fill", tint: .teal) {
                VStack(spacing: SWSpacing.sm) {
                    SettingsFieldRow("Am Abend vor der Berufsschule", note: "Mit Anzahl der Stunden am nächsten Schultag.") {
                        Toggle("", isOn: $store.data.settings.notifySchoolDayEvening)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                    Divider().opacity(0.5)
                    SettingsFieldRow("Prüfungen", note: "Erinnerung vor anstehenden Prüfungen.") {
                        Stepper("\(store.data.settings.notifyExamDaysBefore) Tage vorher",
                                value: $store.data.settings.notifyExamDaysBefore,
                                in: 0...14)
                            .frame(width: 180)
                    }
                    Divider().opacity(0.5)
                    SettingsFieldRow("Fällige Aufgaben", note: "Am Fälligkeitstag um 09:00 Uhr.") {
                        Toggle("", isOn: $store.data.settings.notifyTaskDue)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                    Divider().opacity(0.5)
                    SettingsFieldRow("Überfällige Aufgaben", note: "Am nächsten Morgen um 08:00 Uhr.") {
                        Toggle("", isOn: $store.data.settings.notifyOverdue)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                    Divider().opacity(0.5)
                    SettingsFieldRow("Uhrzeit", note: "Für Erinnerungen am Abend.") {
                        Picker("Uhrzeit", selection: $store.data.settings.notificationHour) {
                            ForEach(16...22, id: \.self) { hour in
                                Text(String(format: "%02d:00 Uhr", hour)).tag(hour)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 120)
                    }
                }
            }

            SWCard("Unterrichtsassistent", symbol: "sparkles", tint: .indigo) {
                VStack(spacing: SWSpacing.sm) {
                    SettingsFieldRow("Unterrichtspopups", note: "Kontextbezogene Einblendungen bei Unterrichtswechseln.") {
                        Toggle("", isOn: lessonSettings.enabled)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                    Divider().opacity(0.5)
                    SettingsFieldRow("Unterrichtsbeginn", note: "Fach, Raum, Lehrkraft und Zeit.") {
                        Toggle("", isOn: lessonSettings.showLessonStart)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                    Divider().opacity(0.5)
                    SettingsFieldRow("Unterrichtsende", note: "Mit Ausblick auf die nächste Stunde.") {
                        Toggle("", isOn: lessonSettings.showLessonEnd)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                    Divider().opacity(0.5)
                    SettingsFieldRow("Pausen", note: "Dauer der Pause und was danach kommt.") {
                        Toggle("", isOn: lessonSettings.showBreak)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                    Divider().opacity(0.5)
                    SettingsFieldRow("Vorschau nächste Stunde", note: "Zehn Minuten vorher, nur bei längeren Pausen.") {
                        Toggle("", isOn: lessonSettings.showNextLesson)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                    Divider().opacity(0.5)
                    SettingsFieldRow("Raumänderungen", note: "Alter und neuer Raum.") {
                        Toggle("", isOn: lessonSettings.showRoomChange)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                    Divider().opacity(0.5)
                    SettingsFieldRow("Vertretungen", note: "Wenn eine andere Lehrkraft unterrichtet.") {
                        Toggle("", isOn: lessonSettings.showTeacherChange)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                    Divider().opacity(0.5)
                    SettingsFieldRow("Ausfälle", note: "Ausgefallenes Fach und nächste echte Stunde.") {
                        Toggle("", isOn: lessonSettings.showCancellation)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                }
            }

            SWCard("Darstellung & Ruhezeiten", symbol: "rectangle.on.rectangle", tint: .purple) {
                VStack(spacing: SWSpacing.sm) {
                    SettingsFieldRow("Anzeigedauer", note: "Nach dieser Zeit verschwindet die Einblendung automatisch.") {
                        HStack(spacing: SWSpacing.xs) {
                            Slider(value: lessonSettings.hudDuration, in: 4...15, step: 1)
                                .frame(width: 160)
                            Text("\(Int(store.effectiveLessonNotifications.hudDuration)) s")
                                .font(SWFont.secondary)
                                .monospacedDigit()
                                .frame(width: 34, alignment: .trailing)
                        }
                    }
                    Divider().opacity(0.5)
                    SettingsFieldRow("Animationen", note: "Dezentes Ein- und Ausblenden.") {
                        Toggle("", isOn: lessonSettings.animationsEnabled)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                    Divider().opacity(0.5)
                    SettingsFieldRow("Im Hintergrund", note: "Native macOS-Mitteilung, wenn die App nicht aktiv ist.") {
                        Toggle("", isOn: lessonSettings.nativeNotificationsInBackground)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                    Divider().opacity(0.5)
                    SettingsFieldRow("Ruhezeiten", note: "In diesem Zeitraum keine Einblendungen.") {
                        HStack(spacing: SWSpacing.xs) {
                            Toggle("", isOn: lessonSettings.quietHoursEnabled)
                                .labelsHidden()
                                .toggleStyle(.switch)
                            Picker("Von", selection: lessonSettings.quietFromHour) {
                                ForEach(0...23, id: \.self) { hour in
                                    Text(String(format: "%02d:00", hour)).tag(hour)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 82)
                            Text("bis")
                                .font(SWFont.secondary)
                                .foregroundStyle(.secondary)
                            Picker("Bis", selection: lessonSettings.quietToHour) {
                                ForEach(0...23, id: \.self) { hour in
                                    Text(String(format: "%02d:00", hour)).tag(hour)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 82)
                        }
                    }
                    Divider().opacity(0.5)
                    SettingsFieldRow("Vorschau", note: "Zeigt die Einblendung sofort, ohne den Stundenplan zu verändern.") {
                        Button("Vorschau anzeigen") {
                            LessonHUDController.shared.showPreview(store: store, appState: app)
                        }
                        .buttonStyle(SWSecondaryButtonStyle())
                    }
                }
            }

            SettingsExplanation(
                symbol: "info.circle.fill",
                text: "Unterrichtspopups erscheinen als eigene SCHULWERK-Einblendung, solange die App aktiv ist. Läuft sie im Hintergrund oder ist der Mac gesperrt, wird – falls erlaubt – eine native Mitteilung zugestellt. Jedes Ereignis wird genau einmal angezeigt.",
                tint: .indigo
            )
        }
        .onChange(of: store.data.settings.notificationsEnabled) { _, _ in reschedule() }
        .onChange(of: store.data.settings.notifySchoolDayEvening) { _, _ in reschedule() }
        .onChange(of: store.data.settings.notifyExamDaysBefore) { _, _ in reschedule() }
        .onChange(of: store.data.settings.notifyTaskDue) { _, _ in reschedule() }
        .onChange(of: store.data.settings.notifyOverdue) { _, _ in reschedule() }
        .onChange(of: store.data.settings.notificationHour) { _, _ in reschedule() }
        .onAppear {
            service.refreshAuthorizationStatus()
            service.reschedule(store: store)
        }
    }

    private func reschedule() {
        service.reschedule(store: store)
    }

    private var statusLabel: String {
        switch service.authorizationStatus {
        case .authorized: return "Erlaubt"
        case .denied: return "Verweigert"
        case .notDetermined: return "Nicht angefragt"
        case .provisional: return "Vorläufig"
        case .ephemeral: return "Temporär"
        @unknown default: return "Unbekannt"
        }
    }

    private var statusDetail: String {
        switch service.authorizationStatus {
        case .denied: return "In den Systemeinstellungen unter „Mitteilungen“ freigeben."
        case .authorized: return "Mitteilungen dürfen angezeigt werden."
        case .notDetermined: return "Noch keine Freigabe erteilt."
        default: return "Aktueller Status der Mitteilungsfreigabe."
        }
    }

    private var statusTint: Color {
        switch service.authorizationStatus {
        case .authorized: return .green
        case .denied: return .red
        default: return .orange
        }
    }

    private var statusSymbol: String {
        switch service.authorizationStatus {
        case .authorized: return "checkmark"
        case .denied: return "xmark"
        default: return "questionmark"
        }
    }
}

// MARK: - Formate & Noten

private struct SettingsFormatsSection: View {
    @Environment(SchoolStore.self) private var store

    var body: some View {
        @Bindable var store = store
        VStack(alignment: .leading, spacing: SWSpacing.lg) {
            SWCard("Datum & Uhrzeit", symbol: "calendar", tint: .teal) {
                VStack(spacing: SWSpacing.sm) {
                    SettingsFieldRow("Wochenbeginn", note: "Gilt für Kalender und Stundenplan.") {
                        Picker("Wochenbeginn", selection: $store.data.settings.weekStartsOnMonday) {
                            Text("Montag").tag(true)
                            Text("Sonntag").tag(false)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 200)
                    }
                    Divider().opacity(0.5)
                    SettingsFieldRow("Uhrzeit", note: "Beispiel: \(DateKit.time(8 * 60 + 30, use24h: store.data.settings.use24HourClock))") {
                        Toggle("24-Stunden-Anzeige", isOn: $store.data.settings.use24HourClock)
                            .toggleStyle(.switch)
                    }
                    Divider().opacity(0.5)
                    SettingsFieldRow("Datumsformat", note: "Beispiel: \(DateKit.format(Date(), choice: store.data.settings.dateFormat))") {
                        Picker("Datumsformat", selection: $store.data.settings.dateFormat) {
                            ForEach(DateFormatChoice.allCases) { format in
                                Text(format.title).tag(format)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 170)
                    }
                }
            }

            SWCard("Notensystem", symbol: "chart.bar.doc.horizontal.fill", tint: .purple) {
                VStack(spacing: SWSpacing.sm) {
                    SettingsFieldRow("Anzeige", note: "Noten werden intern immer als deutsche Note gespeichert.") {
                        Picker("Notensystem", selection: $store.data.settings.gradeSystem) {
                            ForEach(GradeSystem.allCases) { system in
                                Text(system.title).tag(system)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 220)
                    }
                    Divider().opacity(0.5)
                    SettingsFieldRow("Gewichtung", note: "Noten mit unterschiedlicher Gewichtung verrechnen.") {
                        Toggle("", isOn: $store.data.settings.weightingEnabled)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                    Divider().opacity(0.5)
                    SettingsFieldRow("Bestehensgrenze", note: "Noten bis zu diesem Wert gelten als bestanden.") {
                        Stepper(String(format: "%.1f", store.data.settings.passGrade),
                                value: $store.data.settings.passGrade,
                                in: 1.0...6.0,
                                step: 0.1)
                            .frame(width: 130)
                    }
                    Divider().opacity(0.5)
                    SettingsFieldRow("Prognoseziel", note: "Zielnote für die Berechnung nötiger Leistungen.") {
                        Stepper(String(format: "%.1f", store.data.settings.prognosisTarget),
                                value: $store.data.settings.prognosisTarget,
                                in: 1.0...6.0,
                                step: 0.1)
                            .frame(width: 130)
                    }
                    Divider().opacity(0.5)
                    SettingsFieldRow("Prozentwerte anzeigen", note: "Zeigt zusätzlich die prozentuale Entsprechung.") {
                        Toggle("", isOn: $store.data.settings.showPercentGrades)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                }
            }

            SWCard("Lernen", symbol: "brain.head.profile", tint: .orange) {
                VStack(spacing: SWSpacing.sm) {
                    SettingsFieldRow("Lernblock", note: "Standarddauer eines Lernblocks im Lernplaner.") {
                        Stepper("\(store.data.settings.studyBlockMinutes) Min.",
                                value: $store.data.settings.studyBlockMinutes,
                                in: 15...120,
                                step: 5)
                            .frame(width: 130)
                    }
                    Divider().opacity(0.5)
                    SettingsFieldRow("Standardgewichtung", note: "Für neue Noten ohne eigene Angabe.") {
                        Stepper(String(format: "%.1f", store.data.settings.defaultGradeWeight),
                                value: $store.data.settings.defaultGradeWeight,
                                in: 0.5...5.0,
                                step: 0.5)
                            .frame(width: 120)
                    }
                }
            }
        }
    }
}
