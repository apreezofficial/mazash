import Foundation
import SwiftData

struct BibleBook: Codable, Hashable, Identifiable {
    var id: String { abbrev }
    let abbrev: String
    let name: String
    let testament: String
    let chapters: [[String]]

    var chapterCount: Int { chapters.count }

    func verses(inChapter chapter: Int) -> [BibleVerse] {
        guard chapter >= 1 && chapter <= chapters.count else { return [] }
        let theme = abs(name.hashValue) % 8
        let category = BibleBook.defaultCategory(for: name, testament: testament)
        return chapters[chapter - 1].enumerated().map { index, text in
            BibleVerse(
                id: "\(abbrev)-\(chapter)-\(index + 1)",
                book: name,
                chapter: chapter,
                verse: index + 1,
                testament: testament,
                category: category,
                translation: "KJV",
                text: text,
                themeIndex: theme
            )
        }
    }

    static func defaultCategory(for book: String, testament: String) -> String {
        switch book {
        case "Psalms", "Song of Solomon": return "Praise"
        case "Proverbs", "Ecclesiastes", "James": return "Wisdom"
        case "Isaiah", "Jeremiah", "Revelation", "Romans": return "Hope"
        case "John", "1 John", "1 Corinthians", "Galatians": return "Love"
        case "Joshua", "Ephesians", "Philippians", "2 Timothy": return "Strength"
        case "Matthew", "Mark", "Luke", "Hebrews": return "Faith"
        default: return testament == "Old" ? "Guidance" : "Peace"
        }
    }
}

struct BibleVerse: Codable, Hashable, Identifiable {
    let id: String
    let book: String
    let chapter: Int
    let verse: Int
    let testament: String
    let category: String
    let translation: String
    let text: String
    let themeIndex: Int

    var reference: String {
        "\(book) \(chapter):\(verse)"
    }
}

struct ChapterDestination: Identifiable, Hashable {
    var id: String { "\(book.id)-\(chapter)" }
    let book: BibleBook
    let chapter: Int
}

struct PassageDestination: Identifiable, Hashable {
    var id: String { "\(book.id)-\(chapter)-\(startVerse)-\(endVerse)" }
    let book: BibleBook
    let chapter: Int
    let startVerse: Int
    let endVerse: Int
    let translation: BibleAPIService.Translation

    var reference: String {
        startVerse == endVerse
            ? "\(book.name) \(chapter):\(startVerse)"
            : "\(book.name) \(chapter):\(startVerse)-\(endVerse)"
    }

    var verses: [BibleVerse] {
        let all = book.verses(inChapter: chapter)
        guard !all.isEmpty else { return [] }
        let lo = max(1, min(startVerse, all.count))
        let hi = max(lo, min(endVerse, all.count))
        return Array(all[(lo - 1)..<hi])
    }
}

struct VerseMatch: Identifiable, Hashable {
    var id: String { verse.id }
    let verse: BibleVerse
    let confidence: Double
    let matchedQuery: String
    var aiExplanation: String? = nil

    var confidencePercent: Int {
        Int((min(max(confidence, 0), 1) * 100).rounded())
    }
}

struct VerseNote: Codable, Hashable, Identifiable {
    var id = UUID()
    var text: String
    var date: Date = .now
}

@Model
final class IdentifiedVerse {
    var verseId: String
    var book: String
    var chapter: Int
    var verseNumber: Int
    var testament: String
    var category: String
    var translation: String
    var text: String
    var heardSnippet: String
    var confidence: Double
    var identifiedAt: Date
    var isSaved: Bool
    var themeIndex: Int
    var notes: [VerseNote] = []

    init(
        verse: BibleVerse,
        heardSnippet: String = "",
        confidence: Double = 1.0,
        identifiedAt: Date = .now,
        isSaved: Bool = false
    ) {
        self.verseId = verse.id
        self.book = verse.book
        self.chapter = verse.chapter
        self.verseNumber = verse.verse
        self.testament = verse.testament
        self.category = verse.category
        self.translation = verse.translation
        self.text = verse.text
        self.heardSnippet = heardSnippet
        self.confidence = confidence
        self.identifiedAt = identifiedAt
        self.isSaved = isSaved
        self.themeIndex = verse.themeIndex
    }

    var reference: String {
        "\(book) \(chapter):\(verseNumber)"
    }

    var confidencePercent: Int {
        Int((min(max(confidence, 0), 1) * 100).rounded())
    }
}

@Model
final class SermonNote {
    var title: String
    var speaker: String
    var date: Date
    var body: String
    var attachedVerses: [String] = []
    var themeIndex: Int = 0

    init(
        title: String = "",
        speaker: String = "",
        date: Date = .now,
        body: String = "",
        attachedVerses: [String] = [],
        themeIndex: Int = 0
    ) {
        self.title = title
        self.speaker = speaker
        self.date = date
        self.body = body
        self.attachedVerses = attachedVerses
        self.themeIndex = themeIndex
    }
}

enum MazashStats {
    struct DailyCount: Identifiable {
        let day: Date
        let count: Int
        var id: Date { day }
    }

    static func dailyCounts(_ dates: [Date], days: Int = 7, calendar: Calendar = .current, now: Date = .now) -> [DailyCount] {
        let today = calendar.startOfDay(for: now)
        let buckets = Dictionary(grouping: dates) { calendar.startOfDay(for: $0) }
        return (0..<days).reversed().compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { return nil }
            return DailyCount(day: day, count: buckets[day]?.count ?? 0)
        }
    }

    static func currentStreak(_ dates: [Date], calendar: Calendar = .current, now: Date = .now) -> Int {
        let uniqueDays = Set(dates.map { calendar.startOfDay(for: $0) })
        var cursor = calendar.startOfDay(for: now)
        if !uniqueDays.contains(cursor) {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: cursor),
                  uniqueDays.contains(yesterday) else { return 0 }
            cursor = yesterday
        }
        var streak = 0
        while uniqueDays.contains(cursor) {
            streak += 1
            guard let prev = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = prev
        }
        return streak
    }
}
