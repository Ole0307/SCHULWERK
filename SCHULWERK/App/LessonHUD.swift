import SwiftUI
import AppKit

/// Aktionen, die direkt aus der Einblendung möglich sind. Sie verwenden
/// ausschließlich bestehende Bereiche und Datenstrukturen.
enum LessonHUDAction: String, Identifiable {
    case note, task, schedule, nextLesson

    var id: String { rawValue }

    var title: String {
        switch self {
        case .note: return "Erfassen"
        case .task: return "Aufgabe"
        case .schedule: return "Stundenplan"
        case .nextLesson: return "Nächste Stunde"
        }
    }

    var symbol: String {
        switch self {
        case .note: return "bolt.fill"
        case .task: return "checklist"
        case .schedule: return "calendar"
        case .nextLesson: return "arrow.right"
        }
    }
}

/// Schwebende, nicht aktivierende Einblendung im Stil eines macOS-HUDs.
/// Sie erscheint unabhängig von den Systemmitteilungen und stiehlt keinen Fokus.
@MainActor
final class LessonHUDController {
    static let shared = LessonHUDController()

    private var panel: NSPanel?
    private var dismissWork: DispatchWorkItem?
    private var dismissDelay: TimeInterval = 7
    private var hovering = false

    private init() {}

    func show(
        _ event: LessonEvent,
        store: SchoolStore,
        appState: AppState,
        settings: LessonNotificationSettings
    ) {
        dismissWork?.cancel()
        panel?.orderOut(nil)
        panel = nil
        hovering = false
        dismissDelay = min(20, max(3, settings.hudDuration))

        let tint = store.accentColor
        let view = LessonHUDView(
            event: event,
            tint: tint,
            actions: actions(for: event),
            onAction: { [weak self] action in
                self?.perform(action, event: event, store: store, appState: appState)
            },
            onClose: { [weak self] in
                self?.dismiss(animated: true)
            },
            onHover: { [weak self] hovering in
                self?.hoverChanged(hovering)
            }
        )

        let hosting = NSHostingView(rootView: view)
        hosting.translatesAutoresizingMaskIntoConstraints = true
        hosting.setFrameSize(NSSize(width: 380, height: 150))
        hosting.layoutSubtreeIfNeeded()
        let fitting = hosting.fittingSize
        let height = max(96, fitting.height)

        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 380, height: height),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.becomesKeyOnlyIfNeeded = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.contentView = hosting
        self.panel = panel

