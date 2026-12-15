import Foundation

/// High-speed inverted-index Bible verse recognition engine ("Shazam for Bible verses").
/// Built for real-world casual speech, accents, paraphrasing, and background filler:
/// - O(1) direct reference lookup
/// - Sliding-window matching so filler words before a quote don't hurt accuracy
/// - Phonetic (Soundex) + fuzzy edit matching for accent/ASR transcription quirks
/// - Stemming + modern-to-KJV synonym normalization
final class VerseMatcher {
    private struct IndexedVerse {
        let verse: BibleVerse
        let normalizedText: String
        let tokens: [String]
        let contentTokens: Set<String>
        let phoneticTokens: Set<String>
        let bigrams: Set<String>
    }

    private let entries: [IndexedVerse]
    private let invertedIndex: [String: [Int]]
    private let phoneticIndex: [String: [Int]]
    private let idf: [String: Double]
    private let referenceLookup: [String: Int]

    var verseCount: Int { entries.count }

    init(verses: [BibleVerse] = VerseCorpus.shared) {
        var builtEntries: [IndexedVerse] = []
        builtEntries.reserveCapacity(verses.count)

        var postings: [String: [Int]] = [:]
        var soundexPostings: [String: [Int]] = [:]
        var refs: [String: Int] = [:]
        refs.reserveCapacity(verses.count)

        for (idx, verse) in verses.enumerated() {
            let tokens = Self.tokenize(verse.text)
            let content = Set(tokens.filter { !Self.stopWords.contains($0) })
            let indexTokens = content.isEmpty ? Set(tokens) : content
            let phonetics = Set(indexTokens.compactMap { Self.soundex($0) })
            let bigrams = Self.makeBigrams(tokens)

            builtEntries.append(
                IndexedVerse(
                    verse: verse,
                    normalizedText: tokens.joined(separator: " "),
                    tokens: tokens,
                    contentTokens: content,
                    phoneticTokens: phonetics,
                    bigrams: bigrams
                )
            )

            let normBook = Self.normalizeBookName(verse.book)
            refs["\(normBook)|\(verse.chapter)|\(verse.verse)"] = idx

            for token in indexTokens {
                postings[token, default: []].append(idx)
            }
            for code in phonetics {
                soundexPostings[code, default: []].append(idx)
            }
        }

        let totalDocs = Double(max(verses.count, 1))
        var computedIdf: [String: Double] = [:]
        computedIdf.reserveCapacity(postings.count)
        for (token, docs) in postings {
            computedIdf[token] = log((totalDocs + 1.0) / (Double(docs.count) + 1.0)) + 1.0
        }

        self.entries = builtEntries
        self.invertedIndex = postings
        self.phoneticIndex = soundexPostings
        self.idf = computedIdf
        self.referenceLookup = refs
    }

    func match(_ query: String, limit: Int = 5, minConfidence: Double = 0.22) -> [VerseMatch] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        // 1. O(1) direct Scripture reference match ("John 3:16", "Rom 8 28", "1 Cor 13:4")
        if let refMatch = matchDirectReference(trimmed) {
            return [refMatch]
        }

        let allTokens = Self.tokenize(trimmed)
        guard !allTokens.isEmpty else { return [] }

        // Evaluate both full transcript and trailing sliding windows so casual filler words
        // spoken before the verse (e.g. "um like you know the lord is my shepherd") don't dilute matches.
        var windows: [[String]] = [allTokens]
        if allTokens.count > 10 {
            windows.append(Array(allTokens.suffix(12)))
            windows.append(Array(allTokens.suffix(7)))
        } else if allTokens.count > 6 {
            windows.append(Array(allTokens.suffix(6)))
        }

        var bestByVerse: [String: VerseMatch] = [:]
        for window in windows {
            for candidate in matchTokens(window, rawQuery: trimmed, limit: limit * 2, minConfidence: minConfidence) {
                if let existing = bestByVerse[candidate.verse.id] {
                    if candidate.confidence > existing.confidence {
                        bestByVerse[candidate.verse.id] = candidate
                    }
                } else {
                    bestByVerse[candidate.verse.id] = candidate
                }
            }
        }

