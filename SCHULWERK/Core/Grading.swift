import Foundation

struct GradeStats {
    var average: Double?
    var count = 0
    var totalWeight: Double = 0
    var best: Grade?
    var worst: Grade?
    var trend: Double?
    var passRate: Double = 0
}

/// Notenberechnung nach deutschem System (1–6) inklusive Prozent- und
/// Punkteumrechnung. Alle Funktionen sind rein und damit gut testbar.
enum GradingEngine {
    // MARK: - Durchschnitt

    static func average(_ grades: [Grade], weighted: Bool = true) -> Double? {
        let relevant = grades.filter { $0.countsTowardAverage && (1.0...6.0).contains($0.value) }
        guard !relevant.isEmpty else { return nil }
        if weighted {
            let totalWeight = relevant.reduce(0) { $0 + max(0.01, $1.weight) }
            guard totalWeight > 0 else { return nil }
            return relevant.reduce(0) { $0 + $1.value * max(0.01, $1.weight) } / totalWeight
        }
        return relevant.reduce(0) { $0 + $1.value } / Double(relevant.count)
    }

    static func stats(_ grades: [Grade], weighted: Bool = true, passGrade: Double = 4.0) -> GradeStats {
        var stats = GradeStats()
        let relevant = grades.filter { $0.countsTowardAverage && (1.0...6.0).contains($0.value) }
        stats.count = relevant.count
        stats.totalWeight = relevant.reduce(0) { $0 + max(0.01, $1.weight) }
        stats.average = average(grades, weighted: weighted)
        stats.best = relevant.min { $0.value < $1.value }
        stats.worst = relevant.max { $0.value < $1.value }
        if !relevant.isEmpty {
            stats.passRate = Double(relevant.filter { $0.value <= passGrade }.count) / Double(relevant.count)
        }
        stats.trend = trend(relevant)
        return stats
    }

    /// Positiver Wert = Verbesserung (neuere Noten sind besser).
    static func trend(_ grades: [Grade]) -> Double? {
        let sorted = grades.sorted { $0.date < $1.date }
        guard sorted.count >= 2 else { return nil }
        let split = sorted.count / 2
        let older = Array(sorted.prefix(split))
        let newer = Array(sorted.suffix(from: split))
        guard !older.isEmpty, !newer.isEmpty else { return nil }
        let oldAverage = older.reduce(0) { $0 + $1.value } / Double(older.count)
        let newAverage = newer.reduce(0) { $0 + $1.value } / Double(newer.count)
        return oldAverage - newAverage
    }

    // MARK: - Umrechnung

    /// Prozent → deutsche Note anhand der üblichen IHK-Bänder:
    /// 100–92 % = 1, 91–81 % = 2, 80–67 % = 3, 66–50 % = 4,
    /// 49–30 % = 5, 29–0 % = 6.
    static func germanGrade(fromPercent percent: Double) -> Double {
        let p = min(100, max(0, percent))
        switch p {
        case 92...100: return 1.0
        case 81..<92: return 2.0
        case 67..<81: return 3.0
        case 50..<67: return 4.0
        case 30..<50: return 5.0
        default: return 6.0
        }
    }

    /// Deutsche Note → ungefährer Prozentwert (Mitte des jeweiligen Notenbands).
    static func percent(fromGermanGrade grade: Double) -> Double {
        let g = min(6, max(1, grade))
        switch g {
        case 1.0..<1.95: return 100 - (g - 1.0) / 0.95 * 8
        case 1.95..<2.95: return 91 - (g - 1.95) * 10
        case 2.95..<3.95: return 80 - (g - 2.95) * 13
        case 3.95..<4.95: return 66 - (g - 3.95) * 16
        default: return max(0, 49 - (g - 4.95) / 1.05 * 19)
        }
    }

    /// Kurze verbale Einordnung einer Note.
    static func verbal(_ grade: Double) -> String {
        switch grade {
        case ..<1.5: return "sehr gut"
        case 1.5..<2.5: return "gut"
        case 2.5..<3.5: return "befriedigend"
        case 3.5..<4.01: return "ausreichend"
        case 4.01..<5: return "mangelhaft"
        default: return "ungenügend"
        }
    }

    /// IHK-Punkteschlüssel (15 = sehr gut … 0 = ungenügend).
    static func points(fromGermanGrade grade: Double) -> Int {
        let g = min(6, max(1, grade))
        switch g {
        case 1.0..<1.15: return 15
        case 1.15..<1.5: return 14
        case 1.5..<1.85: return 13
        case 1.85..<2.15: return 12
        case 2.15..<2.5: return 11
        case 2.5..<2.85: return 10
        case 2.85..<3.15: return 9
        case 3.15..<3.5: return 8
        case 3.5..<3.85: return 7
        case 3.85..<4.15: return 6
        case 4.15..<4.5: return 5
        case 4.5..<4.85: return 4
        case 4.85..<5.15: return 3
        case 5.15..<5.5: return 2
        case 5.5..<5.85: return 1
        default: return 0
        }
    }

    static func germanGrade(fromPoints points: Int) -> Double {
        let table: [Double] = [5.8, 5.6, 5.4, 5.1, 4.8, 4.5, 4.2, 3.8, 3.5, 3.2, 2.8, 2.5, 2.2, 1.8, 1.4, 1.0]
        return table[min(15, max(0, points))]
    }

    static func display(_ grade: Double?, system: GradeSystem) -> String {
        guard let grade else { return "–" }
        switch system {
        case .german: return germanString(grade)
        case .points: return "\(points(fromGermanGrade: grade)) P."
        case .percent: return "\(Int(percent(fromGermanGrade: grade).rounded())) %"
        }
    }

    static func displayLong(_ grade: Double, system: GradeSystem) -> String {
        switch system {
        case .german: return "Note \(germanString(grade))"
        case .points: return "\(points(fromGermanGrade: grade)) Punkte"
        case .percent: return "\(Int(percent(fromGermanGrade: grade).rounded())) %"
        }
    }

    // MARK: - Prognose

    /// Note, die bei der Restgewichtung nötig wäre, um das Ziel zu erreichen.
    static func requiredGrade(currentAverage: Double, target: Double, currentWeight: Double, remainingWeight: Double) -> Double? {
        guard remainingWeight > 0 else { return nil }
        let required = (target * (currentWeight + remainingWeight) - currentAverage * currentWeight) / remainingWeight
        guard required >= 1.0, required <= 6.0 else { return nil }
        return required
    }

    static func projectedAverage(currentAverage: Double, currentWeight: Double, expectedRemainingGrade: Double, remainingWeight: Double) -> Double {
        let total = currentWeight + remainingWeight
        guard total > 0 else { return currentAverage }
        return (currentAverage * currentWeight + expectedRemainingGrade * remainingWeight) / total
    }

    /// Einfluss einer einzelnen Note auf den Durchschnitt (+ = verschlechtert).
    static func impact(of grade: Grade, in grades: [Grade]) -> Double? {
        guard grades.count > 1, let currentAverage = average(grades) else { return nil }
        guard let withoutAverage = average(grades.filter { $0.id != grade.id }) else { return nil }
        return currentAverage - withoutAverage
    }

    static func rounded(_ value: Double, places: Int = 1) -> Double {
        let factor = pow(10.0, Double(places))
        return (value * factor).rounded() / factor
    }

    static func roundToTenth(_ value: Double) -> Double { rounded(value, places: 1) }

    static func germanString(_ value: Double) -> String {
        String(format: "%.1f", value).replacingOccurrences(of: ".", with: ",")
    }
}
