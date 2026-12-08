import SwiftUI

struct OnboardingView: View {
    @Environment(SchoolStore.self) private var store
    @Environment(AppState.self) private var app

    @State private var step = 0
    @State private var profile = StudentProfile()
    @State private var company = ""
    @State private var startDate = OnboardingView.defaultStart
    @State private var endDate = OnboardingView.defaultEnd
    @State private var weekdays: Set<Int> = [2, 4]
    @State private var selectedSubjects = Set(DefaultCatalog.fisSubjects.map(\.code))
    @State private var includeSample = false
    @State private var enableNotifications = true
    @State private var isFinishing = false

    private static var defaultStart: Date {
        let calendar = DateKit.calendar
        let year = calendar.component(.year, from: Date())
        let month = calendar.component(.month, from: Date())
        let startYear = month >= 8 ? year : year - 1
        return calendar.date(from: DateComponents(year: startYear, month: 8, day: 1)) ?? Date()
    }

    private static var defaultEnd: Date {
        DateKit.adding(months: 36, to: defaultStart)
    }

    var body: some View {
        HStack(spacing: 0) {
            hero
                .frame(width: 300)
            VStack(spacing: 0) {
                header
                Divider().opacity(0.5)
                ScrollView {
                    content
                        .padding(SWSpacing.xl)
                }
                Divider().opacity(0.5)
                footer
            }
            .background(Color.swCanvas)
        }
        .frame(width: 880, height: 620)
    }