        // Bei mehreren Displays auf dem Bildschirm unter dem Mauszeiger
        // bleiben – sonst landet die Einblendung außerhalb des sichtbaren
        // Bereichs.
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) }
            ?? NSScreen.main
            ?? NSScreen.screens.first
        guard let screen else { return }
        let visible = screen.visibleFrame
        let width: CGFloat = 380
        let x = min(max(visible.minX + 14, visible.maxX - width - 18), visible.maxX - width - 14)
        let y = min(max(visible.minY + 14, visible.maxY - height - 14), visible.maxY - height - 14)
        let target = NSRect(x: x, y: y, width: width, height: height)

        if settings.animationsEnabled {
            panel.setFrame(target.offsetBy(dx: 0, dy: 14), display: false)
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.28
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().setFrame(target, display: true)
                panel.animator().alphaValue = 1
            }
        } else {
            panel.setFrame(target, display: true)
            panel.alphaValue = 1
            panel.orderFrontRegardless()
        }

        scheduleDismiss(animated: settings.animationsEnabled)
    }

    /// Vorschau aus den Einstellungen – immer als HUD, unabhängig vom Fokus.
    func showPreview(store: SchoolStore, appState: AppState) {
        let settings = store.effectiveLessonNotifications
        let now = Date()
        let sample = LessonEvent(
            id: "preview",
            kind: .lessonStart,
            fireAt: now,
            subjectID: store.sortedSubjects.first?.id ?? UUID(),
            subject: store.sortedSubjects.first?.name ?? "LF 8-1",
            room: "3.01",
            teacher: "Frau Meyer",
            startMinutes: 10 * 60 + 35,
            endMinutes: 11 * 60 + 20,
            nextSubject: "Netzwerktechnik",
            nextRoom: "204",
            nextStartMinutes: 11 * 60 + 45
        )
        show(sample, store: store, appState: appState, settings: settings)
    }

    func dismiss(animated: Bool) {
        dismissWork?.cancel()
        dismissWork = nil
        guard let panel else { return }
        self.panel = nil
        if animated {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.2
                context.timingFunction = CAMediaTimingFunction(name: .easeIn)
                panel.animator().alphaValue = 0
            } completionHandler: {
                panel.orderOut(nil)
            }
        } else {
            panel.orderOut(nil)
        }
    }

    // MARK: - Interaktion

    private func actions(for event: LessonEvent) -> [LessonHUDAction] {
        switch event.kind {
        case .lessonStart, .roomChange, .teacherChange:
            return event.subjectID == nil ? [.schedule] : [.note, .task, .schedule]
        case .lessonEnd, .breakStart:
            return event.nextSubject == nil ? [.note, .schedule] : [.note, .nextLesson]
        case .nextLesson:
            return event.subjectID == nil ? [.schedule] : [.note, .schedule]
        case .cancelled:
            return [.note, .schedule]
        }
    }

    private func perform(_ action: LessonHUDAction, event: LessonEvent, store: SchoolStore, appState: AppState) {
        dismiss(animated: false)
        switch action {
        case .note:
            appState.quickEntrySeed = QuickEntrySeed(
                subjectID: event.subjectID,
                subjectName: event.subject,
                room: event.room,
                timeRange: event.timeRange,
                date: event.fireAt
            )
            NSApp.activate(ignoringOtherApps: true)
            WindowBridge.shared.openQuickEntry?()
            return
        case .task:
            appState.selectedSubjectID = event.subjectID
            appState.section = .tasks
            appState.pendingNewAssignment += 1
        case .schedule:
            appState.section = .schedule
        case .nextLesson:
            appState.section = .schedule
        }
        NSApp.activate(ignoringOtherApps: true)
        WindowBridge.shared.openMainWindow?()
    }

    private func hoverChanged(_ hovering: Bool) {
        self.hovering = hovering
        if hovering {
            dismissWork?.cancel()
            dismissWork = nil
        } else {
            scheduleDismiss(animated: true)
        }
    }

    private func scheduleDismiss(animated: Bool) {
        dismissWork?.cancel()
        guard !hovering else { return }
        let work = DispatchWorkItem { [weak self] in
            self?.dismiss(animated: animated)
        }
        dismissWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + dismissDelay, execute: work)
    }
}

// MARK: - Ansicht

struct LessonHUDView: View {
    let event: LessonEvent
    let tint: Color
    let actions: [LessonHUDAction]
    var onAction: (LessonHUDAction) -> Void
    var onClose: () -> Void
    var onHover: (Bool) -> Void

    @State private var appeared = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 11) {
                icon

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(event.kind.label)
                            .font(.system(size: 9, weight: .bold))
                            .tracking(0.9)
                            .foregroundStyle(tint)
                        Spacer(minLength: 4)
                        Text(event.timeRange)
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundStyle(.secondary)
                        Button(action: onClose) {
                            Image(systemName: "xmark")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(.secondary)
                                .frame(width: 16, height: 16)
                                .background(Color.primary.opacity(0.06), in: Circle())
                        }
                        .buttonStyle(.plain)
                        .help("Einblendung schließen")
                    }

                    Text(event.headline)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)

                    ForEach(Array(event.detailLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            if !actions.isEmpty {
                HStack(spacing: 6) {
                    ForEach(actions) { action in
                        Button {
                            onAction(action)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: action.symbol)
                                    .font(.system(size: 9, weight: .semibold))
                                Text(action.title)
                                    .font(.system(size: 10, weight: .medium))
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .foregroundStyle(.primary)
                            .background(Color.primary.opacity(0.07), in: Capsule())
                            .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.leading, 49)
            }
        }
        .padding(14)
        .frame(width: 380, alignment: .leading)
        .background {
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(.ultraThinMaterial)
                LinearGradient(
                    colors: [tint.opacity(0.16), tint.opacity(0.02), .clear],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: .black.opacity(0.30), radius: 18, y: 8)
        .scaleEffect(appeared ? 1 : 0.97, anchor: .topTrailing)
        .opacity(appeared ? 1 : 0)
        .animation(.spring(response: 0.34, dampingFraction: 0.86), value: appeared)
        .onAppear { appeared = true }
        .onHover(perform: onHover)
    }

    private var icon: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [tint, tint.opacity(0.72)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 38, height: 38)
            Image(systemName: event.kind.symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
        }
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
        )
    }
}
