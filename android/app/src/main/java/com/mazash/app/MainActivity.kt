package com.mazash.app

import android.Manifest
import android.content.pm.PackageManager
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Bookmark
import androidx.compose.material.icons.filled.EditNote
import androidx.compose.material.icons.filled.GraphicEq
import androidx.compose.material.icons.filled.History
import androidx.compose.material.icons.filled.MenuBook
import androidx.compose.material3.Icon
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.core.content.ContextCompat
import com.mazash.app.data.VerseMatch
import com.mazash.app.data.VerseRepository
import com.mazash.app.engine.SpeechListeningManager
import com.mazash.app.engine.VerseMatcher
import com.mazash.app.ui.screens.BrowseScreen
import com.mazash.app.ui.screens.HistoryScreen
import com.mazash.app.ui.screens.ListenScreen
import com.mazash.app.ui.screens.SavedScreen
import com.mazash.app.ui.screens.SermonNotesScreen
import com.mazash.app.ui.screens.VerseDetailScreen
import com.mazash.app.ui.theme.MazashColors
import com.mazash.app.ui.theme.MazashTheme

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val repository = VerseRepository(applicationContext)
        val matcher = VerseMatcher(repository.corpus)

        setContent {
            MazashTheme {
                MazashRoot(repository = repository, matcher = matcher)
            }
        }
    }
}

@Composable
private fun MazashRoot(
    repository: VerseRepository,
    matcher: VerseMatcher
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val listener = remember { SpeechListeningManager(context, matcher, scope) }

    DisposableEffect(Unit) {
        onDispose { listener.stopListening() }
    }

    val listeningState by listener.state.collectAsState()
    val history by repository.history.collectAsState()
    val sermonNotes by repository.sermonNotes.collectAsState()

    var selectedTab by remember { mutableIntStateOf(0) }
    var activeSheetMatch by remember { mutableStateOf<VerseMatch?>(null) }
    var selectedRecordId by remember { mutableStateOf<String?>(null) }

    val micPermissionLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestPermission()
    ) { granted ->
        if (granted) {
            listener.startLiveListening()
        }
    }

    LaunchedEffect(listeningState.lockedMatch) {
        listeningState.lockedMatch?.let { match ->
            repository.recordMatch(match)
            activeSheetMatch = match
            listener.consumeLockedMatch()
        }
    }

    val openRecord = remember(history, selectedRecordId) {
        selectedRecordId?.let { id -> history.firstOrNull { it.id == id } }
    }

    if (openRecord != null) {
        VerseDetailScreen(
            record = openRecord,
            onBack = { selectedRecordId = null },
            onToggleSave = { repository.toggleSaved(openRecord.id) },
            onUpdateTheme = { theme -> repository.updateTheme(openRecord.id, theme) },
            onAddNote = { text -> repository.addNote(openRecord.id, text) },
            onDelete = {
                repository.deleteRecord(openRecord.id)
                selectedRecordId = null
            }
        )
        return
    }

    val isSheetSaved = remember(history, activeSheetMatch) {
        val id = activeSheetMatch?.verse?.id ?: return@remember false
        history.firstOrNull { it.verseId == id }?.isSaved == true
    }

    Scaffold(
        containerColor = MazashColors.Canvas,
        bottomBar = {
            NavigationBar(containerColor = MazashColors.Canvas) {
                val tabs = listOf(
                    Triple("Listen", Icons.Default.GraphicEq, 0),
                    Triple("Bible", Icons.Default.MenuBook, 1),
                    Triple("Notes", Icons.Default.EditNote, 2),
                    Triple("History", Icons.Default.History, 3),
                    Triple("Saved", Icons.Default.Bookmark, 4)
                )
                tabs.forEach { (label, icon, idx) ->
                    NavigationBarItem(
                        selected = selectedTab == idx,
                        onClick = { selectedTab = idx },
                        icon = { Icon(icon, contentDescription = label) },
                        label = { Text(label) },
                        colors = NavigationBarItemDefaults.colors(
                            selectedIconColor = MazashColors.Accent,
                            selectedTextColor = MazashColors.Accent,
                            unselectedIconColor = MazashColors.TextSecondary,
                            unselectedTextColor = MazashColors.TextSecondary,
                            indicatorColor = MazashColors.Accent.copy(alpha = 0.16f)
                        )
                    )
                }
            }
        }
    ) { innerPadding ->
        Box(modifier = Modifier.padding(innerPadding)) {
            when (selectedTab) {
                0 -> ListenScreen(
                    listeningState = listeningState,
                    history = history,
                    onTapOrb = {
                        if (listeningState.isListening) {
                            listener.stopListening()
                        } else {
                            val hasMic = ContextCompat.checkSelfPermission(
                                context,
                                Manifest.permission.RECORD_AUDIO
                            ) == PackageManager.PERMISSION_GRANTED
                            if (hasMic) {
                                listener.startLiveListening()
                            } else {
                                micPermissionLauncher.launch(Manifest.permission.RECORD_AUDIO)
                            }
                        }
                    },
                    onIdentifyManual = { query ->
                        val matches = listener.identifyManualText(query)
                        matches.firstOrNull()?.let {
                            repository.recordMatch(it)
                            activeSheetMatch = it
                            listener.consumeLockedMatch()
                        }
                    },
                    onSelectCandidate = { match ->
                        listener.stopListening()
                        repository.recordMatch(match)
                        activeSheetMatch = match
                    },
                    onOpenRecord = { record -> selectedRecordId = record.id },
                    activeSheetMatch = activeSheetMatch,
                    isSheetSaved = isSheetSaved,
                    onDismissSheet = { activeSheetMatch = null },
                    onToggleSaveSheet = { match -> repository.toggleSavedForVerse(match) }
                )

                1 -> BrowseScreen(
                    books = repository.books,
                    matcher = matcher,
                    onSelectVerse = { match ->
                        activeSheetMatch = match
                        selectedTab = 0
                    }
                )

                2 -> SermonNotesScreen(
                    notes = sermonNotes,
                    onSaveNote = { repository.saveSermonNote(it) },
                    onDeleteNote = { repository.deleteSermonNote(it) }
                )

                3 -> HistoryScreen(
                    history = history,
                    onOpenRecord = { record -> selectedRecordId = record.id }
                )

                4 -> SavedScreen(
                    saved = history.filter { it.isSaved },
                    onOpenRecord = { record -> selectedRecordId = record.id }
                )
            }
        }
    }
}
