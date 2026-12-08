import Foundation

/// Reine Statusübergänge für Hausaufgaben. Die View verwendet dieselben
/// Funktionen, damit Abgeben und Zurücknehmen ohne UI testbar bleiben.
enum HomeworkWorkflow {
    static func submitted(_ task: Assignment, at date: Date = Date()) -> Assignment {
        var updated = task
        updated.kind = .homework
        updated.status = .done
        updated.completedAt = date
        return updated
    }

    /// Nimmt die Abgabe zurück, ohne Titel, Beschreibung, Fach, Datum,
    /// Nachweis oder Anhänge zu verändern.
    static func reopened(_ task: Assignment) -> Assignment {
        var updated = task
        updated.kind = .homework
        updated.status = .open
        updated.completedAt = nil
        return updated
    }
}
