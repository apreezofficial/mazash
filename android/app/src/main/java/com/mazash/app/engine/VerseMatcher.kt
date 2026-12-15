package com.mazash.app.engine

import com.mazash.app.data.BibleVerse
import com.mazash.app.data.VerseMatch
import kotlin.math.abs
import kotlin.math.ln
import kotlin.math.max
import kotlin.math.min

/**
 * High-speed inverted-index Bible verse recognition engine ("Shazam for Bible verses").
 * Supports casual speech, accents, and filler words via sliding-window scoring,
 * phonetic Soundex fallback, stemming, and modern-to-KJV normalization.
 */
class VerseMatcher(verses: List<BibleVerse>) {
    private data class IndexedVerse(
        val verse: BibleVerse,
        val normalizedText: String,
        val tokens: List<String>,
        val contentTokens: Set<String>,
        val phoneticTokens: Set<String>,
        val bigrams: Set<String>
    )

    private val entries: List<IndexedVerse>
    private val invertedIndex: Map<String, List<Int>>
    private val phoneticIndex: Map<String, List<Int>>
    private val idf: Map<String, Double>
    private val referenceLookup: Map<String, Int>

    init {
        val builtEntries = ArrayList<IndexedVerse>(verses.size)
        val postings = HashMap<String, MutableList<Int>>()
        val soundexPostings = HashMap<String, MutableList<Int>>()
        val refs = HashMap<String, Int>(verses.size)

        verses.forEachIndexed { idx, verse ->
            val tokens = tokenize(verse.text)
            val content = tokens.filterNot { it in stopWords }.toSet()
            val indexTokens = content.ifEmpty { tokens.toSet() }
            val phonetics = indexTokens.mapNotNull(::soundex).toSet()
            val bigrams = makeBigrams(tokens)
            builtEntries.add(IndexedVerse(verse, tokens.joinToString(" "), tokens, content, phonetics, bigrams))

            val normBook = normalizeBookName(verse.book)
            refs["$normBook|${verse.chapter}|${verse.verse}"] = idx

            for (token in indexTokens) {
                postings.getOrPut(token) { ArrayList() }.add(idx)
            }
            for (code in phonetics) {
                soundexPostings.getOrPut(code) { ArrayList() }.add(idx)
            }
        }

        val totalDocs = max(verses.size, 1).toDouble()
        val computedIdf = HashMap<String, Double>(postings.size)
        for ((token, docs) in postings) {
            computedIdf[token] = ln((totalDocs + 1.0) / (docs.size.toDouble() + 1.0)) + 1.0
        }

        entries = builtEntries
        invertedIndex = postings
        phoneticIndex = soundexPostings
        idf = computedIdf
        referenceLookup = refs
    }

    fun match(query: String, limit: Int = 5, minConfidence: Double = 0.22): List<VerseMatch> {
        val trimmed = query.trim()
        if (trimmed.isEmpty()) return emptyList()

        matchDirectReference(trimmed)?.let { return listOf(it) }

        val allTokens = tokenize(trimmed)
        if (allTokens.isEmpty()) return emptyList()

        val windows = mutableListOf(allTokens)
        if (allTokens.size > 10) {
            windows.add(allTokens.takeLast(12))
            windows.add(allTokens.takeLast(7))
        } else if (allTokens.size > 6) {
            windows.add(allTokens.takeLast(6))
        }

        val bestByVerse = HashMap<String, VerseMatch>()
        for (window in windows) {
            for (candidate in matchTokens(window, trimmed, limit * 2, minConfidence)) {
                val existing = bestByVerse[candidate.verse.id]
                if (existing == null || candidate.confidence > existing.confidence) {
                    bestByVerse[candidate.verse.id] = candidate
                }
            }
        }

        return bestByVerse.values
            .sortedWith(compareByDescending<VerseMatch> { it.confidence }.thenBy { it.verse.reference })
            .take(limit)
    }

    fun shouldAutoLock(match: VerseMatch, spokenText: String): Boolean {
        val wordCount = tokenize(spokenText).size
        return (match.confidence >= 0.70 && wordCount >= 4) || match.confidence >= 0.90
    }

