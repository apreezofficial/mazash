package com.mazash.app.data

import android.content.Context
import com.google.gson.Gson
import com.google.gson.reflect.TypeToken
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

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

    private val _sermonNotes = MutableStateFlow(loadSermonNotes())
    val sermonNotes: StateFlow<List<SermonNote>> = _sermonNotes.asStateFlow()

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

    fun saveSermonNote(note: SermonNote) {
        val current = _sermonNotes.value
        val updated = if (current.any { it.id == note.id }) {
            current.map { if (it.id == note.id) note else it }
        } else {
            listOf(note) + current
        }
        _sermonNotes.value = updated
        prefs.edit().putString(KEY_SERMON_NOTES, gson.toJson(updated)).apply()
    }

    fun deleteSermonNote(noteId: String) {
        val updated = _sermonNotes.value.filterNot { it.id == noteId }
        _sermonNotes.value = updated
        prefs.edit().putString(KEY_SERMON_NOTES, gson.toJson(updated)).apply()
    }

    private fun loadSermonNotes(): List<SermonNote> {
        val raw = prefs.getString(KEY_SERMON_NOTES, null) ?: return emptyList()
        return try {
            val type = object : TypeToken<List<SermonNote>>() {}.type
            gson.fromJson<List<SermonNote>>(raw, type) ?: emptyList()
        } catch (_: Exception) {
            emptyList()
        }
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
        private const val KEY_SERMON_NOTES = "sermon_notes_v1"
    }
}