        return bestByVerse.values
            .sorted { lhs, rhs in
                if abs(lhs.confidence - rhs.confidence) > 0.001 {
                    return lhs.confidence > rhs.confidence
                }
                return lhs.verse.reference < rhs.verse.reference
            }
            .prefix(limit)
            .map { $0 }
    }

    func shouldAutoLock(_ match: VerseMatch, spokenText: String) -> Bool {
        let wordCount = Self.tokenize(spokenText).count
        return (match.confidence >= 0.70 && wordCount >= 4) || match.confidence >= 0.90
    }

    private func matchTokens(_ queryTokens: [String], rawQuery: String, limit: Int, minConfidence: Double) -> [VerseMatch] {
        let queryNormalized = queryTokens.joined(separator: " ")
        let queryContent = Set(queryTokens.filter { !Self.stopWords.contains($0) })
        let effectiveQueryTokens = queryContent.isEmpty ? Set(queryTokens) : queryContent
        let queryBigrams = Self.makeBigrams(queryTokens)

        var candidateScores: [Int: Double] = [:]
        for token in effectiveQueryTokens {
            if let docs = invertedIndex[token] {
                let weight = idf[token] ?? 1.0
                for docIdx in docs {
                    candidateScores[docIdx, default: 0.0] += weight
                }
            }
            if let alts = Self.confusables[token] {
                for alt in alts {
                    if let altDocs = invertedIndex[alt] {
                        let weight = (idf[alt] ?? 1.2) * 0.90
                        for docIdx in altDocs {
                            candidateScores[docIdx, default: 0.0] += weight
                        }
                    }
                }
            } else if invertedIndex[token] == nil, let code = Self.soundex(token), let phoneticDocs = phoneticIndex[code] {
                let cap = min(phoneticDocs.count, 350)
                for i in 0..<cap {
                    let docIdx = phoneticDocs[i]
                    candidateScores[docIdx, default: 0.0] += 1.35
                }
            }
        }

        guard !candidateScores.isEmpty else { return [] }

        let topCandidates = candidateScores
            .sorted { $0.value > $1.value }
            .prefix(160)
            .map(\.key)

        var results: [VerseMatch] = []
        results.reserveCapacity(min(topCandidates.count, 32))

        for idx in topCandidates {
            let entry = entries[idx]
            let score = scoreEntry(
                entry,
                queryNormalized: queryNormalized,
                queryTokens: queryTokens,
                queryContent: effectiveQueryTokens,
                queryBigrams: queryBigrams
            )
            if score >= minConfidence {
                results.append(VerseMatch(verse: entry.verse, confidence: min(score, 0.99), matchedQuery: rawQuery))
            }
        }

        return results
            .sorted { $0.confidence > $1.confidence }
            .prefix(limit)
            .map { $0 }
    }

    // MARK: - Detailed Candidate Scoring

    private func scoreEntry(
        _ entry: IndexedVerse,
        queryNormalized: String,
        queryTokens: [String],
        queryContent: Set<String>,
        queryBigrams: Set<String>
    ) -> Double {
        var phraseScore = 0.0
        if entry.normalizedText == queryNormalized {
            phraseScore = 0.99
        } else if queryTokens.count >= 3 && entry.normalizedText.contains(queryNormalized) {
            let coverage = Double(queryTokens.count) / Double(max(entry.tokens.count, 1))
            phraseScore = 0.78 + min(0.20, coverage * 0.28)
        } else if entry.tokens.count >= 4 && queryNormalized.contains(entry.normalizedText) {
            phraseScore = 0.94
        }

        let effectiveVerse = entry.contentTokens.isEmpty ? Set(entry.tokens) : entry.contentTokens

        var matchedWeight = 0.0
        var totalQueryWeight = 0.0
        for token in queryContent {
            let w = idf[token] ?? 1.8
            totalQueryWeight += w
            if effectiveVerse.contains(token) {
                matchedWeight += w
            } else if let alts = Self.confusables[token], alts.contains(where: { effectiveVerse.contains($0) }) {
                matchedWeight += w * 0.92
            } else if token.count >= 4 && effectiveVerse.contains(where: { Self.isFuzzyEqual(token, $0) }) {
                matchedWeight += w * 0.88
            } else if let code = Self.soundex(token), entry.phoneticTokens.contains(code) {
                matchedWeight += w * 0.76
            }
        }

        var totalVerseWeight = 0.0
        for token in effectiveVerse {
            totalVerseWeight += idf[token] ?? 1.8
        }

        let queryPrecision = matchedWeight / max(totalQueryWeight, 0.001)
        let verseRecall = matchedWeight / max(totalVerseWeight, 0.001)
        let tokenF1 = (queryPrecision + verseRecall) > 0
            ? (2.0 * queryPrecision * verseRecall) / (queryPrecision + verseRecall)
            : 0.0

        let bigramScore: Double
        if !queryBigrams.isEmpty && !entry.bigrams.isEmpty {
            let shared = queryBigrams.intersection(entry.bigrams).count
            bigramScore = Double(shared) / Double(min(queryBigrams.count, entry.bigrams.count))
        } else {
            bigramScore = 0.0
        }

        let blended = (queryPrecision * 0.48) + (tokenF1 * 0.24) + (bigramScore * 0.28)
        let lengthFactor = queryTokens.count < 2 ? 0.55 : (queryTokens.count == 2 ? 0.84 : 1.0)
        return max(phraseScore, blended * lengthFactor)
    }

    private func matchDirectReference(_ query: String) -> VerseMatch? {
        let lower = query.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let pattern = #"^([1-3]?\s*[a-z]+(?:\s+of\s+[a-z]+)?)\s+(\d+)\s*[:\s]\s*(\d+)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let result = regex.firstMatch(in: lower, range: NSRange(lower.startIndex..., in: lower)),
              let bookRange = Range(result.range(at: 1), in: lower),
              let chapterRange = Range(result.range(at: 2), in: lower),
              let verseRange = Range(result.range(at: 3), in: lower),
              let chapter = Int(lower[chapterRange]),
              let verseNum = Int(lower[verseRange]) else {
            return nil
        }

        let normBook = Self.normalizeBookName(String(lower[bookRange]))
        if let idx = referenceLookup["\(normBook)|\(chapter)|\(verseNum)"] {
            return VerseMatch(verse: entries[idx].verse, confidence: 0.99, matchedQuery: query)
        }
        return nil
    }

    // MARK: - Normalization & Phonetics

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
        if let mapped = synonymMap[word] { return mapped }
        if word.count > 5 && word.hasSuffix("eth") { return String(word.dropLast(3)) }
        if word.count > 5 && word.hasSuffix("est") { return String(word.dropLast(3)) }
        if word.count > 5 && word.hasSuffix("ing") { return String(word.dropLast(3)) }
        if word.count > 4 && word.hasSuffix("ed") { return String(word.dropLast(2)) }
        if word.count > 4 && word.hasSuffix("es") { return String(word.dropLast(2)) }
        if word.count > 4 && word.hasSuffix("s") && !word.hasSuffix("ss") { return String(word.dropLast(1)) }
        return word
    }

    /// Lightweight American Soundex for phonetic matching of accented or misheard words.
    static func soundex(_ word: String) -> String? {
        guard word.count >= 3, let first = word.first, first.isLetter else { return nil }
        var result = String(first)
        var lastDigit: Character = soundexDigit(first)
        for ch in word.dropFirst() {
            let d = soundexDigit(ch)
            if d != "0" && d != lastDigit {
                result.append(d)
                if result.count == 4 { break }
            }
            if d != "0" { lastDigit = d }
        }
        while result.count < 4 { result.append("0") }
        return result
    }

    private static func soundexDigit(_ ch: Character) -> Character {
        switch ch {
        case "b", "f", "p", "v": return "1"
        case "c", "g", "j", "k", "q", "s", "x", "z": return "2"
        case "d", "t": return "3"
        case "l": return "4"
        case "m", "n": return "5"
        case "r": return "6"
        default: return "0"
        }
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
                if aChars.count > bChars.count { i += 1 }
                else if bChars.count > aChars.count { j += 1 }
                else { i += 1; j += 1 }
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
        "unto", "upon", "shall", "will", "all", "who", "which", "have", "has",
        "um", "uh", "like", "just", "so", "okay", "ok", "yeah", "well"
    ]

    /// Common accent & speech-to-text confusable words (e.g. "path" heard as "part", "lord" as "law").
    private static let confusables: [String: [String]] = [
        "part": ["path"],
        "pass": ["path"],
        "past": ["path"],
        "pat": ["path"],
        "path": ["part"],
        "law": ["lord"],
        "laud": ["lord"],
        "load": ["lord"],
        "fate": ["faith"],
        "face": ["faith"],
        "piece": ["peace"],
        "peas": ["peace"],
        "hart": ["heart"],
        "hard": ["heart"],
        "hurt": ["heart"],
        "work": ["walk"],
        "walk": ["work"],
        "graze": ["grace"],
        "grass": ["grace"],
        "fresh": ["flesh"],
        "bread": ["breath"],
        "true": ["truth"],
        "straight": ["strength"],
        "thrust": ["trust"],
        "some": ["psalm", "psalms"],
        "sam": ["psalm", "psalms"],
        "shepard": ["shepherd"],
        "shephard": ["shepherd"],
        "life": ["light"],
        "lite": ["light"],
        "world": ["word"],
        "word": ["world"]
    ]

    private static let synonymMap: [String: String] = [
        "thee": "you", "thou": "you", "ye": "you",
        "thy": "your", "thine": "your",
        "hath": "has", "doth": "does", "saith": "says", "said": "says",
        "shalt": "shall", "wilt": "will", "art": "are", "yea": "yes",
        "charity": "love", "patient": "longsuffering",
        "anxious": "careful", "worried": "careful", "worry": "careful",
        "strengthens": "strengthen", "strengtheneth": "strengthen",
        "believes": "believe", "believeth": "believe",
        "loves": "love", "loveth": "love",
        "cares": "care", "careth": "care",
        "plans": "thoughts", "prosper": "peace",
        "eternal": "everlasting", "forever": "everlasting",
        "scared": "fear", "afraid": "fear",
        "tired": "weary", "exhausted": "weary",
        "lack": "want", "nothing": "want",
        "die": "perish", "guide": "direct",
        "psalm": "psalms"
    ]

    private static let bookAliases: [String: String] = [
        "gen": "genesis", "ex": "exodus", "exod": "exodus", "lev": "leviticus",
        "num": "numbers", "deut": "deuteronomy", "josh": "joshua", "judg": "judges",
        "1 sam": "1 samuel", "1sam": "1 samuel", "2 sam": "2 samuel", "2sam": "2 samuel",
        "1 kgs": "1 kings", "2 kgs": "2 kings", "1 chr": "1 chronicles", "2 chr": "2 chronicles",
        "neh": "nehemiah", "est": "esther", "ps": "psalms", "psalm": "psalms",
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
        "rev": "revelation"
    ]
}