    private var hero: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: "#1E2A5A"), Color(hex: "#3C4B8C"), Color(hex: "#5B8DEF").opacity(0.9)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Circle()
                .fill(Color.white.opacity(0.06))
                .frame(width: 320)
                .offset(x: 130, y: -190)
            Circle()
                .fill(Color.white.opacity(0.05))
                .frame(width: 240)
                .offset(x: -140, y: 210)
            VStack(alignment: .leading, spacing: SWSpacing.md) {
                Spacer()
                Image(systemName: "graduationcap.fill")
                    .font(.system(size: 40, weight: .medium))
                    .foregroundStyle(.white)
                Text("SCHULWERK")
                    .font(.system(size: 30, weight: .bold))
                    .tracking(2)
                    .foregroundStyle(.white)
                Text("Deine Berufsschulzentrale für die Ausbildung zum Fachinformatiker für Systemintegration.")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.78))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                VStack(alignment: .leading, spacing: 7) {
                    heroFeature("calendar", "Stundenplan & Schulwochen")
                    heroFeature("checklist", "Aufgaben, Prüfungen, Noten")
                    heroFeature("rectangle.on.rectangle.angled", "Karteikarten & Lernplaner")
                    heroFeature("shield.lefthalf.filled", "Alles lokal auf deinem Mac")
                }
                Spacer()
                Text("Version 1.1.0")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.45))
            }
            .padding(SWSpacing.xl)
        }
        .clipped()
    }

    private func heroFeature(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white.opacity(0.8))
                .frame(width: 16)
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.75))
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(stepTitle)
                    .font(SWFont.pageTitle)
                Text(stepSubtitle)
                    .font(SWFont.secondary)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text("Schritt \(step + 1) von 3")
                .font(SWFont.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, SWSpacing.xl)
        .padding(.vertical, SWSpacing.md)
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case 0: profileStep
        case 1: trainingStep
        default: schoolStep
        }
    }

    private var profileStep: some View {
        VStack(alignment: .leading, spacing: SWSpacing.lg) {
            SWCard("Persönliche Daten") {
                VStack(spacing: SWSpacing.sm) {
                    field("Vorname", text: $profile.firstName, placeholder: "z. B. Jonas")
                    field("Nachname", text: $profile.lastName, placeholder: "z. B. Weber")
                    field("Berufsschule", text: $profile.schoolName, placeholder: "Name der Schule")
                    field("Klasse", text: $profile.className, placeholder: "z. B. FISI 12a")
                }
            }
            SWCard("Ausbildung") {
                VStack(spacing: SWSpacing.sm) {
                    field("Ausbildungsbetrieb", text: $company, placeholder: "Name des Betriebs")
                    field("Ausbildungsberuf", text: $profile.program, placeholder: "Fachinformatiker für Systemintegration")
                }
            }
            HStack(spacing: SWSpacing.xs) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 9))
                Text("Alle Angaben bleiben ausschließlich auf diesem Mac.")
            }
            .font(SWFont.caption)
            .foregroundStyle(.tertiary)
        }
    }

    private var trainingStep: some View {
        VStack(alignment: .leading, spacing: SWSpacing.lg) {
            SWCard("Ausbildungszeitraum") {
                VStack(spacing: SWSpacing.sm) {
                    HStack {
                        Text("Beginn")
                            .font(SWFont.body)
                        Spacer()
                        DatePicker("", selection: $startDate, displayedComponents: .date)
                            .labelsHidden()
                    }
                    HStack {
                        Text("Voraussichtliches Ende")
                            .font(SWFont.body)
                        Spacer()
                        DatePicker("", selection: $endDate, in: startDate..., displayedComponents: .date)
                            .labelsHidden()
                    }
                    HStack {
                        Text("Dauer")
                            .font(SWFont.body)
                        Spacer()
                        let months = max(1, DateKit.daysBetween(startDate, endDate) / 30)
                        Text("\(months / 12) Jahre, \(months % 12) Monate")
                            .font(SWFont.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            SWCard("Berufsschultage (optional)") {
                VStack(alignment: .leading, spacing: SWSpacing.sm) {
                    Text("Feste Wochentage sind optional. Sobald WebUntis verbunden ist, übernimmt SCHULWERK Berufsschultage und Blöcke automatisch aus dem Stundenplan.")
                        .font(SWFont.secondary)
                        .foregroundStyle(.secondary)
                    HStack(spacing: SWSpacing.xs) {
                        ForEach(1...5, id: \.self) { day in
                            Button {
                                if weekdays.contains(day) {
                                    weekdays.remove(day)
                                } else {
                                    weekdays.insert(day)
                                }
                            } label: {
                                Text(DateKit.weekdayShort(day))
                                    .font(.system(size: 12, weight: .semibold))
                                    .frame(width: 38, height: 32)
                                    .foregroundStyle(weekdays.contains(day) ? Color.white : Color.primary)
                                    .background(weekdays.contains(day) ? store.accentColor : Color.swSurface, in: RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: SWRadius.sm, style: .continuous).strokeBorder(weekdays.contains(day) ? Color.clear : Color.swStroke))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Text("Bei Blockunterricht kannst du alle Tage abwählen – WebUntis liefert dann die echten Schultage. Ferien und Feiertage pflegst du später unter „Ferien & Feiertage“.")
                        .font(SWFont.tiny)
                        .foregroundStyle(.tertiary)
                }
            }

            SWCard("Benachrichtigungen") {
                Toggle("Erinnerungen an Prüfungen, Aufgaben und Berufsschultage", isOn: $enableNotifications)
                    .toggleStyle(.switch)
                    .font(SWFont.body)
            }
        }
    }

    private var schoolStep: some View {
        VStack(alignment: .leading, spacing: SWSpacing.lg) {
            SWCard("Fächer") {
                VStack(alignment: .leading, spacing: SWSpacing.sm) {
                    Text("Wähle deine Fächer aus. Du kannst sie später jederzeit ergänzen.")
                        .font(SWFont.secondary)
                        .foregroundStyle(.secondary)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: SWSpacing.xs)], alignment: .leading, spacing: SWSpacing.xs) {
                        ForEach(DefaultCatalog.fisSubjects) { seed in
                            Button {
                                if selectedSubjects.contains(seed.code) {
                                    selectedSubjects.remove(seed.code)
                                } else {
                                    selectedSubjects.insert(seed.code)
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: selectedSubjects.contains(seed.code) ? "checkmark.circle.fill" : "circle")
                                        .font(.system(size: 11))
                                        .foregroundStyle(selectedSubjects.contains(seed.code) ? store.accentColor : Color.secondary)
                                    Text(seed.name)
                                        .font(.system(size: 11))
                                        .lineLimit(1)
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            SWCard("Start") {
                VStack(alignment: .leading, spacing: SWSpacing.sm) {
                    Toggle("Mit klar gekennzeichneten Beispieldaten starten", isOn: $includeSample)
                        .toggleStyle(.switch)
                        .font(SWFont.body)
                    Text(includeSample
                         ? "Beispieldaten zeigen die App mit Stundenplan, Noten, Aufgaben und Karteikarten. Du kannst sie jederzeit zurücksetzen."
                         : "SCHULWERK startet leer. Fächer und Berufsschulhalbjahre werden aus deinen Angaben angelegt; die Lehrjahre ergeben sich aus dem Ausbildungsbeginn.")
                        .font(SWFont.caption)
                        .foregroundStyle(.secondary)
                }
            }
            HStack(spacing: SWSpacing.xs) {
                Image(systemName: "externaldrive.fill")
                    .font(.system(size: 9))
                Text("Die Daten werden als lokale Datei gespeichert und automatisch gesichert.")
            }
            .font(SWFont.caption)
            .foregroundStyle(.tertiary)
        }
    }

    private var footer: some View {
        HStack {
            if step > 0 {
                Button("Zurück") {
                    withAnimation(.easeInOut(duration: 0.2)) { step -= 1 }
                }
                .buttonStyle(SWSecondaryButtonStyle())
            }
            Spacer()
            if step < 2 {
                Button("Weiter") {
                    withAnimation(.easeInOut(duration: 0.2)) { step += 1 }
                }
                .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
                .keyboardShortcut(.defaultAction)
            } else {
                Button(isFinishing ? "Wird eingerichtet …" : "SCHULWERK starten") {
                    finish()
                }
                .buttonStyle(SWPrimaryButtonStyle(tint: store.accentColor))
                .keyboardShortcut(.defaultAction)
                .disabled(isFinishing || selectedSubjects.isEmpty && !includeSample)
            }
        }
        .padding(.horizontal, SWSpacing.xl)
        .padding(.vertical, SWSpacing.md)
    }

    private var stepTitle: String {
        switch step {
        case 0: return "Willkommen"
        case 1: return "Deine Ausbildung"
        default: return "Dein Unterricht"
        }
    }

    private var stepSubtitle: String {
        switch step {
        case 0: return "Ein paar Angaben für den Start."
        case 1: return "Ausbildungszeitraum festlegen – die Lehrjahre werden daraus berechnet."
        default: return "Fächer wählen und loslegen."
        }
    }

    private func field(_ title: String, text: Binding<String>, placeholder: String) -> some View {
        HStack(spacing: SWSpacing.md) {
            Text(title)
                .font(SWFont.body)
                .frame(width: 150, alignment: .leading)
            TextField(placeholder, text: text)
                .textFieldStyle(.plain)
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(Color.swSurfaceAlt, in: RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: SWRadius.xs, style: .continuous).strokeBorder(Color.swStroke))
        }
    }

    private func finish() {
        isFinishing = true
        var settings = store.data.settings
        settings.hasCompletedOnboarding = true
        settings.schoolWeekdays = weekdays.sorted()
        settings.notificationsEnabled = enableNotifications
        settings.appearance = .system

        var student = profile
        student.firstName = student.firstName.trimmingCharacters(in: .whitespaces)
        student.lastName = student.lastName.trimmingCharacters(in: .whitespaces)
        let training = TrainingInfo(company: company, startDate: startDate, endDate: endDate)
        let seeds = DefaultCatalog.fisSubjects.filter { selectedSubjects.contains($0.code) }

        var newData: SchoolData
        if includeSample {
            newData = SampleData.make(student: student, training: training, weekdays: weekdays.sorted(), subjectSeeds: seeds)
        } else {
            newData = SchoolData()
            newData.student = student
            newData.training = training
            newData.settings = settings
            newData.terms = DefaultCatalog.terms(around: startDate)
            newData.settings.activeTermID = DefaultCatalog.currentTerm(from: newData.terms)?.id
            newData.subjects = DefaultCatalog.makeSubjects(seeds: seeds)
            newData.knowledgeCategories = DefaultCatalog.makeKnowledgeCategories()
            newData.activeClass = SchoolClass(
                name: student.className.isEmpty ? "Meine Klasse" : student.className,
                schoolYear: DefaultCatalog.terms(around: startDate).first?.name.components(separatedBy: " ").dropFirst(2).joined(separator: " ") ?? "",
                program: student.program
            )
            newData.milestones = [
                Milestone(title: "Ausbildungsbeginn", date: startDate, kind: .milestone, isDone: startDate <= Date()),
                Milestone(title: "Zwischenprüfung", date: DateKit.adding(months: 18, to: startDate), kind: .exam),
                Milestone(title: "Abschlussprüfung", date: endDate, kind: .exam)
            ]
            newData.activities = [Activity(text: "SCHULWERK eingerichtet", symbol: "sparkles")]
        }
        newData.settings.hasCompletedOnboarding = true
        newData.settings.schoolWeekdays = weekdays.sorted()
        newData.settings.notificationsEnabled = enableNotifications
        if includeSample {
            newData.settings.appearance = settings.appearance
        }

        store.data = newData
        store.saveImmediately()
        if enableNotifications {
            Task {
                _ = await NotificationCenterService.shared.requestAuthorization()
                NotificationCenterService.shared.reschedule(store: store)
            }
        }
        app.showToast("Willkommen bei SCHULWERK")
        isFinishing = false
    }
}
