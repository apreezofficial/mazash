import Foundation
import NaturalLanguage

/// On-device AI semantic Bible reasoner powered by Apple NaturalLanguage neural word embeddings
/// plus a curated Bible Story, Wisdom & Topic knowledge graph.
/// Zero rate limits, zero hallucinated API errors, and works 100% offline.
enum AIVerseReasoner {
    struct BibleConcept {
        let reference: String
        let summary: String
        let keywords: [String]
    }

    struct AIResult {
        let match: VerseMatch
        let alternates: [VerseMatch]
        let explanation: String
    }

    private static let wordEmbedding = NLEmbedding.wordEmbedding(for: .english)

    /// Meta-words people say when asking a question ("Bible verse that talks about...")
    /// that must be stripped so words like "talk" never match "talketh" in John 9:37.
    private static let metaQuestionWords: Set<String> = [
        "bible", "verse", "verses", "scripture", "scriptures", "passage", "quote", "chapter",
        "talk", "talks", "talking", "talked", "say", "says", "saying", "said", "tell", "tells",
        "about", "where", "which", "what", "find", "give", "show", "read", "know", "mean",
        "means", "something", "someone", "guy", "man", "person", "story", "happened", "happen",
        "does", "doesn", "doesnt", "dont", "don", "did", "didn", "can", "could", "would", "should",
        "there", "here", "one", "thing", "stuff"
    ]

    static func think(about description: String, library: BibleLibrary) async -> AIResult? {
        let trimmed = description.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let cleanedTokens = extractMeaningfulTokens(from: trimmed)
        guard !cleanedTokens.isEmpty else { return nil }

        // 1. Score curated Bible wisdom, topics & stories using exact + phonetic + Apple NLEmbedding similarity
        let conceptHits = rankConcepts(queryTokens: cleanedTokens, rawQuery: trimmed)
        if let best = conceptHits.first, best.score >= 1.9 {
            var resolvedMatches: [VerseMatch] = []
            for hit in conceptHits.prefix(3) where hit.score >= 1.5 {
                if let resolved = library.matcher.match(hit.concept.reference, limit: 1, minConfidence: 0.8).first {
                    let conf = min(0.95, 0.66 + (hit.score * 0.06))
                    resolvedMatches.append(
                        VerseMatch(
                            verse: resolved.verse,
                            confidence: conf,
                            matchedQuery: trimmed,
                            aiExplanation: hit.concept.summary
                        )
                    )
                }
            }
            if let primary = resolvedMatches.first {
                return AIResult(
                    match: primary,
                    alternates: Array(resolvedMatches.dropFirst()),
                    explanation: primary.aiExplanation ?? best.concept.summary
                )
            }
        }

        // 2. Semantic expansion via Apple NLEmbedding neighbors -> search full 66-book Bible
        let expandedQuery = expandWithSemanticNeighbors(tokens: cleanedTokens)
        if !expandedQuery.isEmpty {
            let semanticMatches = library.matcher.match(expandedQuery, limit: 4, minConfidence: 0.36)
            if let top = semanticMatches.first, top.confidence >= 0.42 {
                let reason = "Matched semantically from: \(cleanedTokens.joined(separator: ", "))."
                let primary = VerseMatch(
                    verse: top.verse,
                    confidence: top.confidence,
                    matchedQuery: trimmed,
                    aiExplanation: reason
                )
                return AIResult(
                    match: primary,
                    alternates: Array(semanticMatches.dropFirst()),
                    explanation: reason
                )
            }
        }

        // Honest nil instead of returning a random unrelated verse
        return nil
    }

    // MARK: - Token Cleaning & Apple NLEmbedding Semantic Similarity

