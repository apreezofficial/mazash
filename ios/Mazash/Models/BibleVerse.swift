import Foundation
import SwiftData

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

struct VerseMatch: Identifiable, Hashable {
    var id: String { verse.id }
    let verse: BibleVerse
    let confidence: Double
    let matchedQuery: String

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
