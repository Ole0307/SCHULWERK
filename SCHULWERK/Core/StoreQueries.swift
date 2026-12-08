import Foundation

extension SchoolStore {
    // MARK: - Stammdaten

    var sortedSubjects: [Subject] {
        data.subjects
            .filter { !$0.isArchived }
            .sorted { ($0.sortIndex, $0.name) < ($1.sortIndex, $1.name) }
    }

    var sortedTeachers: [Teacher] {
        data.teachers.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var sortedTerms: [SchoolTerm] {
        data.terms.sorted { $0.start < $1.start }
    }

    var activeTerm: SchoolTerm? {
        if let id = data.settings.activeTermID, let term = data.terms.first(where: { $0.id == id }) {
            return term
        }
        return data.terms.first(where: { $0.contains(Date()) }) ?? sortedTerms.last
    }

    func subject(_ id: UUID?) -> Subject? {
        guard let id else { return nil }
        return data.subjects.first { $0.id == id }
    }

    func subjectName(_ id: UUID?) -> String {
        subject(id)?.name ?? "Ohne Fach"
    }

    func subjectCode(_ id: UUID?) -> String {
        subject(id)?.shortCode ?? "–"
    }

    func subjectColorHex(_ id: UUID?) -> String {
        subject(id)?.colorHex ?? "#8E8E93"
    }

    func teacher(_ id: UUID?) -> Teacher? {
        guard let id else { return nil }
        return data.teachers.first { $0.id == id }
    }

    func teacherName(_ id: UUID?) -> String {
        teacher(id)?.name ?? "–"
    }

    func teacherForSubject(_ subjectID: UUID?) -> Teacher? {
        guard let subject = subject(subjectID) else { return nil }
        return teacher(subject.teacherID)
    }

    // MARK: - Notizen

    /// Alle Notizen zu einem Fach – Grundlage der fachbezogenen Notizansicht.
    func notes(for subjectID: UUID) -> [Note] {
        data.notes
            .filter { $0.subjectID == subjectID }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    func noteCount(for subjectID: UUID) -> Int {
        data.notes.reduce(0) { $0 + ($1.subjectID == subjectID ? 1 : 0) }
    }

    func notes(for subjectID: UUID, category: NoteCategory) -> [Note] {
        notes(for: subjectID).filter { $0.category == category }
    }

    /// Fächer, zu denen es bereits Notizen gibt.
    var subjectsWithNotes: [Subject] {
        sortedSubjects.filter { noteCount(for: $0.id) > 0 }
    }

    /// Wochentage, an denen laut Stundenplan Berufsschule stattfindet.
    /// Im automatischen Modus sind das ausschließlich die tatsächlichen
    /// Unterrichtstage aus WebUntis, im manuellen Modus die gepflegten Tage.
    var schoolWeekdays: [Int] {
        if usesSyncedTimetable {
            return Array(Set(syncedTimetableLessons.map(\.weekday))).sorted()
        }
        let configured = data.settings.schoolWeekdays.filter { (1...7).contains($0) }
        if !configured.isEmpty { return configured }
        return Array(Set(data.lessons.map(\.weekday))).sorted()
    }

    /// Datierte Unterrichtsstunden aus WebUntis – die Grundlage für echte
    /// Berufsschultage und Blockunterricht.
    var syncedTimetableLessons: [Lesson] {
        data.lessons.filter { $0.origin == .webUntis && $0.date != nil }
    }

    /// `true`, sobald WebUntis verbunden ist und ein echter, datierter
    /// Stundenplan vorliegt. Dann ist WebUntis die maßgebliche Quelle für
    /// Berufsschultage – eine manuelle Wochenstruktur darf keine Schultage
    /// erzeugen, an denen kein Unterricht stattfindet.
    var usesSyncedTimetable: Bool {
        data.settings.usesWebUntisSchoolDays && !syncedTimetableLessons.isEmpty
    }

    var schoolDayLabel: String {
        if usesSyncedTimetable {
            return "WebUntis (automatisch)"
        }
        let names = schoolWeekdays.sorted().map(DateKit.weekdayShort)
        return names.isEmpty ? "Keine Schultage" : names.joined(separator: ", ")
    }

    var activeClass: SchoolClass? { data.activeClass }

    // MARK: - Stundenplan

    /// Wöchentlich wiederkehrende Stunden (ohne datierte WebUntis-Einträge).
    func lessons(weekday: Int) -> [Lesson] {
        let termID = activeTerm?.id
        return data.lessons
            .filter {
                $0.date == nil
                    && $0.weekday == weekday
                    && (termID == nil || $0.termID == nil || $0.termID == termID)
            }
            .sorted { $0.startMinutes < $1.startMinutes }
    }

    /// Alle Stunden eines konkreten Tages: wiederkehrende Stunden plus datierte
    /// WebUntis-Einträge. Manuelle Stunden haben Vorrang vor einem doppelten
    /// externen Eintrag. Im automatischen Modus erscheinen wiederkehrende
    /// Stunden nur an Tagen mit tatsächlichem Unterricht.
    func datedLessons(on date: Date) -> [Lesson] {
        data.lessons
            .filter { $0.date.map { DateKit.isSameDay($0, date) } ?? false }
            .sorted { $0.startMinutes < $1.startMinutes }
    }

    func lessons(on date: Date) -> [Lesson] {
        let weekday = DateKit.weekdayNumber(date)
        let dated = datedLessons(on: date)
        let combined = isSchoolDay(date)
            ? merging(dated: dated, recurring: lessons(weekday: weekday))
            : dated
        return applyingWebUntisChanges(to: combined.sorted { $0.startMinutes < $1.startMinutes }, on: date)
    }

    private func merging(dated: [Lesson], recurring: [Lesson]) -> [Lesson] {
        let manualSlots = Set(recurring.filter { $0.origin == .manual }.map {
            "\($0.startMinutes)-\($0.endMinutes)-\(subjectName($0.subjectID).lowercased())"
        })
        let filteredDated = dated.filter { lesson in
            let slot = "\(lesson.startMinutes)-\(lesson.endMinutes)-\(subjectName(lesson.subjectID).lowercased())"
            return !(lesson.origin == .webUntis && manualSlots.contains(slot))
        }
        return recurring + filteredDated
    }

    var todayLessons: [Lesson] { lessons(on: Date()) }

    /// Fortschritt des Schultags aus dem effektiven Tagesplan. WebUntis-
    /// Änderungen und Ausfälle sind bereits in `lessons(on:)` enthalten;
    /// Feiertage und Ferien führen bewusst zu einem Ruhezustand.
    func schoolDayProgress(at now: Date = Date()) -> SchoolDayProgress {
        SchoolDayProgress.make(
            lessons: lessons(on: now),
            on: now,
            calendar: DateKit.calendar,
            holidayName: holidayName(on: now)
        )
    }

    func nextLesson(after date: Date = Date()) -> (lesson: Lesson, date: Date)? {
        let nowMinutes = DateKit.minutesOfDay(date)
        for lesson in lessons(on: date) where lesson.startMinutes > nowMinutes && lesson.kind != .cancelled {
            return (lesson, DateKit.date(on: date, minutes: lesson.startMinutes))
        }
        guard let next = nextInstructionDay(after: date),
              let lesson = next.lessons.first(where: { $0.kind != .cancelled }) else {
            return nil
        }
        return (lesson, DateKit.date(on: next.date, minutes: lesson.startMinutes))
    }

    func lessonsInCurrentWeek() -> [Date: [Lesson]] {
        let monday = DateKit.startOfWeek(Date(), mondayFirst: data.settings.weekStartsOnMonday)
        var result: [Date: [Lesson]] = [:]
        for offset in 0..<7 {
            let day = DateKit.adding(days: offset, to: monday)
            result[day] = lessons(on: day)
        }
        return result
    }

    // MARK: - Schulalltag

    func isSchoolDay(_ date: Date) -> Bool {
        if DateKit.activeHoliday(on: date, holidays: data.holidays) != nil { return false }
        if usesSyncedTimetable {
            // Nur der echte Stundenplan zählt: Ein Tag ohne Unterricht ist kein
            // Berufsschultag, auch wenn seine Wochentagsnummer in einer manuell
            // gepflegten Wochenstruktur steht.
            return datedLessons(on: date).contains { $0.kind != .cancelled }
        }
        return schoolWeekdays.contains(DateKit.weekdayNumber(date))
    }

    /// Zeitbewusster nächster Schultag: Wenn alle Stunden des heutigen Tages
    /// vorbei sind, wird nicht mehr der heutige Tag angezeigt.
    var nextSchoolDay: Date? {
        nextSchoolDay(at: Date())
    }

    func nextSchoolDay(at now: Date) -> Date? {
        if isSchoolDay(now) {
            let todays = lessons(on: now).filter { $0.kind != .cancelled }
            // Nur heute anzeigen, solange tatsächlich noch Unterricht aussteht.
            // Ein vergangener Schultag darf nicht als „nächster“ Schultag gelten.
            if let last = todays.last, DateKit.minutesOfDay(now) < last.endMinutes {
                return DateKit.startOfDay(now)
            }
        }
        return nextSchoolDayAfterToday(from: now)
    }

    /// Nächster Berufsschultag nach dem heutigen Tag. Bei verbundenem WebUntis
    /// zählt ausschließlich ein Tag mit tatsächlich stattfindendem Unterricht.
    func nextSchoolDayAfterToday(from now: Date = Date()) -> Date? {
        if usesSyncedTimetable {
            return nextInstructionDay(after: now)?.date
        }
        return DateKit.nextSchoolDay(
            after: now,
            weekdays: schoolWeekdays,
            holidays: data.holidays,
            includeToday: false
        )
    }

    /// Grundlage für die Erinnerung „Am Abend vor der Berufsschule“: der
    /// tatsächliche nächste Unterrichtstag, nicht ein leerer Wochenstruktur-Tag.
    func nextSchoolDayForReminder(after now: Date = Date()) -> Date? {
        if usesSyncedTimetable {
            return nextInstructionDay(after: now)?.date ?? nextSchoolDayAfterToday(from: now)
        }
        return DateKit.nextSchoolDay(
            after: now,
            weekdays: schoolWeekdays,
            holidays: data.holidays,
            includeToday: false
        )
    }

    /// Nächster Tag mit tatsächlich stattfindendem Unterricht – unabhängig
    /// von einem konfigurierten Berufsschultag ohne Stunden.
    func nextInstructionDay(after date: Date = Date(), searchDays: Int = 120) -> (date: Date, lessons: [Lesson])? {
        let start = DateKit.adding(days: 1, to: DateKit.startOfDay(date))
        for offset in 0..<searchDays {
            let day = DateKit.adding(days: offset, to: start)
            let lessons = lessons(on: day).filter { $0.kind != .cancelled }
            if !lessons.isEmpty { return (day, lessons) }
        }
        return nil
    }

    var previousSchoolDay: Date? {
        DateKit.previousSchoolDay(before: Date(), weekdays: schoolWeekdays, holidays: data.holidays)
    }

    func holidayName(on date: Date) -> String? {
        DateKit.activeHoliday(on: date, holidays: data.holidays)?.name
    }

    var schoolDaysThisMonth: [Date] {
        schoolDays(inMonthOf: Date())
    }

    var schoolDaysRemainingInTerm: Int {
        guard let term = activeTerm else { return 0 }
        let start = max(DateKit.startOfDay(Date()), term.start)
        guard start <= term.end else { return 0 }
        return schoolDayCount(from: start, to: term.end)
    }

    // MARK: - Schulblöcke & Berufsschultage

    /// Alle tatsächlichen Berufsschultage in einem Zeitraum. Im automatischen
    /// Modus stammen sie ausschließlich aus dem synchronisierten Stundenplan.
    func schoolDays(from start: Date, to end: Date) -> [Date] {
        var days: [Date] = []
        var probe = DateKit.startOfDay(min(start, end))
        let last = DateKit.startOfDay(max(start, end))
        var safety = 0
        while probe <= last && safety < 1500 {
            if isSchoolDay(probe) { days.append(probe) }
            probe = DateKit.adding(days: 1, to: probe)
            safety += 1
        }
        return days
    }

    func schoolDayCount(from start: Date, to end: Date) -> Int {
        if usesSyncedTimetable {
            let first = DateKit.startOfDay(min(start, end))
            let last = DateKit.startOfDay(max(start, end))
            let days = Set(data.lessons.compactMap { lesson -> Date? in
                guard lesson.origin == .webUntis,
                      lesson.kind != .cancelled,
                      let date = lesson.date else { return nil }
                let day = DateKit.startOfDay(date)
                guard day >= first, day <= last else { return nil }
                guard DateKit.activeHoliday(on: day, holidays: data.holidays) == nil else { return nil }
                return day
            })
            return days.count
        }
        return DateKit.countSchoolDays(from: start, to: end, weekdays: schoolWeekdays, holidays: data.holidays)
    }

    func schoolDays(inMonthOf date: Date) -> [Date] {
        schoolDays(from: DateKit.startOfMonth(date), to: DateKit.endOfMonth(date))
    }

    /// Abstand in Tagen, innerhalb dessen zwei Schultage noch zum selben Block
    /// zählen: Freitag bis Montag ist ein Wochenende, kein Blockwechsel.
    static let schoolBlockGapDays = 3

    /// Fasst aufeinanderfolgende Schultage zu Blöcken zusammen. Ein Wochenende
    /// oder ein einzelner freier Tag trennt einen Block nicht.
    func schoolBlocks(from start: Date, to end: Date) -> [SchoolBlock] {
        let days = schoolDays(from: start, to: end)
        var blocks: [SchoolBlock] = []
        var current: [Date] = []

        func finishBlock() {
            guard !current.isEmpty else { return }
            let lessons = current.reduce(0) { count, day in
                count + lessons(on: day).filter { $0.kind != .cancelled }.count
            }
            blocks.append(SchoolBlock(days: current, lessonCount: lessons))
            current = []
        }

        for day in days {
            if let previous = current.last, DateKit.daysBetween(previous, day) > Self.schoolBlockGapDays {
                finishBlock()
            }
            current.append(day)
        }
        finishBlock()
        return blocks
    }

    func schoolBlock(containing date: Date) -> SchoolBlock? {
        let start = DateKit.adding(days: -60, to: date)
        let end = DateKit.adding(days: 60, to: date)
        return schoolBlocks(from: start, to: end).first { $0.contains(date) }
    }

    var currentSchoolBlock: SchoolBlock? {
        schoolBlock(containing: Date())
    }

    /// Laufender und kommende Blöcke. Der laufende Block behält seinen echten
    /// Start, auch wenn er vor dem heutigen Tag begonnen hat.
    var upcomingSchoolBlocks: [SchoolBlock] {
        let today = DateKit.startOfDay(Date())
        let blocks = schoolBlocks(
            from: DateKit.adding(days: -60, to: today),
            to: DateKit.adding(days: 240, to: today)
        )
        return blocks.filter { $0.end >= today }
    }

    var nextSchoolBlock: SchoolBlock? {
        upcomingSchoolBlocks.first
    }

    // MARK: - Lehrjahre

    var trainingYears: [TrainingYear] { data.training.trainingYears }

    var activeTrainingYear: TrainingYear? {
        trainingYears.first { $0.contains(Date()) } ?? trainingYears.last
    }

    func trainingYear(containing date: Date) -> TrainingYear? {
        trainingYears.first { $0.contains(date) }
    }

    func trainingYearIndex(for date: Date) -> Int {
        data.training.yearIndex(on: date)
    }

    var trainingYearLabel: String { "\(data.training.yearIndex()). Lehrjahr" }

    var schoolDaysRemainingInTrainingYear: Int {
        guard let year = activeTrainingYear else { return 0 }
        let start = DateKit.startOfDay(Date())
        guard start <= year.end else { return 0 }
        return schoolDayCount(from: max(start, year.start), to: year.end)
    }

    func grades(in year: TrainingYear) -> [Grade] {
        data.grades.filter { year.contains($0.date) }
    }

    func exams(in year: TrainingYear) -> [Exam] {
        data.exams.filter { year.contains($0.date) }
    }

    // MARK: - Noten

    func grades(for subjectID: UUID) -> [Grade] {
        data.grades.filter { $0.subjectID == subjectID }.sorted { $0.date > $1.date }
    }

    func grades(for subjectID: UUID, in term: SchoolTerm?) -> [Grade] {
        guard let term else { return grades(for: subjectID) }
        return grades(for: subjectID).filter { term.contains($0.date) }
    }

    func average(for subjectID: UUID, term: SchoolTerm? = nil) -> Double? {
        GradingEngine.average(grades(for: subjectID, in: term), weighted: data.settings.weightingEnabled)
    }

    var overallAverage: Double? {
        let term = activeTerm
        let relevant = data.grades.filter { term?.contains($0.date) ?? true }
        return GradingEngine.average(relevant, weighted: data.settings.weightingEnabled)
    }

    var overallAverageAllTime: Double? {
        GradingEngine.average(data.grades, weighted: data.settings.weightingEnabled)
    }

    func stats(for subjectID: UUID) -> GradeStats {
        GradingEngine.stats(
            grades(for: subjectID),
            weighted: data.settings.weightingEnabled,
            passGrade: data.settings.passGrade
        )
    }

    var openGradeCount: Int {
        data.exams.filter { $0.resultGrade == nil && $0.isPast }.count
    }

    // MARK: - Prüfungen

    var upcomingExams: [Exam] {
        data.exams
            .filter { $0.date >= DateKit.startOfDay(Date()) }
            .sorted { $0.date < $1.date }
    }

    var pastExams: [Exam] {
        data.exams
            .filter { $0.date < DateKit.startOfDay(Date()) }
            .sorted { $0.date > $1.date }
    }

    func exams(for subjectID: UUID) -> [Exam] {
        data.exams.filter { $0.subjectID == subjectID }.sorted { $0.date > $1.date }
    }

    // MARK: - Aufgaben

    var openAssignments: [Assignment] {
        data.assignments
            .filter { $0.status != .done }
            .sorted(by: Self.assignmentSort)
    }

    var overdueAssignments: [Assignment] {
        openAssignments.filter(\.isOverdue)
    }

    var dueTodayAssignments: [Assignment] {
        openAssignments.filter(\.isDueToday)
    }

    var weekAssignments: [Assignment] {
        let end = DateKit.adding(days: 7, to: DateKit.startOfDay(Date()))
        return openAssignments.filter { item in
            guard let dueDate = item.dueDate else { return false }
            return dueDate <= end
        }
    }

    var upcomingAssignments: [Assignment] {
        let end = DateKit.adding(days: 30, to: DateKit.startOfDay(Date()))
        return openAssignments.filter { item in
            guard let dueDate = item.dueDate else { return false }
            return dueDate > DateKit.adding(days: 7, to: DateKit.startOfDay(Date())) && dueDate <= end
        }
    }

    var completedAssignments: [Assignment] {
        data.assignments
            .filter { $0.status == .done }
            .sorted { ($0.completedAt ?? $0.createdAt) > ($1.completedAt ?? $1.createdAt) }
    }

    var assignmentsWithoutDate: [Assignment] {
        openAssignments.filter { $0.dueDate == nil }
    }

    static func assignmentSort(_ lhs: Assignment, _ rhs: Assignment) -> Bool {
        if lhs.isOverdue != rhs.isOverdue { return lhs.isOverdue }
        switch (lhs.dueDate, rhs.dueDate) {
        case let (left?, right?) where left != right: return left < right
        case (nil, _?): return false
        case (_?, nil): return true
        default: break
        }
        if lhs.priority.sortValue != rhs.priority.sortValue { return lhs.priority.sortValue < rhs.priority.sortValue }
        return lhs.createdAt > rhs.createdAt
    }

    var taskCompletionRate: Double {
        let all = data.assignments
        guard !all.isEmpty else { return 0 }
        return Double(all.filter { $0.status == .done }.count) / Double(all.count)
    }

    func assignments(for subjectID: UUID) -> [Assignment] {
        data.assignments.filter { $0.subjectID == subjectID }.sorted(by: Self.assignmentSort)
    }

    // MARK: - Anwesenheit

    func attendance(for subjectID: UUID? = nil) -> [AttendanceRecord] {
        guard let subjectID else { return data.attendance }
        return data.attendance.filter { $0.subjectID == subjectID }
    }

    func attendanceSummary(for subjectID: UUID? = nil) -> AttendanceSummary {
        var summary = AttendanceSummary()
        for record in attendance(for: subjectID) {
            switch record.status {
            case .present: summary.present += 1
            case .late: summary.late += 1
            case .excused: summary.excused += 1
            case .unexcused: summary.unexcused += 1
            case .cancelled: summary.cancelled += 1
            case .released: summary.released += 1
            }
        }
        return summary
    }

    func attendanceSummary(in term: SchoolTerm?) -> AttendanceSummary {
        guard let term else { return attendanceSummary() }
        var summary = AttendanceSummary()
        for record in data.attendance where term.contains(record.date) {
            switch record.status {
            case .present: summary.present += 1
            case .late: summary.late += 1
            case .excused: summary.excused += 1
            case .unexcused: summary.unexcused += 1
            case .cancelled: summary.cancelled += 1
            case .released: summary.released += 1
            }
        }
        return summary
    }

    // MARK: - Lernen

    var dueFlashcards: Int {
        data.decks.reduce(0) { $0 + FlashcardEngine.dueCount($1.cards) }
    }

    var learningMinutesThisWeek: Int {
        let start = DateKit.startOfWeek(Date(), mondayFirst: data.settings.weekStartsOnMonday)
        return data.learningSessions
            .filter { $0.date >= start }
            .reduce(0) { $0 + $1.minutes }
    }

    var learningMinutesTotal: Int {
        data.learningSessions.reduce(0) { $0 + $1.minutes }
    }

    func learningMinutes(for subjectID: UUID) -> Int {
        data.learningSessions.filter { $0.subjectID == subjectID }.reduce(0) { $0 + $1.minutes }
    }

    var averageDeckProgress: Double {
        guard !data.decks.isEmpty else { return 0 }
        return data.decks.reduce(0) { $0 + $1.progress } / Double(data.decks.count)
    }

    // MARK: - Kalender

    struct CalendarItem: Identifiable, Hashable {
        enum Source: String {
            case lesson, exam, assignment, event, holiday
        }
        let id: String
        let title: String
        let subtitle: String
        let date: Date
        let endDate: Date?
        let source: Source
        let subjectID: UUID?
        var isExternal = false
    }

    func calendarItems(on date: Date) -> [CalendarItem] {
        var items: [CalendarItem] = []
        if let holiday = DateKit.activeHoliday(on: date, holidays: data.holidays) {
            items.append(CalendarItem(
                id: "holiday-\(holiday.id)",
                title: holiday.name,
                subtitle: holiday.kind.title,
                date: DateKit.startOfDay(date),
                endDate: nil,
                source: .holiday,
                subjectID: nil
            ))
        }
        for lesson in lessons(on: date) {
            let external = lesson.origin == .webUntis
            var subtitleParts: [String] = []
            if external { subtitleParts.append("WebUntis") }
            subtitleParts.append(lesson.timeRange)
            subtitleParts.append(lesson.room.isEmpty ? "Raum –" : lesson.room)
            if !lesson.studentGroup.isEmpty { subtitleParts.append(lesson.studentGroup) }
            if lesson.kind != .regular { subtitleParts.append(lesson.kind.title) }
            items.append(CalendarItem(
                id: external ? "webuntis-\(lesson.id)" : "lesson-\(lesson.id)",
                title: subjectName(lesson.subjectID),
                subtitle: subtitleParts.joined(separator: " · "),
                date: DateKit.date(on: date, minutes: lesson.startMinutes),
                endDate: DateKit.date(on: date, minutes: lesson.endMinutes),
                source: .lesson,
                subjectID: lesson.subjectID,
                isExternal: external
            ))
        }
        for exam in data.exams where DateKit.isSameDay(exam.date, date) {
            items.append(CalendarItem(
                id: "exam-\(exam.id)",
                title: exam.title,
                subtitle: "\(exam.kind.title) · \(subjectName(exam.subjectID))",
                date: exam.date,
                endDate: nil,
                source: .exam,
                subjectID: exam.subjectID
            ))
        }
        for assignment in data.assignments where assignment.dueDate.map({ DateKit.isSameDay($0, date) }) == true {
            items.append(CalendarItem(
                id: "assignment-\(assignment.id)",
                title: assignment.title,
                subtitle: assignment.kind.title,
                date: assignment.dueDate ?? date,
                endDate: nil,
                source: .assignment,
                subjectID: assignment.subjectID
            ))
        }
        for event in data.events where DateKit.isSameDay(event.date, date) {
            items.append(CalendarItem(
                id: "event-\(event.id)",
                title: event.title,
                subtitle: event.kind.title,
                date: event.date,
                endDate: event.endDate,
                source: .event,
                subjectID: event.subjectID
            ))
        }
        return items.sorted { $0.date < $1.date }
    }

    func calendarItems(inMonth date: Date) -> [CalendarItem] {
        let start = DateKit.startOfMonth(date)
        let end = DateKit.endOfMonth(date)
        var items: [CalendarItem] = []
        var probe = start
        while probe <= end {
            items.append(contentsOf: calendarItems(on: probe))
            probe = DateKit.adding(days: 1, to: probe)
        }
        return items
    }

    // MARK: - Dokumente

    func documentURL(_ document: DocumentRecord) -> URL {
        documentsDirectory.appendingPathComponent(document.fileName)
    }

    func attachmentURL(_ attachment: Attachment) -> URL {
        attachmentsDirectory.appendingPathComponent(attachment.fileName)
    }

    // MARK: - Ausbildung

    var trainingProgress: Double { data.training.progress() }
    var trainingDaysRemaining: Int { data.training.daysRemaining() }
    var trainingYearsCount: Int { data.training.years }
    var trainingYear: Int { data.training.yearIndex() }

    // MARK: - Kennzahlen

    var overallTaskCount: Int { data.assignments.count }
    var unreadNotices: Int { data.notices.filter { !$0.isRead }.count }

    var dashboardSubtitle: String {
        if let year = activeTrainingYear {
            return "\(year.name) · \(data.student.displayName)"
        }
        return "Willkommen bei SCHULWERK"
    }

    // MARK: - WebUntis

    var webUntisState: WebUntisState { data.webUntis ?? WebUntisState() }

    /// Übernimmt Ausfälle, Raum- und Lehrkraftwechsel aus dem Vertretungsplan
    /// in die Tagesansicht. Nur WebUntis-Einträge werden verändert.
    private func applyingWebUntisChanges(to lessons: [Lesson], on date: Date) -> [Lesson] {
        let changes = webUntisChanges(on: date)
        guard !changes.isEmpty else { return lessons }
        return lessons.map { lesson in
            guard lesson.origin == .webUntis else { return lesson }
            let matching = changes.filter { change in
                let overlaps = lesson.startMinutes < change.endMinutes && lesson.endMinutes > change.startMinutes
                let sameStart = lesson.startMinutes == change.startMinutes
                guard overlaps || sameStart else { return false }
                if change.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
                let lessonSubject = subjectName(lesson.subjectID)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .lowercased()
                let changeSubject = change.subject
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .lowercased()
                return lessonSubject == changeSubject
                    || lessonSubject.contains(changeSubject)
                    || changeSubject.contains(lessonSubject)
            }
            guard let change = matching.sorted(by: { $0.kind.priority < $1.kind.priority }).first else {
                return lesson
            }
            var updated = lesson
            switch change.kind {
            case .cancelled:
                updated.kind = .cancelled
            case .roomChange:
                if !change.room.isEmpty { updated.room = change.room }
            case .teacherChange:
                if !change.teacher.isEmpty,
                   !updated.note.localizedCaseInsensitiveContains(change.teacher) {
                    updated.note = [updated.note, "Lehrkraft: \(change.teacher)"]
                        .filter { !$0.isEmpty }
                        .joined(separator: " · ")
                }
            case .substitution:
                if !change.room.isEmpty { updated.room = change.room }
                if !change.text.isEmpty, !updated.note.localizedCaseInsensitiveContains(change.text) {
                    updated.note = [updated.note, change.text]
                        .filter { !$0.isEmpty }
                        .joined(separator: " · ")
                }
            case .shift:
                if let shiftedDay = change.rescheduleDate,
                   DateKit.isSameDay(shiftedDay, date),
                   let start = change.rescheduleStartMinutes,
                   let end = change.rescheduleEndMinutes {
                    updated.startMinutes = start
                    updated.endMinutes = end
                } else {
                    // Verschiebung auf einen anderen Tag: Am alten Termin findet
                    // kein Unterricht statt. Der neue Termin kommt aus dem
                    // Stundenplan, sofern WebUntis ihn dort ausweist.
                    updated.kind = .cancelled
                    updated.note = [updated.note, "Stunde verschoben"]
                        .filter { !$0.isEmpty }
                        .joined(separator: " · ")
                }
            case .exam:
                updated.note = [updated.note, change.text.isEmpty ? "Prüfung" : change.text]
                    .filter { !$0.isEmpty }
                    .joined(separator: " · ")
            case .added, .other:
                break
            }
            return updated
        }
    }

    var webUntisImportedLessons: [Lesson] {
        data.lessons.filter { $0.origin == .webUntis }
    }

    var webUntisImportedLessonCount: Int {
        webUntisImportedLessons.count
    }

    func webUntisChanges(on date: Date) -> [WebUntisChange] {
        webUntisState.changes
            .filter { DateKit.isSameDay($0.date, date) }
            .sorted { ($0.startMinutes, $0.kind.priority) < ($1.startMinutes, $1.kind.priority) }
    }

    var webUntisUpcomingChanges: [WebUntisChange] {
        let today = DateKit.startOfDay(Date())
        return webUntisState.changes
            .filter { $0.date >= today }
            .sorted { ($0.date, $0.startMinutes, $0.kind.priority) < ($1.date, $1.startMinutes, $1.kind.priority) }
    }

    var webUntisNewChangesToday: Int {
        webUntisChanges(on: Date()).filter(\.isNew).count
    }

    /// Nächste Stunde aus WebUntis – unabhängig davon, ob sie heute oder an
    /// einem späteren Tag liegt.
    func webUntisNextLesson(after date: Date = Date()) -> (lesson: Lesson, date: Date)? {
        let today = DateKit.startOfDay(date)
        let nowMinutes = DateKit.minutesOfDay(date)
        for offset in 0..<21 {
            let day = DateKit.adding(days: offset, to: today)
            let lessons = lessons(on: day)
                .filter { $0.origin == .webUntis && $0.kind != .cancelled }
                .sorted { $0.startMinutes < $1.startMinutes }
            if offset == 0 {
                if let match = lessons.first(where: { $0.startMinutes > nowMinutes }) {
                    return (match, DateKit.date(on: day, minutes: match.startMinutes))
                }
            } else if let first = lessons.first {
                return (first, DateKit.date(on: day, minutes: first.startMinutes))
            }
        }
        return nil
    }
}
