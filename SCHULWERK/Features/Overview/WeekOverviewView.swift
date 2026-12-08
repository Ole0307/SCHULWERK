import SwiftUI

struct WeekOverviewView: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app

    @State private var weekOffset = 0
    @State private var monthOffset = 0

    private var weekStart: Date {
        let base = DateKit.startOfWeek(Date(), mondayFirst: store.data.settings.weekStartsOnMonday)
        return DateKit.adding(days: weekOffset * 7, to: base)
    }

    private var days: [Date] {
        DateKit.weekDays(startingAt: weekStart)
    }

    private var monthAnchor: Date {
        DateKit.adding(months: monthOffset, to: DateKit.startOfMonth(Date()))
    }

    private var termSubtitle: String {
        guard let year = store.activeTrainingYear else { return "Ausbildung" }
        return "\(year.name) · \(DateKit.format(year.start)) – \(DateKit.format(year.end))"
    }

    var body: some View {
        SWPage(
            title: "Schulwochen",
            subtitle: termSubtitle,
            symbol: "calendar.day.timeline.left",
            tint: .teal
        ) {
            weekNavigator
            statRow

            SWCard("Woche im Überblick") {
                weekStrip
                Divider().opacity(0.4)
                VStack(spacing: 0) {
                    ForEach(days, id: \.self) { day in
                        dayRow(day)
                        if day != days.last {
                            Divider().opacity(0.3)
                        }
                    }
                }
            }

            HStack(alignment: .top, spacing: SWSpacing.lg) {
                monthCard
                    .frame(maxWidth: .infinity, alignment: .top)
                VStack(spacing: SWSpacing.lg) {
                    upcomingCard
                    pastCard
                }
                .frame(maxWidth: .infinity, alignment: .top)
            }

            if store.usesSyncedTimetable {
                blockCard
            }
            yearCard
        }
    }

    // MARK: - Navigation & Kennzahlen

    private var weekNavigator: some View {
        HStack(spacing: SWSpacing.sm) {
            Button {
                withAnimation(.easeInOut(duration: 0.15)) { weekOffset -= 1 }
            } label: {
                Image(systemName: "chevron.left")
            }
            .buttonStyle(SWSecondaryButtonStyle())
            .help("Vorherige Woche")
            .accessibilityLabel("Vorherige Woche")

            VStack(alignment: .leading, spacing: 1) {
                Text("Kalenderwoche \(DateKit.isoWeek(weekStart))")
                    .font(SWFont.sectionTitle)
                if let first = days.first, let last = days.last {
                    Text("\(DateKit.format(first)) – \(DateKit.format(last))")
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(minWidth: 210, alignment: .leading)

            Button {
                withAnimation(.easeInOut(duration: 0.15)) { weekOffset += 1 }
            } label: {
                Image(systemName: "chevron.right")
            }
            .buttonStyle(SWSecondaryButtonStyle())
            .help("Nächste Woche")
            .accessibilityLabel("Nächste Woche")

            if weekOffset != 0 {
                Button("Heute") {
                    withAnimation(.easeInOut(duration: 0.15)) { weekOffset = 0 }
                }
                .buttonStyle(.link)
                .font(SWFont.caption)
            }

            Spacer()

            Button {
                monthOffset = 0
                app.selectedCalendarDate = Date()
                app.section = .calendar
            } label: {
                Label("Kalender", systemImage: "calendar")
            }
            .buttonStyle(SWSecondaryButtonStyle())
        }
    }

    private var statRow: some View {
        HStack(spacing: SWSpacing.sm) {
            SWStatTile(
                label: "Unterricht diese Woche",
                value: "\(lessonCountThisWeek) Std.",
                note: "\(schoolDays(in: days).count) Berufsschultage",
                symbol: "building.columns.fill",
                tint: .teal
            )
            SWStatTile(
                label: "Nächster Schultag",
                value: store.nextSchoolDay.map { DateKit.relativeShort($0) } ?? "–",
                note: store.nextSchoolDay.map { DateKit.weekdayName(DateKit.weekdayNumber($0)) } ?? "Keine Schultage",
                symbol: "calendar.badge.clock",
                tint: .indigo
            )
            SWStatTile(
                label: "Bis Lehrjahresende",
                value: "\(store.schoolDaysRemainingInTrainingYear)",
                note: store.schoolDaysRemainingInTrainingYear == 1 ? "Berufsschultag" : "Berufsschultage",
                symbol: "hourglass",
                tint: .orange
            )
            SWStatTile(
                label: "Schultage im Monat",
                value: "\(store.schoolDays(inMonthOf: monthAnchor).count)",
                note: DateKit.monthName(monthAnchor),
                symbol: "calendar",
                tint: .purple
            )
        }
    }

    // MARK: - Wochenleiste

    private var weekStrip: some View {
        HStack(spacing: SWSpacing.xs) {
            ForEach(days, id: \.self) { day in
                let isSchool = store.isSchoolDay(day)
                let isToday = DateKit.isToday(day)
                let lessons = store.lessons(on: day)
                VStack(spacing: 4) {
                    Text(DateKit.weekdayShort(DateKit.weekdayNumber(day)).uppercased())
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(isToday ? Color.white.opacity(0.8) : Color.secondary)
                    Text("\(DateKit.calendar.component(.day, from: day))")
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .foregroundStyle(isToday ? Color.white : (isSchool ? Color.primary : Color.secondary))
                    HStack(spacing: 2) {
                        if store.holidayName(on: day) != nil {
                            Circle().fill(Color.orange).frame(width: 4, height: 4)
                        } else if isSchool {
                            ForEach(0..<min(3, max(1, lessons.count)), id: \.self) { _ in
                                Circle()
                                    .fill(isToday ? Color.white.opacity(0.75) : Color.teal)
                                    .frame(width: 4, height: 4)
                            }
                        } else {
                            Circle().fill(Color.secondary.opacity(0.25)).frame(width: 4, height: 4)
                        }
                    }
                    .frame(height: 4)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous)
                        .fill(isToday ? Color.teal : (isSchool ? Color.swSurfaceAlt : Color.clear))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous)
                        .strokeBorder(isToday ? Color.clear : Color.swStroke.opacity(isSchool ? 1 : 0.4), lineWidth: 1)
                )
                .help(dayTooltip(day))
            }
        }
    }

    private func dayTooltip(_ day: Date) -> String {
        if let holiday = store.holidayName(on: day) { return "\(DateKit.weekdayName(DateKit.weekdayNumber(day))), \(DateKit.format(day)) – \(holiday)" }
        if !store.isSchoolDay(day) { return "\(DateKit.weekdayName(DateKit.weekdayNumber(day))), \(DateKit.format(day)) – kein Berufsschultag" }
        return "\(DateKit.weekdayName(DateKit.weekdayNumber(day))), \(DateKit.format(day)) – \(store.lessons(on: day).count) Stunden"
    }

    private func dayRow(_ day: Date) -> some View {
        let isSchool = store.isSchoolDay(day)
        let lessons = store.lessons(on: day)
        let holiday = store.data.holidays.first { $0.contains(day) }
        let isToday = DateKit.isToday(day)
        return HStack(alignment: .top, spacing: SWSpacing.md) {
            VStack(spacing: 1) {
                Text(DateKit.weekdayShort(DateKit.weekdayNumber(day)))
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(isToday ? Color.teal : Color.secondary)
                Text("\(DateKit.calendar.component(.day, from: day))")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(isToday ? Color.teal : Color.primary)
                Text(DateKit.monthNameShort(day))
                    .font(.system(size: 8))
                    .foregroundStyle(.tertiary)
            }
            .frame(width: 38)
            .padding(.top, 2)

            VStack(alignment: .leading, spacing: 4) {
                if let holiday {
                    HStack(spacing: 4) {
                        Image(systemName: holiday.kind.symbol)
                            .font(.system(size: 9))
                            .foregroundStyle(.orange)
                        Text(holiday.name)
                            .font(SWFont.bodyStrong)
                        SWBadge(text: holiday.kind.title, tint: .orange)
                    }
                }
                if isSchool {
                    if lessons.isEmpty {
                        Text("Berufsschultag ohne eingetragene Stunden")
                            .font(SWFont.secondary)
                            .foregroundStyle(.secondary)
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: SWSpacing.xs)], alignment: .leading, spacing: 3) {
                            ForEach(lessons) { lesson in
                                HStack(spacing: 4) {
                                    RoundedRectangle(cornerRadius: 1.5)
                                        .fill(store.subjectColor(lesson.subjectID))
                                        .frame(width: 3, height: 14)
                                    Text(DateKit.time(lesson.startMinutes, use24h: store.data.settings.use24HourClock))
                                        .font(.system(size: 9, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                    Text(store.subjectCode(lesson.subjectID))
                                        .font(.system(size: 10, weight: .semibold))
                                        .lineLimit(1)
                                    if lesson.kind == .cancelled {
                                        Text("Entfall")
                                            .font(.system(size: 8, weight: .semibold))
                                            .foregroundStyle(.red)
                                    }
                                }
                            }
                        }
                    }
                } else if holiday == nil {
                    Text("Kein Berufsschultag")
                        .font(SWFont.secondary)
                        .foregroundStyle(.tertiary)
                }
            }

            Spacer(minLength: SWSpacing.sm)

            Button {
                app.selectedCalendarDate = day
                app.section = .calendar
            } label: {
                Image(systemName: "calendar")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Tag im Kalender öffnen")
            .accessibilityLabel("\(DateKit.format(day)) im Kalender öffnen")
        }
        .padding(.vertical, 6)
    }

    // MARK: - Monat

    private var monthCard: some View {
        SWCard {
            VStack(alignment: .leading, spacing: SWSpacing.sm) {
                HStack {
                    Text(DateKit.monthName(monthAnchor))
                        .font(SWFont.sectionTitle)
                    Spacer()
                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) { monthOffset -= 1 }
                    } label: {
                        Image(systemName: "chevron.left")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("Vorheriger Monat")
                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) { monthOffset += 1 }
                    } label: {
                        Image(systemName: "chevron.right")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("Nächster Monat")
                }

                let weekdayHeaders = store.data.settings.weekStartsOnMonday
                    ? ["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"]
                    : ["So", "Mo", "Di", "Mi", "Do", "Fr", "Sa"]
                HStack(spacing: 0) {
                    ForEach(weekdayHeaders, id: \.self) { header in
                        Text(header)
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(.tertiary)
                            .frame(maxWidth: .infinity)
                    }
                }

                let grid = DateKit.monthGrid(for: monthAnchor, mondayFirst: store.data.settings.weekStartsOnMonday)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 2) {
                    ForEach(Array(grid.enumerated()), id: \.offset) { _, date in
                        if let date {
                            monthCell(date)
                        } else {
                            Color.clear.frame(height: 30)
                        }
                    }
                }

                HStack(spacing: SWSpacing.md) {
                    legend(color: .teal, text: "Berufsschule")
                    legend(color: .orange, text: "Ferien")
                    legend(color: Color.secondary.opacity(0.3), text: "frei")
                }
                .padding(.top, 2)
            }
        }
    }

    private func monthCell(_ date: Date) -> some View {
        let isSchool = store.isSchoolDay(date)
        let holiday = store.holidayName(on: date)
        let isToday = DateKit.isToday(date)
        return VStack(spacing: 1) {
            Text("\(DateKit.calendar.component(.day, from: date))")
                .font(.system(size: 11, weight: isToday ? .bold : .regular, design: .rounded))
                .foregroundStyle(isToday ? Color.white : (isSchool ? Color.primary : Color.secondary))
            if holiday != nil {
                Circle().fill(isToday ? Color.white : Color.orange).frame(width: 3, height: 3)
            } else if isSchool {
                Circle().fill(isToday ? Color.white.opacity(0.8) : Color.teal).frame(width: 3, height: 3)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 30)
        .background(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(isToday ? Color.teal : (isSchool ? Color.teal.opacity(0.1) : Color.clear))
        )
        .help(dayTooltip(date))
    }

    private func legend(color: Color, text: String) -> some View {
        HStack(spacing: 3) {
            Circle().fill(color).frame(width: 5, height: 5)
            Text(text)
                .font(.system(size: 8))
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Listen

    private var upcomingCard: some View {
        SWCard("Kommende Berufsschultage") {
            let list = upcomingSchoolDays(limit: 4)
            if list.isEmpty {
                Text("Keine weiteren Berufsschultage im Zeitraum.")
                    .font(SWFont.secondary)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: SWSpacing.xs) {
                    ForEach(list, id: \.self) { day in
                        Button {
                            app.selectedCalendarDate = day
                            app.section = .calendar
                        } label: {
                            HStack(spacing: SWSpacing.xs) {
                                Image(systemName: "calendar")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.teal)
                                Text(DateKit.weekdayName(DateKit.weekdayNumber(day)))
                                    .font(SWFont.body)
                                    .frame(width: 78, alignment: .leading)
                                Text(DateKit.format(day))
                                    .font(SWFont.caption)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text("\(store.lessons(on: day).count) Std.")
                                    .font(SWFont.tiny)
                                    .foregroundStyle(.tertiary)
                                Image(systemName: "arrow.up.right")
                                    .font(.system(size: 8))
                                    .foregroundStyle(.tertiary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var pastCard: some View {
        SWCard("Vergangene Berufsschultage") {
            let list = pastSchoolDays(limit: 4)
            if list.isEmpty {
                Text("Noch keine vergangenen Berufsschultage erfasst.")
                    .font(SWFont.secondary)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: SWSpacing.xs) {
                    ForEach(list, id: \.self) { day in
                        HStack(spacing: SWSpacing.xs) {
                            Image(systemName: "clock.arrow.circlepath")
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                            Text(DateKit.weekdayName(DateKit.weekdayNumber(day)))
                                .font(SWFont.body)
                                .frame(width: 78, alignment: .leading)
                            Text(DateKit.format(day))
                                .font(SWFont.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("\(store.lessons(on: day).count) Std.")
                                .font(SWFont.tiny)
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Lehrjahr & Blöcke

    private var blockCard: some View {
        SWCard("Berufsschulblöcke", symbol: "square.stack.3d.up", tint: .teal) {
            let blocks = store.upcomingSchoolBlocks
            if blocks.isEmpty {
                Text(store.usesSyncedTimetable
                     ? "Im synchronisierten Stundenplan sind keine weiteren Blöcke hinterlegt."
                     : "Blöcke werden erkannt, sobald WebUntis verbunden ist.")
                    .font(SWFont.secondary)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: SWSpacing.xs) {
                    ForEach(blocks.prefix(4)) { block in
                        let isCurrent = block.contains(Date())
                        HStack(spacing: SWSpacing.sm) {
                            Image(systemName: isCurrent ? "dot.radiowaves.left.and.right" : "calendar")
                                .font(.system(size: 10))
                                .foregroundStyle(isCurrent ? Color.teal : Color.secondary)
                            Text("\(DateKit.format(block.start)) – \(DateKit.format(block.end))")
                                .font(SWFont.caption)
                            SWBadge(text: "\(block.dayCount) Tage", tint: .teal, filled: isCurrent)
                            Spacer()
                            Text("\(block.lessonCount) Std.")
                                .font(SWFont.tiny)
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var yearCard: some View {
        if let year = store.activeTrainingYear {
            let yearProgress = year.progress()
            let schoolDaysInYear = store.schoolDayCount(from: year.start, to: year.end)
            SWCard("Lehrjahr") {
                HStack(alignment: .top, spacing: SWSpacing.xl) {
                    VStack(alignment: .leading, spacing: SWSpacing.xs) {
                        Text(year.name)
                            .font(SWFont.bodyStrong)
                        Text("\(DateKit.format(year.start)) – \(DateKit.format(year.end))")
                            .font(SWFont.caption)
                            .foregroundStyle(.secondary)
                        SWProgressBar(value: yearProgress, tint: .teal, height: 7)
                            .frame(maxWidth: 360)
                        HStack(spacing: SWSpacing.md) {
                            Text("\(schoolDaysInYear) Berufsschultage im Lehrjahr")
                            Text("\(store.schoolDaysRemainingInTrainingYear) verbleibend")
                        }
                        .font(SWFont.tiny)
                        .foregroundStyle(.tertiary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("\(Int((yearProgress * 100).rounded())) %")
                            .font(.system(size: 24, weight: .semibold, design: .rounded))
                            .foregroundStyle(.teal)
                        Text("des Lehrjahres")
                            .font(SWFont.tiny)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    // MARK: - Berechnungen

    private var lessonCountThisWeek: Int {
        days.reduce(0) { $0 + store.lessons(on: $1).count }
    }

    private func schoolDays(in list: [Date]) -> [Date] {
        list.filter { store.isSchoolDay($0) }
    }

    private func upcomingSchoolDays(limit: Int) -> [Date] {
        var result: [Date] = []
        var probe = DateKit.adding(days: 1, to: DateKit.startOfDay(Date()))
        let end = DateKit.adding(days: 180, to: Date())
        while result.count < limit && probe <= end {
            if store.isSchoolDay(probe) { result.append(probe) }
            probe = DateKit.adding(days: 1, to: probe)
        }
        return result
    }

    private func pastSchoolDays(limit: Int) -> [Date] {
        var result: [Date] = []
        var probe = DateKit.adding(days: -1, to: DateKit.startOfDay(Date()))
        let start = DateKit.adding(days: -180, to: Date())
        while result.count < limit && probe >= start {
            if store.isSchoolDay(probe) { result.append(probe) }
            probe = DateKit.adding(days: -1, to: probe)
        }
        return result
    }
}