    private fun matchTokens(
        queryTokens: List<String>,
        rawQuery: String,
        limit: Int,
        minConfidence: Double
    ): List<VerseMatch> {
        val queryNormalized = queryTokens.joinToString(" ")
        val queryContent = queryTokens.filterNot { it in stopWords }.toSet().ifEmpty { queryTokens.toSet() }
        val queryBigrams = makeBigrams(queryTokens)

        val candidateScores = HashMap<Int, Double>()
        for (token in queryContent) {
            val docs = invertedIndex[token]
            if (docs != null) {
                val weight = idf[token] ?: 1.0
                for (docIdx in docs) {
                    candidateScores[docIdx] = (candidateScores[docIdx] ?: 0.0) + weight
                }
            }
            val alts = confusables[token]
            if (alts != null) {
                for (alt in alts) {
                    val altDocs = invertedIndex[alt] ?: continue
                    val weight = (idf[alt] ?: 1.2) * 0.90
                    for (docIdx in altDocs) {
                        candidateScores[docIdx] = (candidateScores[docIdx] ?: 0.0) + weight
                    }
                }
            } else if (docs == null) {
                val code = soundex(token)
                val phoneticDocs = if (code != null) phoneticIndex[code] else null
                if (phoneticDocs != null) {
                    val cap = min(phoneticDocs.size, 350)
                    for (i in 0 until cap) {
                        val docIdx = phoneticDocs[i]
                        candidateScores[docIdx] = (candidateScores[docIdx] ?: 0.0) + 1.35
                    }
                }
            }
        }

        if (candidateScores.isEmpty()) return emptyList()

        val topCandidates = candidateScores.entries
            .sortedByDescending { it.value }
            .take(160)
            .map { it.key }

        return topCandidates.mapNotNull { idx ->
            val entry = entries[idx]
            val score = scoreEntry(entry, queryNormalized, queryTokens, queryContent, queryBigrams)
            if (score >= minConfidence) {
                VerseMatch(entry.verse, min(score, 0.99), rawQuery)
            } else {
                null
            }
        }
            .sortedByDescending { it.confidence }
            .take(limit)
    }

    private fun scoreEntry(
        entry: IndexedVerse,
        queryNormalized: String,
        queryTokens: List<String>,
        queryContent: Set<String>,
        queryBigrams: Set<String>
    ): Double {
        var phraseScore = 0.0
        if (entry.normalizedText == queryNormalized) {
            phraseScore = 0.99
        } else if (queryTokens.size >= 3 && entry.normalizedText.contains(queryNormalized)) {
            val coverage = queryTokens.size.toDouble() / max(entry.tokens.size, 1).toDouble()
            phraseScore = 0.78 + min(0.20, coverage * 0.28)
        } else if (entry.tokens.size >= 4 && queryNormalized.contains(entry.normalizedText)) {
            phraseScore = 0.94
        }

        val effectiveVerse = entry.contentTokens.ifEmpty { entry.tokens.toSet() }
        var matchedWeight = 0.0
        var totalQueryWeight = 0.0
        for (token in queryContent) {
            val w = idf[token] ?: 1.8
            totalQueryWeight += w
            val code = soundex(token)
            when {
                token in effectiveVerse -> matchedWeight += w
                confusables[token]?.any { it in effectiveVerse } == true -> matchedWeight += w * 0.92
                token.length >= 4 && effectiveVerse.any { isFuzzyEqual(token, it) } -> matchedWeight += w * 0.88
                code != null && code in entry.phoneticTokens -> matchedWeight += w * 0.76
            }
        }

        var totalVerseWeight = 0.0
        for (token in effectiveVerse) {
            totalVerseWeight += idf[token] ?: 1.8
        }

        val precision = matchedWeight / max(totalQueryWeight, 0.001)
        val recall = matchedWeight / max(totalVerseWeight, 0.001)
        val f1 = if (precision + recall > 0.0) (2.0 * precision * recall) / (precision + recall) else 0.0

        val bigramScore = if (queryBigrams.isNotEmpty() && entry.bigrams.isNotEmpty()) {
            val shared = queryBigrams.intersect(entry.bigrams).size
            shared.toDouble() / min(queryBigrams.size, entry.bigrams.size).toDouble()
        } else {
            0.0
        }

        val blended = (precision * 0.48) + (f1 * 0.24) + (bigramScore * 0.28)
        val lengthFactor = when {
            queryTokens.size < 2 -> 0.55
            queryTokens.size == 2 -> 0.84
            else -> 1.0
        }
        return max(phraseScore, blended * lengthFactor)
    }

