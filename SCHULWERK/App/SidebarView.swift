import SwiftUI

struct SidebarView: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        @Bindable var app = app
        List(selection: $app.section) {
            ForEach(NavGroup.allCases) { group in
                Section {
                    ForEach(AppSection.sections(in: group)) { section in
                        sidebarRow(section)
                            .tag(section)
                    }
                } header: {
                    Text(group.rawValue.uppercased())
                        .font(.system(size: 9, weight: .semibold))
                        .tracking(0.6)
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .top, spacing: 0) { brandHeader }
        .safeAreaInset(edge: .bottom, spacing: 0) { footer }
        .navigationTitle("SCHULWERK")
    }

    private var brandHeader: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: SWSpacing.xs) {
                Image(systemName: "graduationcap.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(store.accentColor)
                Text("SCHULWERK")
                    .font(.system(size: 12, weight: .bold))
                    .tracking(1.2)
            }
            Text(store.data.student.displayName)
                .font(SWFont.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, SWSpacing.md)
        .padding(.top, SWSpacing.sm)
        .padding(.bottom, SWSpacing.xs)
        .background(.bar)
    }

    private var footer: some View {
        VStack(spacing: SWSpacing.xs) {
            Divider().opacity(0.5)
            HStack(spacing: SWSpacing.sm) {
                Button {
                    app.searchPresented = true
                } label: {
                    Label("Suchen", systemImage: "magnifyingglass")
                        .labelStyle(.iconOnly)
                }
                .buttonStyle(.plain)
                .help("Globale Suche (⌘K)")

                Button {
                    openWindow(id: "quickEntry")
                } label: {
                    Label("Schnelleingabe", systemImage: "plus.circle")
                        .labelStyle(.iconOnly)
                }
                .buttonStyle(.plain)
                .help("Schnelleingabe (⌥⌘N)")

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(Int((store.trainingProgress * 100).rounded())) % Ausbildung")
                        .font(SWFont.tiny)
                        .foregroundStyle(.secondary)
                    SWProgressBar(value: store.trainingProgress, tint: store.accentColor, height: 3)
                        .frame(width: 80)
                }
            }
            .padding(.horizontal, SWSpacing.md)
            .padding(.vertical, SWSpacing.sm)
            .font(.system(size: 13))
            .foregroundStyle(.secondary)
            .background(.bar)
        }
    }

    @ViewBuilder
    private func sidebarRow(_ section: AppSection) -> some View {
        Label {
            HStack(spacing: 6) {
                Text(section.title)
                    .font(SWFont.body)
                Spacer(minLength: 0)
                if store.data.settings.sidebarShowsBadges, let badge = badge(for: section) {
                    Text("\(badge)")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(section.tint.opacity(0.85), in: Capsule())
                }
            }
        } icon: {
            Image(systemName: section.symbol)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(section.tint)
                .frame(width: 18)
        }
    }

    private func badge(for section: AppSection) -> Int? {
        switch section {
        case .tasks:
            let count = store.openAssignments.filter { !$0.isHomework }.count
            return count > 0 ? count : nil
        case .homework:
            let count = store.openAssignments.filter(\.isHomework).count
            return count > 0 ? count : nil
        case .exams:
            let count = store.upcomingExams.count
            return count > 0 ? count : nil
        case .substitutions:
            let count = store.webUntisState.changes.filter {
                $0.isNew && $0.date >= DateKit.startOfDay(Date())
            }.count
            return count > 0 ? count : nil
        case .grades:
            return store.openGradeCount > 0 ? store.openGradeCount : nil
        case .flashcards:
            return store.dueFlashcards > 0 ? store.dueFlashcards : nil
        case .notes:
            return store.data.notes.isEmpty ? nil : nil
        default:
            return nil
        }
    }
}
