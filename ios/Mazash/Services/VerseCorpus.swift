import Foundation

/// Loads the bundled open-source full KJV Bible (66 books, 31,102 verses)
/// and provides a fast shared VerseMatcher instance.
final class BibleLibrary: ObservableObject {
    static let shared = BibleLibrary()

    @Published private(set) var books: [BibleBook] = []
    @Published private(set) var verses: [BibleVerse] = []
    @Published private(set) var matcher: VerseMatcher
    @Published private(set) var isFullBibleReady = false

    private init() {
        let starter = VerseCorpus.loadStarterVerses()
        self.verses = starter
        self.matcher = VerseMatcher(verses: starter)
        loadFullBibleInBackground()
    }

    func loadFullBibleInBackground(bundle: Bundle = .main) {
        DispatchQueue.global(qos: .userInitiated).async {
            let loadedBooks = VerseCorpus.loadFullBibleBooks(bundle: bundle)
            guard !loadedBooks.isEmpty else { return }

            var allVerses: [BibleVerse] = []
            allVerses.reserveCapacity(31_200)
            for book in loadedBooks {
                for chapterNumber in 1...book.chapters.count {
                    allVerses.append(contentsOf: book.verses(inChapter: chapterNumber))
                }
            }
            let fullMatcher = VerseMatcher(verses: allVerses)

            DispatchQueue.main.async {
                self.books = loadedBooks
                self.verses = allVerses
                self.matcher = fullMatcher
                self.isFullBibleReady = true
            }
        }
    }
}

enum VerseCorpus {
    static let shared: [BibleVerse] = loadStarterVerses()

    static func loadFullBibleBooks(bundle: Bundle = .main) -> [BibleBook] {
        let candidates: [URL?] = [
            bundle.url(forResource: "kjv_bible", withExtension: "json"),
            bundle.url(forResource: "kjv_bible", withExtension: "json", subdirectory: "Resources")
        ]
        for url in candidates.compactMap({ $0 }) {
            if let data = try? Data(contentsOf: url),
               let decoded = try? JSONDecoder().decode([BibleBook].self, from: data),
               !decoded.isEmpty {
                return decoded
            }
        }
        return []
    }

    static func loadStarterVerses(bundle: Bundle = .main) -> [BibleVerse] {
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
        ("Sermon clip · Psalm 23:1", "The Lord is my shepherd I shall not want"),
        ("Worship clip · John 3:16", "For God so loved the world that he gave his only begotten son"),
        ("Encouragement · Philippians 4:13", "I can do all things through Christ who strengthens me"),
        ("Devotional · Jeremiah 29:11", "For I know the thoughts that I think toward you thoughts of peace"),
        ("Prayer · Isaiah 40:31", "They that wait upon the Lord shall renew their strength and mount up with wings as eagles"),
        ("Gospel · Matthew 11:28", "Come unto me all ye that labour and are heavy laden and I will give you rest"),
        ("Epistle · Romans 8:28", "All things work together for good to them that love God")
    ]

    private static let fallbackVerses: [BibleVerse] = [
        BibleVerse(id: "ps-23-1", book: "Psalms", chapter: 23, verse: 1, testament: "Old", category: "Peace", translation: "KJV", text: "The LORD is my shepherd; I shall not want.", themeIndex: 1),
        BibleVerse(id: "john-3-16", book: "John", chapter: 3, verse: 16, testament: "New", category: "Love", translation: "KJV", text: "For God so loved the world, that he gave his only begotten Son, that whosoever believeth in him should not perish, but have everlasting life.", themeIndex: 3),
        BibleVerse(id: "phil-4-13", book: "Philippians", chapter: 4, verse: 13, testament: "New", category: "Strength", translation: "KJV", text: "I can do all things through Christ which strengtheneth me.", themeIndex: 2)
    ]
}
