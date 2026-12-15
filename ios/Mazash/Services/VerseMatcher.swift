import Foundation

/// On-device Bible verse recognition engine ("Shazam for Bible verses").
/// Matches spoken or typed transcripts against a verse corpus using
/// reference parsing, modern/KJV normalization, phrase alignment, bigrams,
/// and fuzzy token matching.
struct VerseMatcher {
    private struct IndexedVerse {
        let verse: BibleVerse
        let normalizedText: String
        let tokens: [String]
        let contentTokens: Set<String>
        let bigrams: Set<String>
        let normalizedBook: String
    }

    private let indexed: [IndexedVerse]

    init(verses: [BibleVerse] = VerseCorpus.shared) {
        self.indexed = verses.map { verse in
            let tokens = Self.tokenize(verse.text)
            let content = Set(tokens.filter { !Self.stopWords.contains($0) })
            let bigrams = Self.makeBigrams(tokens)
            return IndexedVerse(
                verse: verse,
                normalizedText: tokens.joined(separator: " "),
                tokens: tokens,
                contentTokens: content,
                bigrams: bigrams,
                normalizedBook: Self.normalizeBookName(verse.book)
            )
        }
    }

    /// Returns ranked matches above `minConfidence`.
    func match(_ query: String, limit: Int = 5, minConfidence: Double = 0.28) -> [VerseMatch] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        // 1. Check for direct Scripture reference (e.g., "John 3:16", "Psalm 23 1", "1 Cor 13:4")
        if let refMatch = matchDirectReference(trimmed) {
            return [refMatch]
        }

        let queryTokens = Self.tokenize(trimmed)
        guard !queryTokens.isEmpty else { return [] }

        let queryNormalized = queryTokens.joined(separator: " ")
        let queryContent = Set(queryTokens.filter { !Self.stopWords.contains($0) })
        let queryBigrams = Self.makeBigrams(queryTokens)

        var results: [VerseMatch] = []
        results.reserveCapacity(indexed.count)

        for entry in indexed {
            let score = scoreEntry(
                entry,
                queryNormalized: queryNormalized,
                queryTokens: queryTokens,
                queryContent: queryContent,
                queryBigrams: queryBigrams
            )
            if score >= minConfidence {
                results.append(VerseMatch(verse: entry.verse, confidence: min(score, 0.99), matchedQuery: trimmed))
            }
        }

