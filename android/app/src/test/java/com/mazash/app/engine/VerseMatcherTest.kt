package com.mazash.app.engine

import com.mazash.app.data.BibleVerse
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class VerseMatcherTest {
    private val sampleCorpus = listOf(
        BibleVerse("ps-23-1", "Psalms", 23, 1, "Old", "Peace", "KJV", "The LORD is my shepherd; I shall not want.", 1),
        BibleVerse("john-3-16", "John", 3, 16, "New", "Love", "KJV", "For God so loved the world, that he gave his only begotten Son, that whosoever believeth in him should not perish, but have everlasting life.", 3),
        BibleVerse("phil-4-13", "Philippians", 4, 13, "New", "Strength", "KJV", "I can do all things through Christ which strengtheneth me.", 2)
    )

    private val matcher = VerseMatcher(sampleCorpus)

    @Test
    fun matchesDirectReference() {
        val matches = matcher.match("John 3:16")
        assertEquals("john-3-16", matches.first().verse.id)
        assertTrue(matches.first().confidence >= 0.95)
    }

    @Test
    fun matchesModernSpokenPhraseAgainstKjv() {
        val spoken = "I can do all things through Christ who strengthens me"
        val matches = matcher.match(spoken)
        assertEquals("phil-4-13", matches.first().verse.id)
        assertTrue(matcher.shouldAutoLock(matches.first(), spoken))
    }

    @Test
    fun matchesFuzzySpeechRecognitionTypo() {
        val matches = matcher.match("The Lord is my shepard I shall not want")
        assertEquals("ps-23-1", matches.first().verse.id)
    }
}
