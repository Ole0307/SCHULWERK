import Foundation

enum SampleData {
    static func make(
        student: StudentProfile,
        training: TrainingInfo,
        weekdays: [Int],
        subjectSeeds: [DefaultCatalog.SubjectSeed]
    ) -> SchoolData {
        var data = SchoolData()
        data.student = student
        data.training = training
        data.settings.schoolWeekdays = weekdays
        data.settings.schoolDaySource = .manual
        data.settings.hasCompletedOnboarding = true
        data.terms = DefaultCatalog.terms(around: Date())
        data.settings.activeTermID = DefaultCatalog.currentTerm(from: data.terms)?.id
        data.subjects = DefaultCatalog.makeSubjects(seeds: subjectSeeds)
        data.knowledgeCategories = DefaultCatalog.makeKnowledgeCategories()

        let teacherSeeds = [
            ("Frau Berger", "BER"),
            ("Herr Neumann", "NEU"),
            ("Frau Krüger", "KRÜ"),
            ("Herr Sommer", "SOM")
        ]
        data.teachers = teacherSeeds.map { Teacher(name: $0.0, shortCode: $0.1) }

        if let first = data.subjects.first {
            data.activeClass = SchoolClass(
                name: student.className.isEmpty ? "FISI 1" : student.className,
                schoolYear: "2026/2027",
                program: student.program,
                classTeacherID: data.teachers.first?.id,
                classmates: ["Lena Hoffmann", "Jonas Weber", "Aylin Demir", "Tim Schröder"],
                teacherIDs: data.teachers.map(\.id)
            )

            // Beispiel-Stundenplan: Blockunterricht an zwei Tagen
            // Zwei Berufsschultage mit je drei Blöcken
            let schedule: [(day: Int, subject: Int, start: Int, end: Int, room: String)] = [
                (0, 0, 480, 570, "B 2.01"),
                (0, 1, 585, 675, "B 2.02"),
                (0, 3, 735, 825, "B 2.03"),
                (1, 4, 480, 570, "A 1.04"),
                (1, 5, 585, 675, "A 1.05"),
                (1, 6, 735, 825, "A 1.06")
            ]
            let teacherOrder = [0, 1, 2, 3, 0, 1]
            for (offset, entry) in schedule.enumerated() {
                let day = weekdays.isEmpty ? 2 : weekdays[entry.day % weekdays.count]
                let subject = data.subjects[min(entry.subject, data.subjects.count - 1)]
                let teacher = data.teachers[teacherOrder[offset % teacherOrder.count] % max(1, data.teachers.count)]
                data.lessons.append(Lesson(
                    termID: data.settings.activeTermID,
                    weekday: day,
                    startMinutes: entry.start,
                    endMinutes: entry.end,
                    subjectID: subject.id,
                    teacherID: teacher.id,
                    room: entry.room
                ))
                if let index = data.subjects.firstIndex(where: { $0.id == subject.id }) {
                    data.subjects[index].teacherID = teacher.id
                }
            }
            for index in data.teachers.indices {
                let teacherID = data.teachers[index].id
                data.teachers[index].subjectIDs = data.subjects
                    .filter { $0.teacherID == teacherID }
                    .map(\.id)
            }

            // Ferien und Feiertage rund um das aktuelle Schuljahr
            let calendar = DateKit.calendar
            let now = Date()
            let year = calendar.component(.year, from: now)
            let month = calendar.component(.month, from: now)
            let christmasYear = month == 1 ? year - 1 : year
            func holidayDate(_ year: Int, _ month: Int, _ day: Int) -> Date {
                calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? now
            }
            data.holidays = [
                SchoolHoliday(
                    name: "Weihnachtsferien",
                    start: holidayDate(christmasYear, 12, 23),
                    end: holidayDate(christmasYear + 1, 1, 6),
                    kind: .vacation
                ),
                SchoolHoliday(
                    name: "Winterferien",
                    start: holidayDate(christmasYear + 1, 2, 1),
                    end: holidayDate(christmasYear + 1, 2, 5),
                    kind: .schoolFree
                ),
                SchoolHoliday(
                    name: "Osterferien",
                    start: holidayDate(christmasYear + 1, 3, 29),
                    end: holidayDate(christmasYear + 1, 4, 9),
                    kind: .vacation
                )
            ]

            // Noten
            let gradeSeeds: [(Int, String, Double, Double, GradeKind, Int)] = [
                (0, "Systemaufbau", 2.0, 1, .written, 22),
                (1, "Subnetting-Test", 1.3, 1, .test, 15),
                (2, "SQL-Abfragen", 2.7, 1, .written, 30),
                (3, "Sicherheitskonzept", 1.7, 1.5, .project, 40),
                (4, "Shell-Grundlagen", 2.3, 1, .oral, 9),
                (5, "Normalformen", 2.0, 1, .written, 55),
                (0, "Hardware-Referat", 1.7, 1, .presentation, 60),
                (6, "Marktformen", 3.0, 1, .written, 70)
            ]
            for seed in gradeSeeds where seed.0 < data.subjects.count {
                data.grades.append(Grade(
                    subjectID: data.subjects[seed.0].id,
                    title: seed.1,
                    value: seed.2,
                    weight: seed.3,
                    date: DateKit.adding(days: -seed.5, to: Date()),
                    kind: seed.4,
                    note: "Beispieldaten"
                ))
            }

            data.exams = [
                Exam(
                    title: "Netzwerke & Subnetting",
                    subjectID: data.subjects[min(1, data.subjects.count - 1)].id,
                    date: DateKit.adding(days: 9, to: Date()),
                    kind: .classTest,
                    topics: "IPv4, Subnetting, Routing-Grundlagen, Switching",
                    preparation: "Übungsaufgaben 3–7, Karteikarten „Subnetting“",
                    reminderEnabled: true
                ),
                Exam(
                    title: "Datenbanken: Normalisierung",
                    subjectID: data.subjects[min(5, data.subjects.count - 1)].id,
                    date: DateKit.adding(days: 23, to: Date()),
                    kind: .classTest,
                    topics: "1.–3. Normalform, ER-Modell, SQL",
                    preparation: "Zusammenfassung im Klassenheft wiederholen",
                    reminderEnabled: true
                )
            ]

            data.assignments = [
                Assignment(
                    title: "Subnetting-Aufgabenblatt 4",
                    details: "Aufgaben 1–6, Rechenwege dokumentieren.",
                    kind: .homework,
                    subjectID: data.subjects[min(1, data.subjects.count - 1)].id,
                    dueDate: DateKit.adding(days: 2, to: DateKit.startOfDay(Date())),
                    priority: .high,
                    checklist: [
                        ChecklistItem(title: "Aufgaben 1–3"),
                        ChecklistItem(title: "Aufgaben 4–6"),
                        ChecklistItem(title: "Rechenwege prüfen")
                    ]
                ),
                Assignment(
                    title: "Berichtsheft Woche 12 ergänzen",
                    details: "Tätigkeiten im Betrieb und Berufsschulinhalte eintragen.",
                    kind: .task,
                    dueDate: DateKit.adding(days: 4, to: DateKit.startOfDay(Date())),
                    priority: .medium
                ),
                Assignment(
                    title: "Präsentation IT-Sicherheit vorbereiten",
                    kind: .task,
                    subjectID: data.subjects[min(3, data.subjects.count - 1)].id,
                    dueDate: DateKit.adding(days: 12, to: DateKit.startOfDay(Date())),
                    priority: .medium,
                    status: .inProgress
                ),
                Assignment(
                    title: "Shell-Übungen wiederholen",
                    kind: .homework,
                    subjectID: data.subjects[min(4, data.subjects.count - 1)].id,
                    dueDate: DateKit.adding(days: -1, to: DateKit.startOfDay(Date())),
                    priority: .low
                )
            ]

            data.notes = [
                Note(
                    title: "Subnetting – Kurzreferenz",
                    body: "# Subnetting\n\n**Formel:** 2^(32−Präfix) Adressen pro Netz.\n\n- Netzadresse = IP AND Maske\n- Broadcast = Netz ODER Wildcard\n- Nutzbare Hosts = Adressen − 2\n\n## Beispiel\n`192.168.10.0/26` → 64 Adressen, 62 Hosts.\n\n> Prüfungsrelevant für die Zwischenprüfung.",
                    folder: "Netzwerktechnik",
                    tags: ["subnetting", "prüfung"],
                    isPinned: true,
                    subjectID: data.subjects[min(1, data.subjects.count - 1)].id
                ),
                Note(
                    title: "Lernplan Zwischenprüfung",
                    body: "## Schwerpunkte\n1. Netzwerktechnik\n2. IT-Sicherheit\n3. WiSo\n\n- [ ] Altprüfungen rechnen\n- [ ] Karteikarten wiederholen",
                    folder: "Prüfungen",
                    tags: ["plan"],
                    subjectID: first.id
                )
            ]

            data.decks = [
                FlashcardDeck(
                    name: "Netzwerktechnik",
                    subjectID: data.subjects[min(1, data.subjects.count - 1)].id,
                    cards: [
                        Flashcard(front: "Wie viele nutzbare Hosts hat ein /27-Netz?", back: "30 nutzbare Hosts (32 Adressen − Netz − Broadcast)."),
                        Flashcard(front: "Was macht ein Switch?", back: "Er verbindet Geräte in einem LAN und leitet Frames anhand der MAC-Adresse weiter."),
                        Flashcard(front: "Standard-Gateway", back: "Router-IP, über die ein Host Ziele außerhalb seines Subnetzes erreicht."),
                        Flashcard(front: "OSI-Schicht 3", back: "Vermittlungsschicht – IP, Routing.")
                    ]
                ),
                FlashcardDeck(
                    name: "Datenbanken",
                    subjectID: data.subjects[min(5, data.subjects.count - 1)].id,
                    cards: [
                        Flashcard(front: "1. Normalform", back: "Alle Attribute sind atomar."),
                        Flashcard(front: "2. Normalform", back: "Jedes Nichtschlüsselattribut ist voll funktional vom Primärschlüssel abhängig."),
                        Flashcard(front: "Fremdschlüssel", back: "Verweist auf den Primärschlüssel einer anderen Tabelle und sichert referenzielle Integrität.")
                    ]
                )
            ]

            data.classBook = [
                ClassBookEntry(
                    date: DateKit.adding(days: -7, to: Date()),
                    lessonNumbers: "1–4",
                    subjectID: data.subjects[min(1, data.subjects.count - 1)].id,
                    topics: "Subnetting mit VLSM, Übungsaufgaben",
                    exercises: "Aufgabenblatt 3, Partnerarbeit",
                    homework: "Aufgabenblatt 4 bis nächste Woche",
                    specialEvents: "",
                    missedContent: "",
                    teacherID: data.subjects[min(1, data.subjects.count - 1)].teacherID
                )
            ]

            for record in [(0, AttendanceStatus.present), (1, .present), (2, .late), (3, .excused)] {
                data.attendance.append(AttendanceRecord(
                    date: DateKit.adding(days: -record.0 * 7 - 2, to: Date()),
                    lessonSlot: "1–4",
                    subjectID: data.subjects[min(record.0, data.subjects.count - 1)].id,
                    status: record.1
                ))
            }

            data.learningSessions = [
                LearningSession(date: DateKit.adding(days: -1, to: Date()), minutes: 45, subjectID: data.subjects[min(1, data.subjects.count - 1)].id, note: "Subnetting geübt", source: "Karteikarten"),
                LearningSession(date: DateKit.adding(days: -3, to: Date()), minutes: 30, subjectID: data.subjects[min(5, data.subjects.count - 1)].id, note: "Normalformen wiederholt")
            ]

            let milestones = [
                Milestone(title: "Ausbildungsbeginn", date: training.startDate, kind: .milestone, isDone: true, note: "Erster Tag im Betrieb"),
                Milestone(title: "Zwischenprüfung", date: DateKit.adding(months: 18, to: training.startDate), kind: .exam),
                Milestone(title: "Abschlussprüfung Teil 2", date: training.endDate, kind: .exam)
            ]
            data.milestones = milestones

            data.knowledgeArticles = [
                KnowledgeArticle(
                    title: "Subnetting in 5 Schritten",
                    categoryID: data.knowledgeCategories.first(where: { $0.name == "Subnetting" })?.id,
                    subjectID: data.subjects[min(1, data.subjects.count - 1)].id,
                    body: "## Vorgehen\n1. Präfix bestimmen\n2. Blockgröße berechnen\n3. Netzadresse bilden\n4. Broadcast ermitteln\n5. Hostbereich ableiten\n\n**Merke:** Blockgröße = 2^(32 − Präfix).",
                    tags: ["grundlagen"],
                    isFavorite: true
                ),
                KnowledgeArticle(
                    title: "DHCP – DORA",
                    categoryID: data.knowledgeCategories.first(where: { $0.name == "DNS & DHCP" })?.id,
                    body: "Discover → Offer → Request → Acknowledge.\n\nDer DHCP-Server verteilt IP-Adresse, Subnetzmaske, Gateway und DNS-Server.",
                    tags: ["dhcp"]
                )
            ]

            data.notices = [
                Notice(title: "Willkommen bei SCHULWERK", body: "Dies ist eine Beispielkonfiguration. Alle Daten lassen sich bearbeiten oder über Einstellungen zurücksetzen.", isPinned: true)
            ]

            data.activities = [
                Activity(date: Date(), text: "Beispielkonfiguration geladen", symbol: "sparkles")
            ]
        }

        data.settings.showPercentGrades = true
        return data
    }
}