        return results
            .sorted { lhs, rhs in
                if abs(lhs.confidence - rhs.confidence) > 0.001 {
                    return lhs.confidence > rhs.confidence
                }
                return lhs.verse.reference < rhs.verse.reference
            }
            .prefix(limit)
            .map { $0 }
    }

    /// Whether a live speech match is strong enough to auto-lock like Shazam.
    func shouldAutoLock(_ match: VerseMatch, spokenText: String) -> Bool {
        let wordCount = Self.tokenize(spokenText).count
        return (match.confidence >= 0.72 && wordCount >= 4) || match.confidence >= 0.90
    }

    // MARK: - Scoring

    private func scoreEntry(
        _ entry: IndexedVerse,
        queryNormalized: String,
        queryTokens: [String],
        queryContent: Set<String>,
        queryBigrams: Set<String>
    ) -> Double {
        // Exact normalized substring bonus (very strong signal for spoken phrases)
        var phraseScore = 0.0
        if queryTokens.count >= 3 && entry.normalizedText.contains(queryNormalized) {
            let coverage = Double(queryTokens.count) / Double(max(entry.tokens.count, 1))
            phraseScore = 0.76 + min(0.22, coverage * 0.30)
        } else if entry.tokens.count >= 4 && queryNormalized.contains(entry.normalizedText) {
            phraseScore = 0.94
        }

        // Content token matching with fuzzy tolerance for speech-to-text typos
        let effectiveQueryContent = queryContent.isEmpty ? Set(queryTokens) : queryContent
        let effectiveVerseContent = entry.contentTokens.isEmpty ? Set(entry.tokens) : entry.contentTokens

        var matchedFromQuery = 0.0
        for token in effectiveQueryContent {
            if effectiveVerseContent.contains(token) {
                matchedFromQuery += 1.0
            } else if token.count >= 5 && effectiveVerseContent.contains(where: { Self.isFuzzyEqual(token, $0) }) {
                matchedFromQuery += 0.85
            }
        }

        let queryPrecision = matchedFromQuery / Double(max(effectiveQueryContent.count, 1))
        let verseRecall = matchedFromQuery / Double(max(effectiveVerseContent.count, 1))
        let tokenF1 = (queryPrecision + verseRecall) > 0
            ? (2.0 * queryPrecision * verseRecall) / (queryPrecision + verseRecall)
            : 0.0

        // Bigram overlap captures phrase order
        let bigramScore: Double
        if !queryBigrams.isEmpty && !entry.bigrams.isEmpty {
            let sharedBigrams = queryBigrams.intersection(entry.bigrams).count
            bigramScore = Double(sharedBigrams) / Double(min(queryBigrams.count, entry.bigrams.count))
        } else {
            bigramScore = 0.0
        }

        // Blend: favor high query precision (user spoke part of a longer verse) + phrase order
        let blended = (queryPrecision * 0.45) + (tokenF1 * 0.25) + (bigramScore * 0.30)

        // Penalize single-word queries so they don't falsely auto-lock
        let lengthFactor = queryTokens.count < 3 ? 0.65 : 1.0
        return max(phraseScore, blended * lengthFactor)
    }

    private func matchDirectReference(_ query: String) -> VerseMatch? {
        let lower = query.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let pattern = #"^([1-3]?\s*[a-z]+)\s+(\d+)\s*[:\s]\s*(\d+)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let result = regex.firstMatch(in: lower, range: NSRange(lower.startIndex..., in: lower)),
              let bookRange = Range(result.range(at: 1), in: lower),
              let chapterRange = Range(result.range(at: 2), in: lower),
              let verseRange = Range(result.range(at: 3), in: lower),
              let chapter = Int(lower[chapterRange]),
              let verseNum = Int(lower[verseRange]) else {
            return nil
        }

        let rawBook = String(lower[bookRange])
        let normBook = Self.normalizeBookName(rawBook)

        if let found = indexed.first(where: {
            ($0.normalizedBook == normBook || $0.normalizedBook.hasPrefix(normBook))
                && $0.verse.chapter == chapter
                && $0.verse.verse == verseNum
        }) {
            return VerseMatch(verse: found.verse, confidence: 0.99, matchedQuery: query)
        }
        return nil
    }

    // MARK: - Text Normalization

    static func tokenize(_ text: String) -> [String] {
        let cleaned = text
            .lowercased()
            .replacingOccurrences(of: #"[^a-z0-9\s]"#, with: " ", options: .regularExpression)

        return cleaned
            .split(whereSeparator: { $0.isWhitespace })
            .map { normalizeWord(String($0)) }
            .filter { !$0.isEmpty }
    }

    private static func normalizeWord(_ word: String) -> String {
        if let mapped = synonymMap[word] {
            return mapped
        }
        // Normalize KJV -eth / -est verb endings (e.g. strengtheneth -> strengthen, believeth -> believe)
        if word.count > 5 && word.hasSuffix("eth") {
            return String(word.dropLast(3))
        }
        if word.count > 5 && word.hasSuffix("est") {
            return String(word.dropLast(3))
        }
        return word
    }

    private static func normalizeBookName(_ book: String) -> String {
        let compact = book
            .lowercased()
            .replacingOccurrences(of: ".", with: "")
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        return bookAliases[compact] ?? compact
    }

    private static func makeBigrams(_ tokens: [String]) -> Set<String> {
        guard tokens.count >= 2 else { return [] }
        var set = Set<String>()
        for i in 0..<(tokens.count - 1) {
            set.insert("\(tokens[i]) \(tokens[i + 1])")
        }
        return set
    }

    private static func isFuzzyEqual(_ a: String, _ b: String) -> Bool {
        if abs(a.count - b.count) > 1 { return false }
        let aChars = Array(a)
        let bChars = Array(b)
        var i = 0, j = 0, edits = 0
        while i < aChars.count && j < bChars.count {
            if aChars[i] == bChars[j] {
                i += 1; j += 1
            } else {
                edits += 1
                if edits > 1 { return false }
                if aChars.count > bChars.count {
                    i += 1
                } else if bChars.count > aChars.count {
                    j += 1
                } else {
                    i += 1; j += 1
                }
            }
        }
        if i < aChars.count || j < bChars.count { edits += 1 }
        return edits <= 1
    }

    private static let stopWords: Set<String> = [
        "the", "a", "an", "and", "or", "but", "in", "on", "at", "to", "for",
        "of", "with", "by", "from", "is", "are", "was", "were", "be", "been",
        "it", "that", "this", "i", "me", "my", "we", "our", "you", "your",
        "he", "him", "his", "she", "her", "they", "them", "their", "as", "not",
        "unto", "upon", "shall", "will", "all", "who", "which", "have", "has"
    ]

    private static let synonymMap: [String: String] = [
        "thee": "you",
        "thou": "you",
        "ye": "you",
        "thy": "your",
        "thine": "your",
        "hath": "has",
        "doth": "does",
        "saith": "says",
        "shalt": "shall",
        "wilt": "will",
        "art": "are",
        "yea": "yes",
        "charity": "love",
        "patient": "longsuffering",
        "anxious": "careful",
        "worried": "careful",
        "strengthens": "strengthen",
        "strengtheneth": "strengthen",
        "believes": "believe",
        "believeth": "believe",
        "loves": "love",
        "loveth": "love",
        "cares": "care",
        "careth": "care",
        "plans": "thoughts",
        "prosper": "peace",
        "psalm": "psalms"
    ]

    private static let bookAliases: [String: String] = [
        "gen": "genesis",
        "ps": "psalms",
        "psalm": "psalms",
        "prov": "proverbs",
        "isa": "isaiah",
        "jer": "jeremiah",
        "matt": "matthew",
        "mt": "matthew",
        "jn": "john",
        "rom": "romans",
        "1 cor": "1 corinthians",
        "1cor": "1 corinthians",
        "2 cor": "2 corinthians",
        "2cor": "2 corinthians",
        "gal": "galatians",
        "eph": "ephesians",
        "phil": "philippians",
        "2 tim": "2 timothy",
        "2tim": "2 timothy",
        "heb": "hebrews",
        "jas": "james",
        "1 pet": "1 peter",
        "1pet": "1 peter",
        "1 jn": "1 john",
        "1john": "1 john",
        "rev": "revelation"
    ]
}
