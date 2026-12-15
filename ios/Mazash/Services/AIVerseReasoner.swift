import Foundation

/// AI-powered Bible story & event reasoner.
/// When a user describes what happened in their own words (e.g. "the guy swallowed by a big fish",
/// "a short man climbed a tree to see Jesus", "Jesus turned water into wine") instead of quoting
/// a verse verbatim, AIVerseReasoner identifies the exact Scripture reference using:
/// 1. Local semantic Bible story/concept index (instant, works offline)
/// 2. Free open-source AI fallback (text.pollinations.ai) for any obscure event or story
enum AIVerseReasoner {
    struct StoryConcept {
        let reference: String
        let summary: String
        let keywords: [String]
    }

    struct AIResult {
        let match: VerseMatch
        let explanation: String
    }

    static func think(about description: String, library: BibleLibrary) async -> AIResult? {
        let trimmed = description.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // 1. Check local semantic story/event knowledge base first (instant & offline)
        if let local = matchLocalStory(trimmed, library: library) {
            return local
        }

        // 2. Ask open-source AI endpoint to infer the Bible reference from the description
        if let remote = await queryRemoteAI(description: trimmed, library: library) {
            return remote
        }

        // 3. Final fallback: relaxed keyword search across the full 66-book Bible
        if let relaxed = library.matcher.match(trimmed, limit: 1, minConfidence: 0.14).first {
            return AIResult(
                match: VerseMatch(
                    verse: relaxed.verse,
                    confidence: max(relaxed.confidence, 0.55),
                    matchedQuery: trimmed,
                    aiExplanation: "Closest Scripture match to what you described."
                ),
                explanation: "Closest Scripture match to what you described."
            )
        }
        return nil
    }

    // MARK: - Local Semantic Story Matching

    private static func matchLocalStory(_ query: String, library: BibleLibrary) -> AIResult? {
        let tokens = Set(VerseMatcher.tokenize(query))
        let lower = query.lowercased()

        var bestConcept: StoryConcept?
        var bestScore = 0.0

        for concept in storyConcepts {
            var hits = 0.0
            for kw in concept.keywords {
                let kwTokens = VerseMatcher.tokenize(kw)
                if kw.contains(" ") {
                    if lower.contains(kw) { hits += 2.4 }
                } else if let first = kwTokens.first {
                    if tokens.contains(first) {
                        hits += 1.2
                    } else if let code = VerseMatcher.soundex(first),
                              tokens.contains(where: { VerseMatcher.soundex($0) == code }) {
                        hits += 0.85
                    }
                }
            }
            if hits > bestScore {
                bestScore = hits
                bestConcept = concept
            }
        }

        guard let winner = bestConcept, bestScore >= 2.0,
              let resolved = library.matcher.match(winner.reference, limit: 1, minConfidence: 0.5).first else {
            return nil
        }

        let confidence = min(0.95, 0.68 + (bestScore * 0.07))
        let match = VerseMatch(
            verse: resolved.verse,
            confidence: confidence,
            matchedQuery: query,
            aiExplanation: winner.summary
        )
        return AIResult(match: match, explanation: winner.summary)
    }

    // MARK: - Open-Source Remote AI Fallback (No API Key Required)

    private static func queryRemoteAI(description: String, library: BibleLibrary) async -> AIResult? {
        let prompt = """
        Identify the single most relevant Bible verse for this spoken description or event: "\(description)".
        Reply strictly in two short lines:
        REF: <Book Chapter:Verse>
        WHY: <One concise sentence explaining the connection>
        """
        guard let encoded = prompt.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let url = URL(string: "https://text.pollinations.ai/\(encoded)") else {
            return nil
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 8

        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse,
              (200...299).contains(http.statusCode),
              let body = String(data: data, encoding: .utf8) else {
            return nil
        }

        var refLine: String?
        var whyLine: String?
        for rawLine in body.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.uppercased().hasPrefix("REF:") {
                refLine = line.dropFirst(4).trimmingCharacters(in: .whitespacesAndNewlines)
            } else if line.uppercased().hasPrefix("WHY:") {
                whyLine = line.dropFirst(4).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }

        // Strict validation: only accept an explicit "REF:" line so error pages or chatty replies
        // never hallucinate random verses.
        guard let ref = refLine,
              let resolved = library.matcher.match(ref, limit: 1, minConfidence: 0.85).first else {
            return nil
        }

        let reason = (whyLine?.isEmpty == false ? whyLine! : "Matched from your story description.")
        let match = VerseMatch(
            verse: resolved.verse,
            confidence: 0.86,
            matchedQuery: description,
            aiExplanation: reason
        )
        return AIResult(match: match, explanation: reason)
    }

    private static func extractReference(from text: String) -> String? {
        let pattern = #"([1-3]?\s*[A-Z][a-z]+(?:\s+of\s+[A-Z][a-z]+)?\s+\d+:\d+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range(at: 1), in: text) else {
            return nil
        }
        return String(text[range])
    }

    // MARK: - Curated Bible Story & Event Knowledge Base

