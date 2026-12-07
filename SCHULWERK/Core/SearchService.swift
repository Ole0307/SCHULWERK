import Foundation

struct SearchHit: Identifiable, Hashable {
    let id: String
    let title: String
    let subtitle: String
    let section: AppSection
    let symbol: String
    let subjectID: UUID?
    let itemID: UUID?
    let score: Int
}

enum SearchService {
    static func search(_ query: String, store: SchoolStore, limit: Int = 60) -> [SearchHit] {
        let tokens = query
            .lowercased()
            .split(whereSeparator: { $0.isWhitespace })
            .map(String.init)
            .filter { !$0.isEmpty }
        guard !tokens.isEmpty else { return [] }

        var hits: [SearchHit] = []

        func add(_ id: String, _ title: String, _ subtitle: String, _ section: AppSection, _ symbol: String, subjectID: UUID? = nil, itemID: UUID? = nil, fields: [String], titlePrefixBonus: Bool = false) {
            guard !title.isEmpty else { return }
            var score = 0
            let loweredTitle = title.lowercased()
            for token in tokens {
                var tokenScore = 0
                if loweredTitle == token { tokenScore = 120 }
                else if loweredTitle.hasPrefix(token) { tokenScore = 90 }
                else if loweredTitle.contains(token) { tokenScore = 60 }
                for field in fields {
                    if field.lowercased().contains(token) {
                        tokenScore = max(tokenScore, 22)
                    }
                }
                guard tokenScore > 0 else { return }
                score += tokenScore
            }
            if titlePrefixBonus && loweredTitle.hasPrefix(tokens[0]) { score += 15 }
            hits.append(SearchHit(
                id: id,
                title: title,
                subtitle: subtitle,
                section: section,
                symbol: symbol,
                subjectID: subjectID,
                itemID: itemID,
                score: score
            ))
        }

        for note in store.data.notes {
            add("note-\(note.id)", note.title, note.folder + " · " + DateKit.format(note.updatedAt, choice: .ddMMyyyy),
                .notes, "note.text", subjectID: note.subjectID, itemID: note.id,
                fields: [note.body, note.tags.joined(separator: " "), store.subjectName(note.subjectID)])
        }

        for subject in store.data.subjects {
            add("subject-\(subject.id)", subject.name, subject.shortCode + (subject.details.isEmpty ? "" : " · " + subject.details),
                .subjects, "book.closed.fill", subjectID: subject.id, itemID: subject.id,
                fields: [subject.shortCode, subject.details, subject.topics.joined(separator: " ")])
        }

        for task in store.data.assignments {
            add("task-\(task.id)", task.title,
                task.kind.title + (task.dueDate.map { " · " + DateKit.relativeShort($0) } ?? ""),
                task.isHomework ? .homework : .tasks, task.isHomework ? "pencil.and.list.clipboard" : "checklist",
                subjectID: task.subjectID, itemID: task.id,
                fields: [task.details, task.submissionNote, store.subjectName(task.subjectID)])
        }

        for exam in store.data.exams {
            add("exam-\(exam.id)", exam.title,
                exam.kind.title + " · " + DateKit.format(exam.date, choice: .ddMMyyyy),
                .exams, "doc.text.magnifyingglass", subjectID: exam.subjectID, itemID: exam.id,
                fields: [exam.topics, exam.notes, exam.preparation, store.subjectName(exam.subjectID)])
        }

        for document in store.data.documents {
            add("document-\(document.id)", document.title,
                document.kind.title + " · " + document.category,
                .documents, document.kind.symbol, subjectID: document.subjectID, itemID: document.id,
                fields: [document.extractedText, document.tags.joined(separator: " "), document.originalName])
        }

        for entry in store.data.classBook {
            add("classbook-\(entry.id)", store.subjectName(entry.subjectID) + " · " + DateKit.format(entry.date, choice: .ddMMyyyy),
                entry.topics.isEmpty ? "Klassenheft" : entry.topics,
                .classBook, "text.book.closed.fill", subjectID: entry.subjectID, itemID: entry.id,
                fields: [entry.topics, entry.exercises, entry.homework, entry.specialEvents, entry.missedContent])
        }

        for deck in store.data.decks {
            for card in deck.cards {
                add("card-\(card.id)", card.front, "Karteikarte · " + deck.name,
                    .flashcards, "rectangle.on.rectangle.angled", subjectID: deck.subjectID, itemID: deck.id,
                    fields: [card.back])
            }
        }

        for article in store.data.knowledgeArticles {
            let category = store.data.knowledgeCategories.first(where: { $0.id == article.categoryID })?.name ?? "Wissen"
            add("knowledge-\(article.id)", article.title, category,
                .knowledge, "books.vertical.fill", subjectID: article.subjectID, itemID: article.id,
                fields: [article.body, article.tags.joined(separator: " ")])
        }

        for teacher in store.data.teachers {
            add("teacher-\(teacher.id)", teacher.name, "Lehrkraft",
                .teachers, "person.2.fill", itemID: teacher.id,
                fields: [teacher.shortCode, teacher.email, teacher.notes])
        }

        for event in store.data.events {
            add("event-\(event.id)", event.title, DateKit.format(event.date, choice: .ddMMyyyy),
                .calendar, "calendar", subjectID: event.subjectID, itemID: event.id,
                fields: [event.note, event.kind.title])
        }

        for holiday in store.data.holidays {
            add("holiday-\(holiday.id)", holiday.name, holiday.kind.title,
                .holidays, holiday.kind.symbol, itemID: holiday.id,
                fields: [holiday.note])
        }

        return Array(hits.sorted { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score > rhs.score }
            return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
        }.prefix(limit))
    }
}
