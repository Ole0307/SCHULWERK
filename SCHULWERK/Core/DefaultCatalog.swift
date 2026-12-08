import Foundation

enum DefaultCatalog {
    struct SubjectSeed: Identifiable, Hashable {
        var id: String { code }
        let name: String
        let code: String
    }

    static let fisSubjects: [SubjectSeed] = [
        SubjectSeed(name: "IT-Systeme", code: "ITS"),
        SubjectSeed(name: "Netzwerktechnik", code: "NWT"),
        SubjectSeed(name: "Anwendungsentwicklung", code: "AE"),
        SubjectSeed(name: "IT-Sicherheit", code: "ITSEC"),
        SubjectSeed(name: "Betriebssysteme & Linux", code: "BS"),
        SubjectSeed(name: "Datenbanken", code: "DB"),
        SubjectSeed(name: "Wirtschafts- & Sozialkunde", code: "WiSo"),
        SubjectSeed(name: "Deutsch / Kommunikation", code: "D"),
        SubjectSeed(name: "Englisch", code: "E"),
        SubjectSeed(name: "Mathematik", code: "M"),
        SubjectSeed(name: "Projektmanagement", code: "PM"),
        SubjectSeed(name: "Politik / Gesellschaft", code: "POL")
    ]

    static let knowledgeCategories: [(name: String, symbol: String, colorIndex: Int)] = [
        ("Netzwerktechnik", "network", 0),
        ("IPv4 & IPv6", "globe", 6),
        ("Subnetting", "square.grid.3x3", 1),
        ("Routing", "arrow.triangle.branch", 2),
        ("Switching", "arrow.left.arrow.right", 3),
        ("VLAN", "rectangle.3.group", 4),
        ("DNS & DHCP", "server.rack", 5),
        ("Active Directory", "person.3.sequence", 7),
        ("Linux", "terminal", 8),
        ("Windows Server", "desktopcomputer", 0),
        ("Virtualisierung", "square.stack.3d.up", 1),
        ("IT-Sicherheit", "lock.shield", 9),
        ("Firewalls", "shield.lefthalf.filled", 2),
        ("Cloud Computing", "cloud", 6),
        ("Datenbanken", "cylinder.split.1x2", 4),
        ("IT-Service-Management", "ticket", 3),
        ("Projektmanagement", "list.bullet.rectangle", 5),
        ("Elektrotechnik", "bolt", 8),
        ("Wirtschaft & Sozialkunde", "building.columns", 7)
    ]

    /// Zwei Berufsschulhalbjahre rund um den Stichtag (Schuljahr ab August).
    /// Die Ausbildungsstruktur selbst basiert auf Lehrjahren.
    static func terms(around date: Date = Date(), existingIDs: [UUID] = []) -> [SchoolTerm] {
        let calendar = DateKit.calendar
        let year = calendar.component(.year, from: date)
        let month = calendar.component(.month, from: date)
        let startYear = month >= 8 ? year : year - 1
        func makeDate(_ year: Int, _ month: Int, _ day: Int) -> Date {
            calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? date
        }
        let first = SchoolTerm(
            name: "1. Berufsschulhalbjahr \(startYear)/\(startYear + 1)",
            start: makeDate(startYear, 8, 1),
            end: makeDate(startYear + 1, 1, 31)
        )
        let second = SchoolTerm(
            name: "2. Berufsschulhalbjahr \(startYear)/\(startYear + 1)",
            start: makeDate(startYear + 1, 2, 1),
            end: makeDate(startYear + 1, 7, 31)
        )
        return [first, second]
    }

    static func currentTerm(from terms: [SchoolTerm], on date: Date = Date()) -> SchoolTerm? {
        terms.first { $0.contains(date) } ?? terms.last
    }

    static func makeSubjects(seeds: [SubjectSeed]) -> [Subject] {
        seeds.enumerated().map { index, seed in
            Subject(
                name: seed.name,
                shortCode: seed.code,
                colorHex: SubjectPalette.next(for: index),
                sortIndex: index
            )
        }
    }

    static func makeKnowledgeCategories() -> [KnowledgeCategory] {
        knowledgeCategories.enumerated().map { index, seed in
            KnowledgeCategory(
                name: seed.name,
                symbol: seed.symbol,
                colorHex: SubjectPalette.next(for: seed.colorIndex),
                sortIndex: index
            )
        }
    }
}
