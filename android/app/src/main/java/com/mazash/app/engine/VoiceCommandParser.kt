package com.mazash.app.engine

import com.mazash.app.data.BibleBook
import com.mazash.app.data.BibleVerse

sealed class VoiceCommandResult {
    data class OpenVerse(val verse: BibleVerse, val translation: String = "KJV") : VoiceCommandResult()
    data class OpenPassage(val book: BibleBook, val chapter: Int, val startVerse: Int, val endVerse: Int, val translation: String = "KJV") : VoiceCommandResult()
    data class OpenChapter(val book: BibleBook, val chapter: Int) : VoiceCommandResult()
    data class OutOfRange(val message: String) : VoiceCommandResult()
}

/**
 * Parses spoken or typed Bible navigation commands like:
 * - "open John 3.16", "open John 3:16", "open John 3 16 WEB"
 * - "go to Psalm 23", "read Romans chapter 8"
 */
object VoiceCommandParser {
    private val prefixes = listOf(
        "please open ", "can you open ", "open up ", "open ",
        "go to ", "turn to ", "jump to ", "read me ", "read ",
        "show me ", "show ", "take me to "
    )

    private val rangeRegex = Regex("^([1-3]?\\s*[a-z]+(?:\\s+of\\s+[a-z]+)?)\\s+(\\d+)[\\.:,\\s](\\d+)-(\\d+)$")
    private val verseRegex = Regex("^([1-3]?\\s*[a-z]+(?:\\s+of\\s+[a-z]+)?)\\s+(\\d+)[\\.:,\\s](\\d+)$")
    private val chapterRegex = Regex("^([1-3]?\\s*[a-z]+(?:\\s+of\\s+[a-z]+)?)\\s+(\\d+)$")

    fun parse(input: String, books: List<BibleBook>): VoiceCommandResult? {
        if (input.isBlank() || books.isEmpty()) return null
        var working = input.trim().lowercase()

        for (prefix in prefixes) {
            if (working.startsWith(prefix)) {
                working = working.removePrefix(prefix).trim()
                break
            }
        }

        var translation = "KJV"
        for ((suffix, code) in listOf(" kjv" to "KJV", " web" to "WEB", " bbe" to "BBE", " asv" to "ASV")) {
            if (working.endsWith(suffix)) {
                translation = code
                working = working.removeSuffix(suffix).trim()
                break
            }
        }

        working = working
            .replace(Regex("\\bfirst\\b|\\b1st\\b"), "1")
            .replace(Regex("\\bsecond\\b|\\b2nd\\b"), "2")
            .replace(Regex("\\bthird\\b|\\b3rd\\b"), "3")
            .replace(Regex("\\bchapter\\b"), " ")
            .replace(Regex("\\bverses?\\b"), ":")
            .replace(Regex("\\b(?:to|through|thru)\\b|[–—]"), "-")
            .replace(Regex("\\s*([:\\.-])\\s*"), "$1")
            .replace(Regex("\\s+"), " ")
            .trim { it in " .?!,;" }

        rangeRegex.matchEntire(working)?.let { m ->
            val book = findBook(m.groupValues[1], books) ?: return null
            val chapter = m.groupValues[2].toIntOrNull() ?: return null
            val startV = m.groupValues[3].toIntOrNull() ?: return null
            val endV = m.groupValues[4].toIntOrNull() ?: return null
            if (chapter !in 1..book.chapterCount) {
                return VoiceCommandResult.OutOfRange("${book.name} only has ${book.chapterCount} chapters.")
            }
            val verses = book.versesInChapter(chapter)
            if (startV !in 1..verses.size) {
                return VoiceCommandResult.OutOfRange("${book.name} $chapter only has ${verses.size} verses.")
            }
            val clampedEnd = endV.coerceIn(startV, verses.size)
            return if (startV == clampedEnd) {
                VoiceCommandResult.OpenVerse(verses[startV - 1], translation)
            } else {
                VoiceCommandResult.OpenPassage(book, chapter, startV, clampedEnd, translation)
            }
        }

        verseRegex.matchEntire(working)?.let { m ->
            val book = findBook(m.groupValues[1], books) ?: return null
            val chapter = m.groupValues[2].toIntOrNull() ?: return null
            val verseNum = m.groupValues[3].toIntOrNull() ?: return null
            if (chapter !in 1..book.chapterCount) {
                return VoiceCommandResult.OutOfRange("${book.name} only has ${book.chapterCount} chapters.")
            }
            val verses = book.versesInChapter(chapter)
            if (verseNum !in 1..verses.size) {
                return VoiceCommandResult.OutOfRange("${book.name} $chapter only has ${verses.size} verses.")
            }
            return VoiceCommandResult.OpenVerse(verses[verseNum - 1], translation)
        }

        chapterRegex.matchEntire(working)?.let { m ->
            val book = findBook(m.groupValues[1], books) ?: return null
            val chapter = m.groupValues[2].toIntOrNull() ?: return null
            if (chapter !in 1..book.chapterCount) {
                return VoiceCommandResult.OutOfRange("${book.name} only has ${book.chapterCount} chapters.")
            }
            return VoiceCommandResult.OpenChapter(book, chapter)
        }

        return null
    }

    private fun findBook(raw: String, books: List<BibleBook>): BibleBook? {
        val cleaned = raw.lowercase().replace(".", "").replace(Regex("\\s+"), " ").trim()
        val aliased = aliases[cleaned] ?: cleaned
        return books.firstOrNull { it.name.lowercase() == aliased || it.abbrev.lowercase() == aliased }
            ?: if (aliased.length >= 3) books.firstOrNull { it.name.lowercase().startsWith(aliased) } else null
    }

    private val aliases = mapOf(
        "gen" to "genesis", "ex" to "exodus", "ps" to "psalms", "psalm" to "psalms",
        "prov" to "proverbs", "isa" to "isaiah", "jer" to "jeremiah", "matt" to "matthew",
        "jn" to "john", "rom" to "romans", "1 cor" to "1 corinthians", "2 cor" to "2 corinthians",
        "phil" to "philippians", "heb" to "hebrews", "rev" to "revelation", "revelations" to "revelation"
    )
}
