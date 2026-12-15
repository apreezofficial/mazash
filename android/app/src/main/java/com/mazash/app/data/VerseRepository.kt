package com.mazash.app.data

import android.content.Context
import com.google.gson.Gson
import com.google.gson.reflect.TypeToken
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

data class DemoSample(val label: String, val spoken: String)
data class TestCallCase(val title: String, val spokenInput: String, val expectedReference: String)

class VerseRepository(context: Context) {
    private val appContext = context.applicationContext
    private val prefs = appContext.getSharedPreferences("mazash_store", Context.MODE_PRIVATE)
    private val gson = Gson()

    val books: List<BibleBook> = loadFullBibleBooks()
    val corpus: List<BibleVerse> = if (books.isNotEmpty()) {
        books.flatMap { book ->
            (1..book.chapterCount).flatMap { ch -> book.versesInChapter(ch) }
        }
    } else {
        loadStarterVerses()
    }

    private val _history = MutableStateFlow(loadHistory())
    val history: StateFlow<List<IdentifiedVerseRecord>> = _history.asStateFlow()

    val demoSamples: List<DemoSample> = listOf(
        DemoSample("Sermon clip · Psalm 23:1", "The Lord is my shepherd I shall not want"),
        DemoSample("Worship clip · John 3:16", "For God so loved the world that he gave his only begotten son"),
        DemoSample("Encouragement · Philippians 4:13", "I can do all things through Christ who strengthens me"),
        DemoSample("Devotional · Jeremiah 29:11", "For I know the thoughts that I think toward you thoughts of peace"),
        DemoSample("Prayer · Isaiah 40:31", "They that wait upon the Lord shall renew their strength and mount up with wings as eagles")
    )

    val testCallSuite: List<TestCallCase> = listOf(
        TestCallCase("Modern phrasing (Phil 4:13)", "I can do all things through Christ who strengthens me", "Philippians 4:13"),
        TestCallCase("Classic quote (John 3:16)", "For God so loved the world that he gave his only begotten son", "John 3:16"),
        TestCallCase("ASR typo (Psalm 23:1)", "The Lord is my shepard I shall not want", "Psalms 23:1"),
        TestCallCase("Direct reference (Rom 8:28)", "Rom 8:28", "Romans 8:28"),
        TestCallCase("Old Testament (Isa 40:31)", "mount up with wings as eagles they shall run and not be weary", "Isaiah 40:31"),
        TestCallCase("Short quote (John 11:35)", "Jesus wept", "John 11:35")
    )

    fun recordMatch(match: VerseMatch, saved: Boolean = false): IdentifiedVerseRecord {
        val record = IdentifiedVerseRecord.fromMatch(match, isSaved = saved)
        val updated = listOf(record) + _history.value
        saveHistory(updated)
        return record
    }

    fun toggleSaved(recordId: String) {
        val updated = _history.value.map { item ->
            if (item.id == recordId) item.copy(isSaved = !item.isSaved) else item
        }
        saveHistory(updated)
    }

    fun toggleSavedForVerse(match: VerseMatch) {
        val existing = _history.value.firstOrNull { it.verseId == match.verse.id }
        if (existing != null) {
            toggleSaved(existing.id)
        } else {
            recordMatch(match, saved = true)
        }
    }

    fun updateTheme(recordId: String, themeIndex: Int) {
        val updated = _history.value.map { item ->
            if (item.id == recordId) item.copy(themeIndex = themeIndex) else item
        }
        saveHistory(updated)
    }

    fun addNote(recordId: String, text: String) {
        val trimmed = text.trim()
        if (trimmed.isEmpty()) return
        val updated = _history.value.map { item ->
            if (item.id == recordId) {
                item.copy(notes = listOf(VerseNote(text = trimmed)) + item.notes)
            } else {
                item
            }
        }
        saveHistory(updated)
    }

    fun deleteRecord(recordId: String) {
        val updated = _history.value.filterNot { it.id == recordId }
        saveHistory(updated)
    }

    private fun loadFullBibleBooks(): List<BibleBook> {
        return try {
            val json = appContext.assets.open("kjv_bible.json").bufferedReader().use { it.readText() }
            val type = object : TypeToken<List<BibleBook>>() {}.type
            gson.fromJson<List<BibleBook>>(json, type) ?: emptyList()
        } catch (_: Exception) {
            emptyList()
        }
    }

    private fun loadStarterVerses(): List<BibleVerse> {
        return try {
            val json = appContext.assets.open("verses.json").bufferedReader().use { it.readText() }
            val type = object : TypeToken<List<BibleVerse>>() {}.type
            gson.fromJson<List<BibleVerse>>(json, type) ?: emptyList()
        } catch (_: Exception) {
            emptyList()
        }
    }

    private fun loadHistory(): List<IdentifiedVerseRecord> {
        val raw = prefs.getString(KEY_HISTORY, null) ?: return emptyList()
        return try {
            val type = object : TypeToken<List<IdentifiedVerseRecord>>() {}.type
            gson.fromJson<List<IdentifiedVerseRecord>>(raw, type) ?: emptyList()
        } catch (_: Exception) {
            emptyList()
        }
    }

    private fun saveHistory(records: List<IdentifiedVerseRecord>) {
        _history.value = records
        prefs.edit().putString(KEY_HISTORY, gson.toJson(records)).apply()
    }

    companion object {
        private const val KEY_HISTORY = "identified_verses_v1"
    }
}
