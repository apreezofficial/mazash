package com.mazash.app.data

import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.UUID
import kotlin.math.roundToInt

data class BibleVerse(
    val id: String,
    val book: String,
    val chapter: Int,
    val verse: Int,
    val testament: String,
    val category: String,
    val translation: String,
    val text: String,
    val themeIndex: Int
) {
    val reference: String
        get() = "$book $chapter:$verse"
}

data class VerseMatch(
    val verse: BibleVerse,
    val confidence: Double,
    val matchedQuery: String
) {
    val confidencePercent: Int
        get() = (confidence.coerceIn(0.0, 1.0) * 100.0).roundToInt()
}

data class VerseNote(
    val id: String = UUID.randomUUID().toString(),
    val text: String,
    val timestampMillis: Long = System.currentTimeMillis()
)

data class IdentifiedVerseRecord(
    val id: String = UUID.randomUUID().toString(),
    val verseId: String,
    val book: String,
    val chapter: Int,
    val verseNumber: Int,
    val testament: String,
    val category: String,
    val translation: String,
    val text: String,
    val heardSnippet: String,
    val confidence: Double,
    val identifiedAtMillis: Long = System.currentTimeMillis(),
    val isSaved: Boolean = false,
    val themeIndex: Int = 0,
    val notes: List<VerseNote> = emptyList()
) {
    val reference: String
        get() = "$book $chapter:$verseNumber"

    val confidencePercent: Int
        get() = (confidence.coerceIn(0.0, 1.0) * 100.0).roundToInt()

    companion object {
        fun fromMatch(match: VerseMatch, isSaved: Boolean = false): IdentifiedVerseRecord {
            return IdentifiedVerseRecord(
                verseId = match.verse.id,
                book = match.verse.book,
                chapter = match.verse.chapter,
                verseNumber = match.verse.verse,
                testament = match.verse.testament,
                category = match.verse.category,
                translation = match.verse.translation,
                text = match.verse.text,
                heardSnippet = match.matchedQuery,
                confidence = match.confidence,
                isSaved = isSaved,
                themeIndex = match.verse.themeIndex
            )
        }
    }
}

data class DailyCount(
    val date: LocalDate,
    val count: Int
)

object MazashStats {
    fun dailyCounts(
        timestampsMillis: List<Long>,
        days: Int = 7,
        zoneId: ZoneId = ZoneId.systemDefault(),
        today: LocalDate = LocalDate.now(zoneId)
    ): List<DailyCount> {
        val grouped = timestampsMillis
            .map { Instant.ofEpochMilli(it).atZone(zoneId).toLocalDate() }
            .groupingBy { it }
            .eachCount()

        return ((days - 1) downTo 0).map { offset ->
            val day = today.minusDays(offset.toLong())
            DailyCount(date = day, count = grouped[day] ?: 0)
        }
    }

    fun currentStreak(
        timestampsMillis: List<Long>,
        zoneId: ZoneId = ZoneId.systemDefault(),
        today: LocalDate = LocalDate.now(zoneId)
    ): Int {
        val days = timestampsMillis
            .map { Instant.ofEpochMilli(it).atZone(zoneId).toLocalDate() }
            .toSet()

        var cursor = when {
            days.contains(today) -> today
            days.contains(today.minusDays(1)) -> today.minusDays(1)
            else -> return 0
        }

        var streak = 0
        while (days.contains(cursor)) {
            streak++
            cursor = cursor.minusDays(1)
        }
        return streak
    }
}
