import Foundation

enum VerseCorpus {
    static let shared: [BibleVerse] = loadBundledVerses()

    static func loadBundledVerses(bundle: Bundle = .main) -> [BibleVerse] {
        let candidates: [URL?] = [
            bundle.url(forResource: "verses", withExtension: "json"),
            bundle.url(forResource: "verses", withExtension: "json", subdirectory: "Resources")
        ]
        for url in candidates.compactMap({ $0 }) {
            if let data = try? Data(contentsOf: url),
               let decoded = try? JSONDecoder().decode([BibleVerse].self, from: data),
               !decoded.isEmpty {
                return decoded
            }
        }
        return fallbackVerses
    }

    static let demoSamples: [(label: String, spoken: String)] = [
        ("Sermon clip · Psalm 23", "The Lord is my shepherd I shall not want"),
        ("Worship clip · John 3:16", "For God so loved the world that he gave his only begotten son"),
        ("Encouragement · Philippians 4:13", "I can do all things through Christ who strengthens me"),
        ("Devotional · Jeremiah 29:11", "For I know the thoughts that I think toward you thoughts of peace"),
        ("Prayer · Isaiah 40:31", "They that wait upon the Lord shall renew their strength and mount up with wings as eagles")
    ]

    private static let fallbackVerses: [BibleVerse] = [
        BibleVerse(
            id: "ps-23-1",
            book: "Psalms",
            chapter: 23,
            verse: 1,
            testament: "Old",
            category: "Peace",
            translation: "KJV",
            text: "The LORD is my shepherd; I shall not want.",
            themeIndex: 1
        ),
        BibleVerse(
            id: "john-3-16",
            book: "John",
            chapter: 3,
            verse: 16,
            testament: "New",
            category: "Love",
            translation: "KJV",
            text: "For God so loved the world, that he gave his only begotten Son, that whosoever believeth in him should not perish, but have everlasting life.",
            themeIndex: 3
        ),
        BibleVerse(
            id: "phil-4-13",
            book: "Philippians",
            chapter: 4,
            verse: 13,
            testament: "New",
            category: "Strength",
            translation: "KJV",
            text: "I can do all things through Christ which strengtheneth me.",
            themeIndex: 2
        )
    ]
}
