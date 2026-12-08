import SwiftUI
import AppKit

struct RootView: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app
    @Environment(WebUntisCoordinator.self) private var webUntis
    @Environment(LessonEventScheduler.self) private var lessonEvents
    @Environment(\.openWindow) private var openWindow
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var app = app
        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 208, ideal: 232, max: 288)
        } detail: {
            DetailRouter()
                .frame(minWidth: 760, minHeight: 540)
                .toolbar {
                    ToolbarItemGroup(placement: .primaryAction) {
                        Button {
                            app.searchPresented = true
                        } label: {
                            Image(systemName: "magnifyingglass")
                        }
                        .help("Globale Suche (⌘K)")

                        Button {
                            openWindow(id: "quickEntry")
                        } label: {
                            Image(systemName: "plus")
                        }
                        .help("Schnelleingabe (⌥⌘N)")
                    }
                }
        }
        .tint(store.accentColor)
        .preferredColorScheme(store.preferredScheme)
        .environment(\.swUsesGlass, store.data.settings.usesLiquidGlass)
        .overlay(alignment: .bottom) { toastView }
        .sheet(isPresented: $app.searchPresented) {
            GlobalSearchView()
                .environment(store)
                .environment(app)
        }
        .sheet(isPresented: .constant(!store.data.settings.hasCompletedOnboarding)) {
            OnboardingView()
                .environment(store)
                .environment(app)
                .interactiveDismissDisabled()
        }
        .task { lessonEvents.start() }
        .onAppear {
            WindowBridge.shared.openQuickEntry = { openWindow(id: "quickEntry") }
            WindowBridge.shared.openMainWindow = { openWindow(id: "main") }
            NotificationCenterService.shared.handleOpen = { _ in
                app.section = .schedule
                NSApp.activate(ignoringOtherApps: true)
                openWindow(id: "main")
            }
            webUntis.start()
            store.ensureDirectories()
            if store.maybeCreateAutomaticBackup() {
                store.statusMessage = "Automatische Sicherung erstellt"
            }
            DockBadge.update(store: store)
            NotificationCenterService.shared.refreshAuthorizationStatus()
            NotificationCenterService.shared.reschedule(store: store)
#if DEBUG
            // Reproduzierbarer Test der Unterrichts-Einblendung:
            // open dist/SCHULWERK.app --args --test-lesson-popup
            if ProcessInfo.processInfo.arguments.contains("--test-lesson-popup") {
                Task {
                    try? await Task.sleep(nanoseconds: 2_000_000_000)
                    LessonHUDController.shared.showPreview(store: store, appState: app)
                }
            }
            // Reproduzierbarer Test der intelligenten Eingabe:
            // open dist/SCHULWERK.app --args --test-smart-entry
            if ProcessInfo.processInfo.arguments.contains("--test-smart-entry") {
                Task {
                    try? await Task.sleep(nanoseconds: 2_000_000_000)
                    app.quickEntrySeed = QuickEntrySeed(
                        text: "Prüfung in Netzwerktechnik nächsten Freitag"
                    )
                    NSApp.activate(ignoringOtherApps: true)
                    openWindow(id: "quickEntry")
                }
            }
#endif
        }
        .onDisappear { store.flush() }
        .onChange(of: store.data.assignments) { _, _ in DockBadge.update(store: store) }
        .onChange(of: store.data.settings.showsDockBadge) { _, _ in DockBadge.update(store: store) }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                webUntis.appDidBecomeActive()
                lessonEvents.tick()
            } else {
                store.flush()
            }
        }
        .alert("Hinweis", isPresented: Binding(
            get: { store.errorMessage != nil },
            set: { if !$0 { store.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { store.errorMessage = nil }
        } message: {
            Text(store.errorMessage ?? "")
        }
    }

    @ViewBuilder
    private var toastView: some View {
        if let toast = app.toast {
            HStack(spacing: SWSpacing.xs) {
                Image(systemName: toast.symbol)
                    .foregroundStyle(.green)
                Text(toast.text)
                    .font(SWFont.bodyStrong)
            }
            .padding(.horizontal, SWSpacing.md)
            .padding(.vertical, SWSpacing.xs)
            .swGlass(cornerRadius: SWRadius.pill)
            .shadow(color: .black.opacity(0.12), radius: 12, y: 5)
            .padding(.bottom, SWSpacing.xl)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .animation(.spring(response: 0.35, dampingFraction: 0.8), value: app.toast)
        }
    }
}

struct DetailRouter: View {
    @Environment(AppState.self) private var app

    var body: some View {
        Group {
            switch app.section {
            case .dashboard: DashboardView()
            case .calendar: CalendarView()
            case .schedule: ScheduleView()
            case .substitutions: SubstitutionsView()
            case .weekOverview: WeekOverviewView()
            case .holidays: HolidaysView()
            case .tasks: TasksView()
            case .homework: HomeworkView()
            case .exams: ExamsView()
            case .grades: GradesView()
            case .attendance: AttendanceView()
            case .classBook: ClassBookView()
            case .studyPlanner: StudyPlannerView()
            case .flashcards: FlashcardsView()
            case .notes: NotesView()
            case .knowledge: KnowledgeView()
            case .documents: DocumentsView()
            case .pdfTools: PDFToolsView()
            case .subjects: SubjectsView()
            case .teachers: TeachersView()
            case .classes: ClassesView()
            case .tools: ToolsView()
            case .progress: TrainingProgressView()
            case .statistics: StatisticsView()
            case .settings: SettingsView()
            }
        }
        .navigationTitle("")
    }
}

enum DockBadge {
    static func update(store: SchoolStore) {
        let count = store.data.settings.showsDockBadge ? store.data.assignments.filter { $0.isOverdue }.count : 0
        NSApp.dockTile.badgeLabel = count > 0 ? "\(count)" : nil
    }
}
