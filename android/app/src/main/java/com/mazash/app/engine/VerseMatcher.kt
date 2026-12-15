package com.mazash.app.engine

import com.mazash.app.data.BibleVerse
import com.mazash.app.data.VerseMatch
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/**
 * On-device Bible verse recognition engine ("Shazam for Bible verses").
 * Supports reference parsing, modern/KJV normalization, phrase alignment,
 * bigram overlap, and single-edit fuzzy tolerance for speech-to-text errors.
 */
class VerseMatcher(verses: List<BibleVerse>) {
    private data class IndexedVerse(
        val verse: BibleVerse,
        val normalizedText: String,
        val tokens: List<String>,
        val contentTokens: Set<String>,
        val bigrams: Set<String>,
        val normalizedBook: String
    )

    private val indexed: List<IndexedVerse> = verses.map { verse ->
        val tokens = tokenize(verse.text)
        IndexedVerse(
            verse = verse,
            normalizedText = tokens.joinToString(" "),
            tokens = tokens,
            contentTokens = tokens.filterNot { it in stopWords }.toSet(),
            bigrams = makeBigrams(tokens),
            normalizedBook = normalizeBookName(verse.book)
        )
    }

    fun match(query: String, limit: Int = 5, minConfidence: Double = 0.28): List<VerseMatch> {
        val trimmed = query.trim()
        if (trimmed.isEmpty()) return emptyList()

        matchDirectReference(trimmed)?.let { return listOf(it) }

        val queryTokens = tokenize(trimmed)
        if (queryTokens.isEmpty()) return emptyList()

        val queryNormalized = queryTokens.joinToString(" ")
        val queryContent = queryTokens.filterNot { it in stopWords }.toSet()
        val queryBigrams = makeBigrams(queryTokens)

        return indexed.mapNotNull { entry ->
            val score = scoreEntry(entry, queryNormalized, queryTokens, queryContent, queryBigrams)
            if (score >= minConfidence) {
                VerseMatch(entry.verse, min(score, 0.99), trimmed)
            } else {
                null
            }
        }
            .sortedWith(compareByDescending<VerseMatch> { it.confidence }.thenBy { it.verse.reference })
            .take(limit)
    }

    fun shouldAutoLock(match: VerseMatch, spokenText: String): Boolean {
        val wordCount = tokenize(spokenText).size
        return (match.confidence >= 0.72 && wordCount >= 4) || match.confidence >= 0.90
    }

    private fun scoreEntry(
        entry: IndexedVerse,
        queryNormalized: String,
        queryTokens: List<String>,
        queryContent: Set<String>,
        queryBigrams: Set<String>
    ): Double {
        var phraseScore = 0.0
        if (queryTokens.size >= 3 && entry.normalizedText.contains(queryNormalized)) {
            val coverage = queryTokens.size.toDouble() / max(entry.tokens.size, 1).toDouble()
            phraseScore = 0.76 + min(0.22, coverage * 0.30)
        } else if (entry.tokens.size >= 4 && queryNormalized.contains(entry.normalizedText)) {
            phraseScore = 0.94
        }

        val effectiveQuery = queryContent.ifEmpty { queryTokens.toSet() }
        val effectiveVerse = entry.contentTokens.ifEmpty { entry.tokens.toSet() }

        var matched = 0.0
        for (token in effectiveQuery) {
            if (token in effectiveVerse) {
                matched += 1.0
            } else if (token.length >= 5 && effectiveVerse.any { isFuzzyEqual(token, it) }) {
                matched += 0.85
            }
        }

        val precision = matched / max(effectiveQuery.size, 1).toDouble()
        val recall = matched / max(effectiveVerse.size, 1).toDouble()
        val f1 = if (precision + recall > 0.0) (2.0 * precision * recall) / (precision + recall) else 0.0

        val bigramScore = if (queryBigrams.isNotEmpty() && entry.bigrams.isNotEmpty()) {
            val shared = queryBigrams.intersect(entry.bigrams).size
            shared.toDouble() / min(queryBigrams.size, entry.bigrams.size).toDouble()
        } else {
            0.0
        }

        val blended = (precision * 0.45) + (f1 * 0.25) + (bigramScore * 0.30)
        val lengthFactor = if (queryTokens.size < 3) 0.65 else 1.0
        return max(phraseScore, blended * lengthFactor)
    }