    private fun matchDirectReference(query: String): VerseMatch? {
        val match = referenceRegex.matchEntire(query.lowercase().trim()) ?: return null
        val normBook = normalizeBookName(match.groupValues[1])
        val chapter = match.groupValues[2].toIntOrNull() ?: return null
        val verseNum = match.groupValues[3].toIntOrNull() ?: return null
        val idx = referenceLookup["$normBook|$chapter|$verseNum"] ?: return null
        return VerseMatch(entries[idx].verse, 0.99, query)
    }

    companion object {
        private val nonWordRegex = Regex("[^a-z0-9\\s]")
        private val whitespaceRegex = Regex("\\s+")
        private val referenceRegex = Regex("^([1-3]?\\s*[a-z]+(?:\\s+of\\s+[a-z]+)?)\\s+(\\d+)\\s*[:\\s]\\s*(\\d+)$")

        fun tokenize(text: String): List<String> = nonWordRegex
            .replace(text.lowercase(), " ")
            .trim()
            .split(whitespaceRegex)
            .filter { it.isNotEmpty() }
            .map(::normalizeWord)

        private fun normalizeWord(word: String): String {
            synonymMap[word]?.let { return it }
            if (word.length > 5 && word.endsWith("eth")) return word.dropLast(3)
            if (word.length > 5 && word.endsWith("est")) return word.dropLast(3)
            if (word.length > 5 && word.endsWith("ing")) return word.dropLast(3)
            if (word.length > 4 && word.endsWith("ed")) return word.dropLast(2)
            if (word.length > 4 && word.endsWith("es")) return word.dropLast(2)
            if (word.length > 4 && word.endsWith("s") && !word.endsWith("ss")) return word.dropLast(1)
            return word
        }

        fun soundex(word: String): String? {
            if (word.length < 3 || !word[0].isLetter()) return null
            val sb = StringBuilder().append(word[0])
            var last = soundexDigit(word[0])
            for (i in 1 until word.length) {
                val d = soundexDigit(word[i])
                if (d != '0' && d != last) {
                    sb.append(d)
                    if (sb.length == 4) break
                }
                if (d != '0') last = d
            }
            while (sb.length < 4) sb.append('0')
            return sb.toString()
        }

        private fun soundexDigit(ch: Char): Char = when (ch) {
            'b', 'f', 'p', 'v' -> '1'
            'c', 'g', 'j', 'k', 'q', 's', 'x', 'z' -> '2'
            'd', 't' -> '3'
            'l' -> '4'
            'm', 'n' -> '5'
            'r' -> '6'
            else -> '0'
        }

        private fun normalizeBookName(book: String): String {
            val compact = whitespaceRegex.replace(book.lowercase().replace(".", ""), " ").trim()
            return bookAliases[compact] ?: compact
        }

        private fun makeBigrams(tokens: List<String>): Set<String> {
            if (tokens.size < 2) return emptySet()
            return buildSet {
                for (i in 0 until tokens.size - 1) add("${tokens[i]} ${tokens[i + 1]}")
            }
        }

        private fun isFuzzyEqual(a: String, b: String): Boolean {
            if (abs(a.length - b.length) > 1) return false
            var i = 0; var j = 0; var edits = 0
            while (i < a.length && j < b.length) {
                if (a[i] == b[j]) { i++; j++ }
                else {
                    edits++
                    if (edits > 1) return false
                    when {
                        a.length > b.length -> i++
                        b.length > a.length -> j++
                        else -> { i++; j++ }
                    }
                }
            }
            if (i < a.length || j < b.length) edits++
            return edits <= 1
        }

        private val stopWords = setOf(
            "the", "a", "an", "and", "or", "but", "in", "on", "at", "to", "for",
            "of", "with", "by", "from", "is", "are", "was", "were", "be", "been",
            "it", "that", "this", "i", "me", "my", "we", "our", "you", "your",
            "he", "him", "his", "she", "her", "they", "them", "their", "as", "not",
            "unto", "upon", "shall", "will", "all", "who", "which", "have", "has",
            "um", "uh", "like", "just", "so", "okay", "ok", "yeah", "well"
        )

        private val confusables = mapOf(
            "part" to listOf("path"), "pass" to listOf("path"), "past" to listOf("path"),
            "pat" to listOf("path"), "path" to listOf("part"),
            "law" to listOf("lord"), "laud" to listOf("lord"), "load" to listOf("lord"),
            "fate" to listOf("faith"), "face" to listOf("faith"),
            "piece" to listOf("peace"), "peas" to listOf("peace"),
            "hart" to listOf("heart"), "hard" to listOf("heart"), "hurt" to listOf("heart"),
            "work" to listOf("walk"), "walk" to listOf("work"),
            "graze" to listOf("grace"), "grass" to listOf("grace"),
            "fresh" to listOf("flesh"), "bread" to listOf("breath"),
            "true" to listOf("truth"), "straight" to listOf("strength"), "thrust" to listOf("trust"),
            "some" to listOf("psalm", "psalms"), "shepard" to listOf("shepherd"),
            "life" to listOf("light"), "lite" to listOf("light"),
            "world" to listOf("word"), "word" to listOf("world")
        )

        private val synonymMap = mapOf(
            "thee" to "you", "thou" to "you", "ye" to "you",
            "thy" to "your", "thine" to "your",
            "hath" to "has", "doth" to "does", "saith" to "says", "said" to "says",
            "shalt" to "shall", "wilt" to "will", "art" to "are", "yea" to "yes",
            "charity" to "love", "patient" to "longsuffering",
            "anxious" to "careful", "worried" to "careful", "worry" to "careful",
            "strengthens" to "strengthen", "strengtheneth" to "strengthen",
            "believes" to "believe", "believeth" to "believe",
            "loves" to "love", "loveth" to "love",
            "cares" to "care", "careth" to "care",
            "plans" to "thoughts", "prosper" to "peace",
            "eternal" to "everlasting", "forever" to "everlasting",
            "scared" to "fear", "afraid" to "fear",
            "tired" to "weary", "exhausted" to "weary",
            "lack" to "want", "nothing" to "want",
            "die" to "perish", "guide" to "direct",
            "psalm" to "psalms"
        )

        private val bookAliases = mapOf(
            "gen" to "genesis", "ex" to "exodus", "lev" to "leviticus", "num" to "numbers",
            "deut" to "deuteronomy", "josh" to "joshua", "ps" to "psalms", "psalm" to "psalms",
            "prov" to "proverbs", "eccl" to "ecclesiastes", "isa" to "isaiah", "jer" to "jeremiah",
            "dan" to "daniel", "matt" to "matthew", "mt" to "matthew", "mk" to "mark",
            "lk" to "luke", "jn" to "john", "rom" to "romans",
            "1 cor" to "1 corinthians", "1cor" to "1 corinthians",
            "2 cor" to "2 corinthians", "2cor" to "2 corinthians",
            "gal" to "galatians", "eph" to "ephesians", "phil" to "philippians",
            "col" to "colossians", "1 tim" to "1 timothy", "2 tim" to "2 timothy",
            "heb" to "hebrews", "jas" to "james", "1 pet" to "1 peter", "2 pet" to "2 peter",
            "1 jn" to "1 john", "1john" to "1 john", "rev" to "revelation"
        )
    }
}