    private static func extractMeaningfulTokens(from text: String) -> [String] {
        let raw = text
            .lowercased()
            .replacingOccurrences(of: #"[^a-z0-9\s]"#, with: " ", options: .regularExpression)
            .split(whereSeparator: { $0.isWhitespace })
            .map(String.init)

        return raw.filter { word in
            word.count >= 2 && !metaQuestionWords.contains(word) && !commonStopWords.contains(word)
        }
    }

    private static func rankConcepts(queryTokens: [String], rawQuery: String) -> [(concept: BibleConcept, score: Double)] {
        let lower = rawQuery.lowercased()
        let tokenSet = Set(queryTokens)
        let normSet = Set(VerseMatcher.tokenize(queryTokens.joined(separator: " ")))

        var scored: [(BibleConcept, Double)] = []
        for concept in concepts {
            var score = 0.0
            for kw in concept.keywords {
                if kw.contains(" ") {
                    if lower.contains(kw) {
                        score += 2.6
                    }
                    continue
                }
                let kwNorm = VerseMatcher.tokenize(kw).first ?? kw
                if tokenSet.contains(kw) || normSet.contains(kwNorm) {
                    score += 1.4
                } else if let emb = wordEmbedding {
                    // Neural semantic similarity via Apple NLEmbedding
                    var bestSim = 0.0
                    for qt in queryTokens {
                        let dist = emb.distance(between: qt, and: kw, distanceType: .cosine)
                        // Cosine distance: 0.0 = identical, ~0.4-0.75 = closely related
                        if dist.isFinite && dist < 0.72 {
                            let sim = max(0.0, 1.0 - dist)
                            if sim > bestSim { bestSim = sim }
                        }
                    }
                    if bestSim >= 0.35 {
                        score += bestSim * 1.15
                    }
                }
            }
            if score > 0 {
                scored.append((concept, score))
            }
        }

        return scored.sorted { $0.1 > $1.1 }
    }

    private static func expandWithSemanticNeighbors(tokens: [String]) -> String {
        var expanded = tokens
        if let emb = wordEmbedding {
            for token in tokens.prefix(5) {
                let neighbors = emb.neighbors(for: token, maximumCount: 3, distanceType: .cosine)
                for (neighbor, dist) in neighbors where dist < 0.65 {
                    let clean = neighbor.lowercased()
                    if clean.allSatisfy(\.isLetter) && !metaQuestionWords.contains(clean) {
                        expanded.append(clean)
                    }
                }
            }
        }
        return expanded.joined(separator: " ")
    }

    private static let commonStopWords: Set<String> = [
        "the", "and", "for", "that", "this", "with", "from", "into", "your", "their",
        "they", "them", "have", "been", "will", "shall", "when", "then", "than", "also",
        "very", "just", "like", "really", "actually", "basically", "not", "but", "are", "was", "were"
    ]

    // MARK: - Bible Wisdom, Topics, Parables & Stories Knowledge Base

    private static let concepts: [BibleConcept] = [
        // Money, Wealth, Dishonest Gain & Diligence
        BibleConcept(reference: "Proverbs 13:11", summary: "Dishonest or quick money dwindles away, while honest hard work grows.", keywords: ["bad money", "money", "wealth", "dishonest", "ill gotten", "fraud", "scam", "quick money", "last", "dwindle", "diminish", "vanity", "labor", "work", "bad"]),
        BibleConcept(reference: "Proverbs 10:2", summary: "Ill-gotten treasures profit nothing, but righteousness delivers.", keywords: ["bad money", "wicked", "treasure", "money", "profit", "nothing", "dishonest", "bad", "last", "riches"]),
        BibleConcept(reference: "Proverbs 20:21", summary: "An inheritance gained hastily at the beginning will not be blessed in the end.", keywords: ["quick money", "hasty", "inheritance", "blessed", "end", "fast money", "money", "last"]),
        BibleConcept(reference: "1 Timothy 6:10", summary: "The love of money is the root of all kinds of evil.", keywords: ["love of money", "money", "root", "evil", "greed", "greedy", "cash"]),
        BibleConcept(reference: "Proverbs 22:7", summary: "The borrower is servant to the lender.", keywords: ["debt", "borrow", "borrower", "lender", "loan", "owe", "money"]),

        // Wisdom, Character, Friends, Speech & Consequences
        BibleConcept(reference: "1 Corinthians 15:33", summary: "Bad company corrupts good character.", keywords: ["bad company", "bad friends", "friends", "corrupt", "character", "manners", "influence", "wrong crowd"]),
        BibleConcept(reference: "Proverbs 16:18", summary: "Pride goes before destruction, and a haughty spirit before a fall.", keywords: ["pride", "proud", "arrogant", "ego", "fall", "destruction", "downfall"]),
        BibleConcept(reference: "Galatians 6:7", summary: "Whatever a person sows, they will also reap.", keywords: ["reap", "sow", "karma", "consequences", "harvest", "plant", "mocked"]),
        BibleConcept(reference: "Proverbs 18:21", summary: "Death and life are in the power of the tongue.", keywords: ["tongue", "words", "power", "life", "death", "speak", "mouth"]),
        BibleConcept(reference: "Proverbs 27:17", summary: "As iron sharpens iron, so one person sharpens another.", keywords: ["iron", "sharpen", "sharpens", "friend", "accountability", "mentor"]),
        BibleConcept(reference: "Proverbs 6:6", summary: "Go to the ant, consider its ways and be wise — warning against laziness.", keywords: ["lazy", "laziness", "sluggard", "ant", "hard work", "diligent", "procrastinate"]),
        BibleConcept(reference: "James 2:17", summary: "Faith by itself, if it does not have works, is dead.", keywords: ["faith without works", "faith", "works", "action", "dead", "effort"]),
        BibleConcept(reference: "Romans 12:19", summary: "Do not take revenge; vengeance belongs to God.", keywords: ["revenge", "vengeance", "payback", "avenge", "enemy", "hurt"]),
        BibleConcept(reference: "Matthew 6:14", summary: "If you forgive others, your heavenly Father will also forgive you.", keywords: ["forgive", "forgiveness", "pardon", "offend", "grudge", "trespass"]),
        BibleConcept(reference: "Philippians 4:6", summary: "Do not be anxious about anything, but pray with thanksgiving.", keywords: ["anxious", "anxiety", "worry", "worried", "stress", "stressed", "panic", "overwhelmed", "pray"]),
        BibleConcept(reference: "Ecclesiastes 3:1", summary: "To everything there is a season and a time for every purpose under heaven.", keywords: ["season", "time", "timing", "everything", "purpose", "waiting"]),

        // Iconic Bible Stories, Miracles & Parables
        BibleConcept(reference: "Jonah 1:17", summary: "Jonah swallowed by a great fish for three days and nights.", keywords: ["jonah", "whale", "big fish", "great fish", "swallow", "swallowed", "belly", "three days"]),
        BibleConcept(reference: "1 Samuel 17:49", summary: "David defeats Goliath the giant with a sling and a stone.", keywords: ["david", "goliath", "giant", "sling", "stone", "forehead", "philistine"]),
        BibleConcept(reference: "Daniel 6:16", summary: "Daniel thrown into the den of lions and protected by God.", keywords: ["daniel", "lion", "lions", "den", "thrown", "darius"]),
        BibleConcept(reference: "Daniel 3:25", summary: "Shadrach, Meshach, and Abednego protected in the fiery furnace.", keywords: ["shadrach", "meshach", "abednego", "fiery", "furnace", "fire", "fourth"]),
        BibleConcept(reference: "Exodus 14:21", summary: "Moses parts the Red Sea so Israel crosses on dry ground.", keywords: ["moses", "red sea", "parted", "split", "sea", "dry ground", "egypt", "pharaoh"]),
        BibleConcept(reference: "Exodus 3:2", summary: "God speaks to Moses from a burning bush that is not consumed.", keywords: ["moses", "burning", "bush", "fire", "holy ground"]),
        BibleConcept(reference: "Genesis 7:7", summary: "Noah and his family enter the ark before the great flood.", keywords: ["noah", "ark", "flood", "rain", "animals", "rainbow"]),
        BibleConcept(reference: "Joshua 6:20", summary: "The walls of Jericho fall down after Israel marches and shouts.", keywords: ["jericho", "wall", "walls", "trumpet", "march", "fell", "joshua"]),
        BibleConcept(reference: "Judges 16:19", summary: "Samson loses his strength when Delilah cuts his hair.", keywords: ["samson", "delilah", "hair", "cut", "strength", "strong"]),
        BibleConcept(reference: "Genesis 37:3", summary: "Joseph receives a coat of many colors from his father Jacob.", keywords: ["joseph", "coat", "colors", "brothers", "pit", "dream"]),
        BibleConcept(reference: "John 2:9", summary: "Jesus turns water into wine at the wedding in Cana.", keywords: ["water", "wine", "wedding", "cana", "miracle", "turned"]),
        BibleConcept(reference: "Matthew 14:25", summary: "Jesus walks on water during a storm on the sea.", keywords: ["walk", "walking", "water", "sea", "peter", "boat", "storm", "sink"]),
        BibleConcept(reference: "John 6:11", summary: "Jesus feeds five thousand people with five loaves and two fish.", keywords: ["five thousand", "5000", "loaves", "bread", "two fish", "feed", "fed", "basket"]),
        BibleConcept(reference: "John 11:43", summary: "Jesus raises Lazarus from the dead after four days in the tomb.", keywords: ["lazarus", "dead", "tomb", "come forth", "four days", "raised", "resurrect"]),
        BibleConcept(reference: "Luke 19:4", summary: "Zacchaeus climbs a sycamore tree to see Jesus.", keywords: ["zacchaeus", "short", "tree", "sycamore", "climb", "climbed", "tax"]),
        BibleConcept(reference: "Luke 15:20", summary: "The prodigal son returns home and is welcomed by his father.", keywords: ["prodigal", "son", "ran away", "pigs", "inheritance", "father", "returned"]),
        BibleConcept(reference: "Luke 10:33", summary: "The Good Samaritan stops to care for the wounded traveler.", keywords: ["good samaritan", "samaritan", "robbed", "beaten", "neighbor", "helped"]),
        BibleConcept(reference: "Acts 9:3", summary: "Saul encounters a blinding light from heaven on the road to Damascus.", keywords: ["saul", "paul", "damascus", "road", "blind", "blinding", "light"]),
        BibleConcept(reference: "Acts 2:3", summary: "The Holy Spirit comes at Pentecost with tongues of fire.", keywords: ["pentecost", "tongues", "fire", "holy spirit", "upper room", "wind"]),
        BibleConcept(reference: "Matthew 6:9", summary: "Jesus teaches the disciples the Lord's Prayer.", keywords: ["lords prayer", "our father", "hallowed", "daily bread", "prayer"]),
        BibleConcept(reference: "Ephesians 6:11", summary: "Paul describes putting on the whole armor of God.", keywords: ["armor", "armour", "shield", "sword", "helmet", "breastplate"]),
        BibleConcept(reference: "Genesis 11:9", summary: "God confuses human languages at the Tower of Babel.", keywords: ["tower", "babel", "language", "languages", "scattered"]),
        BibleConcept(reference: "Genesis 22:13", summary: "God provides a ram in the thicket when Abraham offers Isaac.", keywords: ["abraham", "isaac", "sacrifice", "ram", "altar", "thicket"]),
        BibleConcept(reference: "1 Kings 18:38", summary: "Fire falls from heaven on Elijah's altar on Mount Carmel.", keywords: ["elijah", "fire", "heaven", "baal", "carmel", "altar"]),
        BibleConcept(reference: "2 Kings 6:6", summary: "Elisha makes an iron axe head float on the water.", keywords: ["elisha", "axe", "ax", "float", "iron", "water"]),
        BibleConcept(reference: "Matthew 28:6", summary: "The angel announces that Jesus has risen from the empty tomb.", keywords: ["empty tomb", "risen", "resurrection", "stone rolled", "easter", "alive"]),
        BibleConcept(reference: "Luke 2:7", summary: "Jesus is born in Bethlehem and laid in a manger.", keywords: ["born", "bethlehem", "manger", "christmas", "mary", "inn"])
    ]
}
