import SwiftUI

/// Prominente Dashboard-Karte für den heutigen Schultag. Die Zeitlogik kommt
/// aus `SchoolDayDashboardModel` und damit aus derselben Quelle wie die
/// Menüleiste; die Karte aktualisiert sich auch bei geöffnetem Dashboard.
struct DashboardSchoolDayCard: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let model = SchoolDayDashboardModel.build(store: store, now: context.date)
            card(model, now: context.date)
        }
    }

    private func card(_ model: SchoolDayDashboardModel, now: Date) -> some View {
        SWCard(padding: SWSpacing.md) {
            VStack(alignment: .leading, spacing: SWSpacing.md) {
                header(model, now: now)
                switch model.phase {
                case .noLessons:
                    noLessonsState(now: now)
                case .finished:
                    finishedState(model)
                case .before, .current, .pause:
                    activeState(model, now: now)
                }
            }
        }
    }

    // MARK: - Kopfzeile

    private func header(_ model: SchoolDayDashboardModel, now: Date) -> some View {
        HStack(spacing: SWSpacing.xs) {
            Image(systemName: "calendar.day.timeline.left")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(store.accentColor)
            VStack(alignment: .leading, spacing: 1) {
                Text("Dein Schultag")
                    .font(SWFont.sectionTitle)
                Text("\(DateKit.weekdayName(DateKit.weekdayNumber(now))), \(DateKit.format(now, choice: .longGerman))")
                    .font(SWFont.tiny)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: SWSpacing.xs)
            phaseBadge(model.phase)
            Button("Stundenplan") {
                app.section = .schedule
            }
            .buttonStyle(.link)
            .font(SWFont.caption)
        }
    }

    @ViewBuilder
    private func phaseBadge(_ phase: SchoolDayDashboardPhase) -> some View {
        switch phase {
        case .current:
            SWBadge(text: "Jetzt", tint: store.accentColor, filled: true, symbol: "play.fill")
        case .pause:
            SWBadge(text: "Pause", tint: .orange, symbol: "hourglass")
        case .before:
            SWBadge(text: "Nächste", tint: store.accentColor, symbol: "arrow.right")
        case .finished:
            SWBadge(text: "Feierabend", tint: .green, symbol: "checkmark")
        case .noLessons:
            SWBadge(text: "Frei", tint: .secondary)
        }
    }

    // MARK: - Zustände ohne laufenden Unterricht

    private func noLessonsState(now: Date) -> some View {
        HStack(spacing: SWSpacing.sm) {
            ZStack {
                Circle()
                    .fill(Color.orange.opacity(0.11))
                Image(systemName: store.holidayName(on: now) == nil ? "cup.and.saucer.fill" : "beach.umbrella.fill")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.orange)
            }
            .frame(width: 38, height: 38)

            VStack(alignment: .leading, spacing: 2) {
                Text("Heute kein Unterricht")
                    .font(SWFont.bodyStrong)
                Text(noLessonsDetail(now: now))
                    .font(SWFont.secondary)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, SWSpacing.xxs)
    }

    private func noLessonsDetail(now: Date) -> String {
        if let holiday = store.holidayName(on: now) {
            return holiday
        }
        if !store.isSchoolDay(now) {
            return "Kein Berufsschultag – genieße den freien Tag."
        }
        return "Für heute sind keine Stunden eingetragen."
    }

    private func finishedState(_ model: SchoolDayDashboardModel) -> some View {
        HStack(spacing: SWSpacing.sm) {
            ZStack {
                Circle()
                    .fill(Color.green.opacity(0.12))
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.green)
            }
            .frame(width: 38, height: 38)

            VStack(alignment: .leading, spacing: 2) {
                Text("Feierabend für heute")
                    .font(SWFont.bodyStrong)
                Text(finishedDetail(model))
                    .font(SWFont.secondary)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, SWSpacing.xxs)
    }

    private func finishedDetail(_ model: SchoolDayDashboardModel) -> String {
        guard let last = model.lessons.last else { return "Der Schultag ist beendet." }
        let end = DateKit.time(last.endMinutes, use24h: store.data.settings.use24HourClock)
        let count = model.lessons.count
        return "\(count) \(count == 1 ? "Stunde" : "Stunden") geschafft · Ende \(end)"
    }

    // MARK: - Aktiver Schultag

    private func activeState(_ model: SchoolDayDashboardModel, now: Date) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: SWSpacing.lg) {
                focusBlock(model, now: now)
                    .frame(width: 290, alignment: .topLeading)
                followingBlock(model, now: now)
                    .frame(minWidth: 300, maxWidth: .infinity, alignment: .topLeading)
            }

            VStack(alignment: .leading, spacing: SWSpacing.md) {
                focusBlock(model, now: now)
                followingBlock(model, now: now)
            }
        }
    }

    @ViewBuilder
    private func focusBlock(_ model: SchoolDayDashboardModel, now: Date) -> some View {
        if let lesson = model.focus {
            let tint = store.subjectColor(lesson.subjectID)
            VStack(alignment: .leading, spacing: SWSpacing.sm) {
                HStack(spacing: 5) {
                    Text(focusLabel(model.phase))
                        .font(.system(size: 9, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(tint)
                    Spacer(minLength: 0)
                    if lesson.kind != .regular {
                        SWBadge(text: lesson.kind.title, tint: tint)
                    }
                }

                HStack(alignment: .top, spacing: SWSpacing.xs) {
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(tint)
                        .frame(width: 4)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(lesson.subject)
                            .font(.system(size: 18, weight: .semibold))
                            .lineLimit(2)
                        Text(timeRange(lesson))
                            .font(SWFont.monoSmall)
                            .foregroundStyle(.secondary)
                        HStack(spacing: 4) {
                            Label("Raum \(roomText(lesson.room))", systemImage: "door.left.hand.open")
                            if let teacher = teacherText(lesson.teacher) {
                                Text("· \(teacher)")
                            }
                        }
                        .font(SWFont.tiny)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }

                if model.phase == .current {
                    progressBlock(model, tint: tint, now: now)
                } else {
                    countdownBlock(model, now: now)
                }
            }
            .padding(SWSpacing.sm)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(tint.opacity(0.07), in: RoundedRectangle(cornerRadius: SWRadius.md, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: SWRadius.md, style: .continuous)
                    .strokeBorder(tint.opacity(0.18), lineWidth: 1)
            )
        }
    }

    private func focusLabel(_ phase: SchoolDayDashboardPhase) -> String {
        switch phase {
        case .current: return "JETZT"
        case .before: return "NÄCHSTE STUNDE"
        case .pause: return "PAUSE · NÄCHSTE STUNDE"
        default: return ""
        }
    }

    private func progressBlock(_ model: SchoolDayDashboardModel, tint: Color, now: Date) -> some View {
        let progress = model.progress(at: now)
        let remaining = model.remainingMinutes(at: now)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Text("Noch \(remaining) Min.")
                    .font(SWFont.caption)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
                Text("\(Int((progress * 100).rounded())) %")
                    .font(SWFont.monoSmall)
                    .foregroundStyle(.tertiary)
            }
            SWProgressBar(value: progress, tint: tint, height: 5)
        }
    }

    private func countdownBlock(_ model: SchoolDayDashboardModel, now: Date) -> some View {
        let minutes = model.minutesUntilFocus(at: now)
        return HStack(spacing: 4) {
            Image(systemName: "clock")
                .font(.system(size: 10, weight: .medium))
            Text(minutes <= 0 ? "Beginnt jetzt" : "Beginnt in \(minutes) Min.")
                .font(SWFont.caption)
        }
        .foregroundStyle(.secondary)
    }

    // MARK: - Folgestunden

    private func followingBlock(_ model: SchoolDayDashboardModel, now: Date) -> some View {
        VStack(alignment: .leading, spacing: SWSpacing.xs) {
            HStack(spacing: 4) {
                Text("Nächste Stunden")
                    .font(SWFont.cardTitle)
                Spacer(minLength: 0)
                if model.followingLessonCount > 0 {
                    Text("\(model.followingLessonCount)")
                        .font(SWFont.tiny)
                        .foregroundStyle(.tertiary)
                }
            }

            if model.items.isEmpty {
                Text("Keine weiteren Stunden.")
                    .font(SWFont.secondary)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, SWSpacing.xs)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(model.items.enumerated()), id: \.offset) { index, item in
                        switch item {
                        case .pause(let minutes):
                            pauseRow(minutes)
                        case .lesson(let lesson):
                            lessonRow(
                                lesson,
                                isNext: index == firstLessonIndex(model) && model.phase == .current
                            )
                        }
                    }
                }
            }
        }
    }

    private func firstLessonIndex(_ model: SchoolDayDashboardModel) -> Int? {
        model.items.firstIndex { $0.lesson != nil }
    }

    private func lessonRow(_ lesson: MenuBarLesson, isNext: Bool) -> some View {
        let tint = store.subjectColor(lesson.subjectID)
        return HStack(spacing: SWSpacing.xs) {
            Text(timeRange(lesson))
                .font(SWFont.monoSmall)
                .foregroundStyle(.secondary)
                .frame(width: 86, alignment: .leading)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(tint)
                .frame(width: 3, height: 24)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(lesson.subject)
                        .font(SWFont.bodyStrong)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if isNext {
                        SWBadge(text: "Nächste", tint: store.accentColor, symbol: "arrow.right")
                    }
                }
                HStack(spacing: 4) {
                    Text("Raum \(roomText(lesson.room))")
                    if let teacher = teacherText(lesson.teacher) {
                        Text("· \(teacher)")
                    }
                    if lesson.kind != .regular {
                        Text("· \(lesson.kind.title)")
                    }
                }
                .font(SWFont.tiny)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 6)
        .background(
            isNext ? store.accentColor.opacity(0.06) : Color.clear,
            in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous)
        )
    }

    private func pauseRow(_ minutes: Int) -> some View {
        HStack(spacing: SWSpacing.xs) {
            Rectangle()
                .fill(Color.swStroke)
                .frame(height: 1)
            Text("\(minutes >= 60 ? "Freistunde" : "Pause") · \(durationText(minutes))")
                .font(SWFont.tiny)
                .foregroundStyle(.tertiary)
                .fixedSize()
            Rectangle()
                .fill(Color.swStroke)
                .frame(height: 1)
        }
        .padding(.vertical, 3)
    }

    // MARK: - Formatierung

    private func timeRange(_ lesson: MenuBarLesson) -> String {
        let use24h = store.data.settings.use24HourClock
        let start = DateKit.time(lesson.startMinutes, use24h: use24h)
        let end = DateKit.time(lesson.endMinutes, use24h: use24h)
        return "\(start)–\(end)"
    }

    private func roomText(_ room: String) -> String {
        let trimmed = room.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "–" : trimmed
    }

    private func teacherText(_ teacher: String) -> String? {
        let trimmed = teacher.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != "–" else { return nil }
        return trimmed
    }

    private func durationText(_ minutes: Int) -> String {
        let hours = minutes / 60
        let rest = minutes % 60
        if hours > 0, rest > 0 { return "\(hours) Std. \(rest) Min." }
        if hours > 0 { return "\(hours) Std." }
        return "\(rest) Min."
    }
}