    private static let storyConcepts: [StoryConcept] = [
        StoryConcept(reference: "Jonah 1:17", summary: "Jonah swallowed by a great fish for three days and nights.", keywords: ["jonah", "whale", "big fish", "great fish", "swallow", "belly", "three days"]),
        StoryConcept(reference: "1 Samuel 17:49", summary: "David defeats Goliath the giant with a sling and a stone.", keywords: ["david", "goliath", "giant", "sling", "stone", "forehead", "philistine"]),
        StoryConcept(reference: "Daniel 6:16", summary: "Daniel thrown into the den of lions and protected by God.", keywords: ["daniel", "lion", "lions", "den", "thrown", "darius", "shut"]),
        StoryConcept(reference: "Daniel 3:25", summary: "Shadrach, Meshach, and Abednego protected in the fiery furnace.", keywords: ["shadrach", "meshach", "abednego", "fiery", "furnace", "fire", "fourth man"]),
        StoryConcept(reference: "Exodus 14:21", summary: "Moses parts the Red Sea so Israel crosses on dry ground.", keywords: ["moses", "red sea", "parted", "split", "water", "dry ground", "egypt", "pharaoh"]),
        StoryConcept(reference: "Exodus 3:2", summary: "God speaks to Moses from a burning bush that is not consumed.", keywords: ["moses", "burning", "bush", "fire", "holy ground"]),
        StoryConcept(reference: "Genesis 7:7", summary: "Noah and his family enter the ark before the great flood.", keywords: ["noah", "ark", "flood", "rain", "animals", "two by two", "rainbow"]),
        StoryConcept(reference: "Joshua 6:20", summary: "The walls of Jericho fall down after Israel marches and shouts.", keywords: ["jericho", "wall", "walls", "trumpet", "march", "fell down", "joshua"]),
        StoryConcept(reference: "Judges 16:19", summary: "Samson loses his strength when Delilah cuts his hair.", keywords: ["samson", "delilah", "hair", "cut", "strength", "strong"]),
        StoryConcept(reference: "Genesis 37:3", summary: "Joseph receives a coat of many colors from his father Jacob.", keywords: ["joseph", "coat", "many colors", "brothers", "pit", "dream"]),
        StoryConcept(reference: "John 2:9", summary: "Jesus performs his first miracle, turning water into wine at Cana.", keywords: ["water", "wine", "wedding", "cana", "first miracle", "turned"]),
        StoryConcept(reference: "Matthew 14:25", summary: "Jesus walks on water during a storm on the sea.", keywords: ["walk", "walking", "water", "sea", "peter", "boat", "storm", "sink"]),
        StoryConcept(reference: "John 6:11", summary: "Jesus feeds five thousand people with five loaves and two fish.", keywords: ["five thousand", "5000", "loaves", "bread", "two fish", "feed", "fed", "basket"]),
        StoryConcept(reference: "John 11:43", summary: "Jesus raises Lazarus from the dead after four days in the tomb.", keywords: ["lazarus", "dead", "tomb", "come forth", "four days", "raised", "resurrect"]),
        StoryConcept(reference: "Luke 19:4", summary: "Zacchaeus climbs a sycamore tree to see Jesus.", keywords: ["zacchaeus", "short", "tree", "sycamore", "climb", "climbed", "tax collector"]),
        StoryConcept(reference: "Luke 15:20", summary: "The prodigal son returns home and is welcomed by his father.", keywords: ["prodigal", "son", "ran away", "pigs", "inheritance", "father", "returned"]),
        StoryConcept(reference: "Luke 10:33", summary: "The Good Samaritan stops to care for the wounded traveler.", keywords: ["good samaritan", "samaritan", "robbed", "beaten", "neighbor", "helped"]),
        StoryConcept(reference: "Acts 9:3", summary: "Saul encounters a blinding light from heaven on the road to Damascus.", keywords: ["saul", "paul", "damascus", "road", "blind", "blinding light", "persecut"]),
        StoryConcept(reference: "Acts 2:3", summary: "The Holy Spirit comes at Pentecost with tongues of fire.", keywords: ["pentecost", "tongues", "fire", "holy spirit", "upper room", "wind"]),
        StoryConcept(reference: "Matthew 6:9", summary: "Jesus teaches the disciples the Lord's Prayer.", keywords: ["lords prayer", "our father", "hallowed", "daily bread", "forgive", "trespass"]),
        StoryConcept(reference: "Ephesians 6:11", summary: "Paul describes putting on the whole armor of God.", keywords: ["armor", "armour", "shield", "sword", "helmet", "breastplate", "belt"]),
        StoryConcept(reference: "Genesis 11:9", summary: "God confuses human languages at the Tower of Babel.", keywords: ["tower", "babel", "language", "languages", "scattered"]),
        StoryConcept(reference: "Genesis 22:13", summary: "God provides a ram in the thicket when Abraham offers Isaac.", keywords: ["abraham", "isaac", "sacrifice", "ram", "altar", "bush", "thicket"]),
        StoryConcept(reference: "1 Kings 18:38", summary: "Fire falls from heaven on Elijah's altar on Mount Carmel.", keywords: ["elijah", "fire", "heaven", "baal", "carmel", "altar", "prophets"]),
        StoryConcept(reference: "2 Kings 6:6", summary: "Elisha makes an iron axe head float on the water.", keywords: ["elisha", "axe", "ax", "float", "iron", "water", "stick"]),
        StoryConcept(reference: "Matthew 28:6", summary: "The angel announces that Jesus has risen from the empty tomb.", keywords: ["empty tomb", "risen", "resurrection", "stone rolled", "easter", "alive"]),
        StoryConcept(reference: "Luke 2:7", summary: "Jesus is born in Bethlehem and laid in a manger.", keywords: ["born", "bethlehem", "manger", "christmas", "mary", "inn", "swaddling"])
    ]
}