    private fun matchDirectReference(query: String): VerseMatch? {
        val match = referenceRegex.matchEntire(query.lowercase().trim()) ?: return null
        val rawBook = match.groupValues[1]
        val chapter = match.groupValues[2].toIntOrNull() ?: return null
        val verseNum = match.groupValues[3].toIntOrNull() ?: return null
        val normBook = normalizeBookName(rawBook)

        val found = indexed.firstOrNull {
            (it.normalizedBook == normBook || it.normalizedBook.startsWith(normBook)) &&
                it.verse.chapter == chapter &&
                it.verse.verse == verseNum
        } ?: return null

        return VerseMatch(found.verse, 0.99, query)
    }

    companion object {
        private val nonWordRegex = Regex("[^a-z0-9\\s]")
        private val whitespaceRegex = Regex("\\s+")
        private val referenceRegex = Regex("^([1-3]?\\s*[a-z]+)\\s+(\\d+)\\s*[:\\s]\\s*(\\d+)$")

        fun tokenize(text: String): List<String> {
            return nonWordRegex
                .replace(text.lowercase(), " ")
                .trim()
                .split(whitespaceRegex)
                .filter { it.isNotEmpty() }
                .map(::normalizeWord)
        }

        private fun normalizeWord(word: String): String {
            synonymMap[word]?.let { return it }
            if (word.length > 5 && word.endsWith("eth")) return word.dropLast(3)
            if (word.length > 5 && word.endsWith("est")) return word.dropLast(3)
            return word
        }

        private fun normalizeBookName(book: String): String {
            val compact = whitespaceRegex.replace(book.lowercase().replace(".", ""), " ").trim()
            return bookAliases[compact] ?: compact
        }

        private fun makeBigrams(tokens: List<String>): Set<String> {
            if (tokens.size < 2) return emptySet()
            return buildSet {
                for (i in 0 until tokens.size - 1) {
                    add("${tokens[i]} ${tokens[i + 1]}")
                }
            }
        }

        private fun isFuzzyEqual(a: String, b: String): Boolean {
            if (abs(a.length - b.length) > 1) return false
            var i = 0
            var j = 0
            var edits = 0
            while (i < a.length && j < b.length) {
                if (a[i] == b[j]) {
                    i++; j++
                } else {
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
            "unto", "upon", "shall", "will", "all", "who", "which", "have", "has"
        )

        private val synonymMap = mapOf(
            "thee" to "you",
            "thou" to "you",
            "ye" to "you",
            "thy" to "your",
            "thine" to "your",
            "hath" to "has",
            "doth" to "does",
            "saith" to "says",
            "shalt" to "shall",
            "wilt" to "will",
            "art" to "are",
            "yea" to "yes",
            "charity" to "love",
            "patient" to "longsuffering",
            "anxious" to "careful",
            "worried" to "careful",
            "strengthens" to "strengthen",
            "strengtheneth" to "strengthen",
            "believes" to "believe",
            "believeth" to "believe",
            "loves" to "love",
            "loveth" to "love",
            "cares" to "care",
            "careth" to "care",
            "plans" to "thoughts",
            "prosper" to "peace",
            "psalm" to "psalms"
        )

        private val bookAliases = mapOf(
            "gen" to "genesis",
            "ps" to "psalms",
            "psalm" to "psalms",
            "prov" to "proverbs",
            "isa" to "isaiah",
            "jer" to "jeremiah",
            "matt" to "matthew",
            "mt" to "matthew",
            "jn" to "john",
            "rom" to "romans",
            "1 cor" to "1 corinthians",
            "1cor" to "1 corinthians",
            "2 cor" to "2 corinthians",
            "2cor" to "2 corinthians",
            "gal" to "galatians",
            "eph" to "ephesians",
            "phil" to "philippians",
            "2 tim" to "2 timothy",
            "2tim" to "2 timothy",
            "heb" to "hebrews",
            "jas" to "james",
            "1 pet" to "1 peter",
            "1pet" to "1 peter",
            "1 jn" to "1 john",
            "1john" to "1 john",
            "rev" to "revelation"
        )
    }
}
