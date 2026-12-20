import Foundation

/// Parses spoken or typed Bible navigation commands including single verses, verse ranges, and chapters:
/// - "John 2:1-22", "john 2 :1-22..", "open John 2 verse 1 to 22"
/// - "open John 3.16", "open John 3:16 WEB", "open first Corinthians 13 4"
/// - "go to Psalm 23", "read Romans chapter 8"
enum VoiceCommandParser {
    enum Result: Equatable {
        case openVerse(verse: BibleVerse, translation: BibleAPIService.Translation)
        case openPassage(book: BibleBook, chapter: Int, startVerse: Int, endVerse: Int, translation: BibleAPIService.Translation)
        case openChapter(book: BibleBook, chapter: Int)
        case outOfRange(message: String)
    }

    static func parse(_ input: String, library: BibleLibrary) -> Result? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !library.books.isEmpty else { return nil }

        var working = trimmed
            .lowercased()
            .trimmingCharacters(in: CharacterSet(charactersIn: " .?!,;\"'"))

        // Strip optional leading voice command verbs
        let prefixes = [
            "please open ", "can you open ", "open up ", "open ",
            "go to ", "turn to ", "jump to ", "read me ", "read ",
            "show me ", "show ", "take me to "
        ]
        for prefix in prefixes {
            if working.hasPrefix(prefix) {
                working = String(working.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
                break
            }
        }

        // Detect optional trailing translation ("kjv", "web", "bbe", "asv")
        var requestedTranslation: BibleAPIService.Translation = .kjv
        let translationSuffixes: [(String, BibleAPIService.Translation)] = [
            (" king james version", .kjv), (" king james", .kjv), (" kjv", .kjv),
            (" world english bible", .web), (" web", .web),
            (" basic english", .bbe), (" bbe", .bbe),
            (" american standard", .asv), (" asv", .asv)
        ]
        for (suffix, trans) in translationSuffixes {
            if working.hasSuffix(suffix) {
                requestedTranslation = trans
                working = String(working.dropLast(suffix.count)).trimmingCharacters(in: .whitespaces)
                break
            }
        }

        // Normalize spoken ordinals, range words ("to", "through", "thru", en-dash), and separators
        working = working
            .replacingOccurrences(of: #"\bfirst\b|\b1st\b"#, with: "1", options: .regularExpression)
            .replacingOccurrences(of: #"\bsecond\b|\b2nd\b"#, with: "2", options: .regularExpression)
            .replacingOccurrences(of: #"\bthird\b|\b3rd\b"#, with: "3", options: .regularExpression)
            .replacingOccurrences(of: #"\bchapter\b"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\bverses?\b"#, with: ":", options: .regularExpression)
            .replacingOccurrences(of: #"\b(?:to|through|thru)\b|[–—]"#, with: "-", options: .regularExpression)
            .replacingOccurrences(of: #"\s*([:\.-])\s*"#, with: "$1", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: " .?!,;"))

        // Pattern 1: Verse Range — e.g. "john 2:1-22", "john 2.1-22", "john 2 1-22", "psalm 23:1-6"
        let rangePattern = #"^([1-3]?\s*[a-z]+(?:\s+of\s+[a-z]+)?)\s+(\d+)[\.:,\s](\d+)-(\d+)$"#
        if let match = firstMatch(pattern: rangePattern, in: working),
           let book = findBook(match[1], in: library.books),
           let chapter = Int(match[2]),
           let startV = Int(match[3]),
           let endV = Int(match[4]) {
            guard chapter >= 1 && chapter <= book.chapterCount else {
                return .outOfRange(message: "\(book.name) only has \(book.chapterCount) chapter\(book.chapterCount == 1 ? "" : "s").")
            }
            let chapterVerses = book.verses(inChapter: chapter)
            guard startV >= 1 && startV <= chapterVerses.count else {
                return .outOfRange(message: "\(book.name) \(chapter) only has \(chapterVerses.count) verses.")
            }
            let clampedEnd = max(startV, min(endV, chapterVerses.count))
            if startV == clampedEnd {
                return .openVerse(verse: chapterVerses[startV - 1], translation: requestedTranslation)
            }
            return .openPassage(
                book: book,
                chapter: chapter,
                startVerse: startV,
                endVerse: clampedEnd,
                translation: requestedTranslation
            )
        }

        // Pattern 2: Single Verse — e.g. "john 3:16", "john 3.16", "1 cor 13 4"
        let versePattern = #"^([1-3]?\s*[a-z]+(?:\s+of\s+[a-z]+)?)\s+(\d+)[\.:,\s](\d+)$"#
        if let match = firstMatch(pattern: versePattern, in: working),
           let book = findBook(match[1], in: library.books),
           let chapter = Int(match[2]),
           let verseNum = Int(match[3]) {
            guard chapter >= 1 && chapter <= book.chapterCount else {
                return .outOfRange(message: "\(book.name) only has \(book.chapterCount) chapter\(book.chapterCount == 1 ? "" : "s").")
            }
            let chapterVerses = book.verses(inChapter: chapter)
            guard verseNum >= 1 && verseNum <= chapterVerses.count else {
                return .outOfRange(message: "\(book.name) \(chapter) only has \(chapterVerses.count) verses.")
            }
            return .openVerse(verse: chapterVerses[verseNum - 1], translation: requestedTranslation)
        }

        // Pattern 3: Chapter only — e.g. "psalm 23", "romans 8", "john 2"
        let chapterPattern = #"^([1-3]?\s*[a-z]+(?:\s+of\s+[a-z]+)?)\s+(\d+)$"#
        if let match = firstMatch(pattern: chapterPattern, in: working),
           let book = findBook(match[1], in: library.books),
           let chapter = Int(match[2]) {
            guard chapter >= 1 && chapter <= book.chapterCount else {
                return .outOfRange(message: "\(book.name) only has \(book.chapterCount) chapter\(book.chapterCount == 1 ? "" : "s").")
            }
            return .openChapter(book: book, chapter: chapter)
        }

        return nil
    }

    private static func firstMatch(pattern: String, in text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else {
            return nil
        }
        return (0..<match.numberOfRanges).compactMap { idx in
            guard let range = Range(match.range(at: idx), in: text) else { return nil }
            return String(text[range])
        }
    }

    private static func findBook(_ raw: String, in books: [BibleBook]) -> BibleBook? {
        let cleaned = raw
            .lowercased()
            .replacingOccurrences(of: ".", with: "")
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)

        let aliased = bookAliases[cleaned] ?? cleaned

        if let exact = books.first(where: { $0.name.lowercased() == aliased || $0.abbrev.lowercased() == aliased }) {
            return exact
        }
        if aliased.count >= 3,
           let prefix = books.first(where: { $0.name.lowercased().hasPrefix(aliased) }) {
            return prefix
        }
        return nil
    }

    private static let bookAliases: [String: String] = [
        "gen": "genesis", "ex": "exodus", "exod": "exodus", "lev": "leviticus",
        "num": "numbers", "deut": "deuteronomy", "josh": "joshua", "judg": "judges",
        "1 sam": "1 samuel", "1sam": "1 samuel", "2 sam": "2 samuel", "2sam": "2 samuel",
        "1 kgs": "1 kings", "2 kgs": "2 kings", "1 chr": "1 chronicles", "2 chr": "2 chronicles",
        "neh": "nehemiah", "est": "esther", "ps": "psalms", "psalm": "psalms", "some": "psalms",
        "prov": "proverbs", "eccl": "ecclesiastes", "song": "song of solomon",
        "isa": "isaiah", "jer": "jeremiah", "lam": "lamentations", "ezek": "ezekiel",
        "dan": "daniel", "hos": "hosea", "obad": "obadiah", "mic": "micah",
        "hab": "habakkuk", "zeph": "zephaniah", "hag": "haggai", "zech": "zechariah",
        "mal": "malachi", "matt": "matthew", "mt": "matthew", "mk": "mark",
        "lk": "luke", "jn": "john", "rom": "romans",
        "1 cor": "1 corinthians", "1cor": "1 corinthians",
        "2 cor": "2 corinthians", "2cor": "2 corinthians",
        "gal": "galatians", "eph": "ephesians", "phil": "philippians", "col": "colossians",
        "1 thess": "1 thessalonians", "2 thess": "2 thessalonians",
        "1 tim": "1 timothy", "1tim": "1 timothy", "2 tim": "2 timothy", "2tim": "2 timothy",
        "phlm": "philemon", "heb": "hebrews", "jas": "james",
        "1 pet": "1 peter", "1pet": "1 peter", "2 pet": "2 peter", "2pet": "2 peter",
        "1 jn": "1 john", "1john": "1 john", "2 jn": "2 john", "3 jn": "3 john",
        "rev": "revelation", "revelations": "revelation"
    ]
}
