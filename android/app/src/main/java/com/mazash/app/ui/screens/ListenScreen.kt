package com.mazash.app.ui.screens

import android.content.Intent
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.AutoStories
import androidx.compose.material.icons.filled.Bookmark
import androidx.compose.material.icons.filled.BookmarkBorder
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.ContentCopy
import androidx.compose.material.icons.filled.GraphicEq
import androidx.compose.material.icons.filled.LocalFireDepartment
import androidx.compose.material.icons.filled.Mic
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Share
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.mazash.app.data.DemoSample
import com.mazash.app.data.IdentifiedVerseRecord
import com.mazash.app.data.MazashStats
import com.mazash.app.data.VerseMatch
import com.mazash.app.engine.ListeningUiState
import com.mazash.app.ui.theme.MazashColors
import java.time.LocalDate
import java.time.format.DateTimeFormatter

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ListenScreen(
    listeningState: ListeningUiState,
    history: List<IdentifiedVerseRecord>,
    demoSamples: List<DemoSample>,
    onTapOrb: () -> Unit,
    onDemoSample: (DemoSample) -> Unit,
    onIdentifyManual: (String) -> Unit,
    onSelectCandidate: (VerseMatch) -> Unit,
    onOpenRecord: (IdentifiedVerseRecord) -> Unit,
    activeSheetMatch: VerseMatch?,
    isSheetSaved: Boolean,
    onDismissSheet: () -> Unit,
    onToggleSaveSheet: (VerseMatch) -> Unit
) {
    var showTypeDialog by remember { mutableStateOf(false) }
    var manualQuery by remember { mutableStateOf("") }
    var showDemoMenu by remember { mutableStateOf(false) }

    val streak = remember(history) {
        MazashStats.currentStreak(history.map { it.identifiedAtMillis })
    }
    val todayLabel = remember {
        LocalDate.now().format(DateTimeFormatter.ofPattern("EEEE, MMM d"))
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(MazashColors.Canvas)
            .verticalScroll(rememberScrollState())
            .padding(20.dp),
        verticalArrangement = Arrangement.spacedBy(18.dp)
    ) {
        Text(
            text = "Mazash",
            fontSize = 32.sp,
            fontWeight = FontWeight.Bold,
            color = MazashColors.TextPrimary
        )

        // Accomplivo-inspired light hero card
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(24.dp))
                .background(MazashColors.HeroCard)
                .padding(22.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Text(
                text = todayLabel,
                fontSize = 14.sp,
                color = MazashColors.TextOnHeroSecondary
            )
            Text(
                text = if (listeningState.isListening) "Listening for Scripture..." else "Hear a verse, find it fast.",
                fontSize = 28.sp,
                lineHeight = 34.sp,
                fontWeight = FontWeight.Bold,
                color = MazashColors.TextOnHero
            )
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                Text(
                    text = "${history.size} found",
                    fontSize = 12.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = MazashColors.TextOnHero
                )
                if (streak > 0) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(
                            imageVector = Icons.Default.LocalFireDepartment,
                            contentDescription = null,
                            tint = MazashColors.StreakOrange,
                            modifier = Modifier.size(14.dp)
                        )
                        Spacer(Modifier.width(2.dp))
                        Text(
                            text = "${streak}d streak",
                            fontSize = 12.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = MazashColors.StreakOrange
                        )
                    }
                }
                Spacer(Modifier.weight(1f))
                Text(
                    text = "KJV · WEB · BBE · ASV",
                    fontSize = 11.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = MazashColors.TextOnHero,
                    modifier = Modifier
                        .clip(RoundedCornerShape(99.dp))
                        .background(Color.Black.copy(alpha = 0.08f))
                        .padding(horizontal = 8.dp, vertical = 4.dp)
                )
            }
        }

        // Shazam-style Mazash Orb card
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(24.dp))
                .background(MazashColors.Card)
                .padding(20.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(20.dp)
        ) {
            MazashOrb(
                isListening = listeningState.isListening,
                audioLevel = listeningState.audioLevel,
                onClick = onTapOrb
            )

            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Text(
                    text = when {
                        listeningState.isDemoMode -> "Demo listening..."
                        listeningState.isListening -> "Tap to stop"
                        else -> "Tap to Mazash"
                    },
                    fontSize = 20.sp,
                    fontWeight = FontWeight.Bold,
                    color = MazashColors.TextPrimary
                )
                Spacer(Modifier.height(4.dp))
                Text(
                    text = if (listeningState.isListening) {
                        "Speak or hold your phone near a sermon, reading, or worship song."
                    } else {
                        "Instant on-device Bible verse recognition."
                    },
                    fontSize = 14.sp,
                    color = MazashColors.TextSecondary,
                    textAlign = TextAlign.Center
                )
            }

            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                Surface(
                    onClick = {
                        manualQuery = ""
                        showTypeDialog = true
                    },
                    color = MazashColors.CardElevated,
                    shape = RoundedCornerShape(14.dp),
                    modifier = Modifier.weight(1f)
                ) {
                    Row(
                        modifier = Modifier.padding(vertical = 12.dp, horizontal = 12.dp),
                        horizontalArrangement = Arrangement.Center,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Icon(Icons.Default.Search, contentDescription = null, modifier = Modifier.size(18.dp))
                        Spacer(Modifier.width(6.dp))
                        Text("Type phrase", fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                    }
                }

                Box(modifier = Modifier.weight(1f)) {
                    Surface(
                        onClick = { showDemoMenu = true },
                        color = MazashColors.Accent.copy(alpha = 0.22f),
                        shape = RoundedCornerShape(14.dp),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Row(
                            modifier = Modifier.padding(vertical = 12.dp, horizontal = 12.dp),
                            horizontalArrangement = Arrangement.Center,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Icon(
                                Icons.Default.Mic,
                                contentDescription = null,
                                tint = MazashColors.Accent,
                                modifier = Modifier.size(18.dp)
                            )
                            Spacer(Modifier.width(6.dp))
                            Text(
                                "Demo listen",
                                fontSize = 14.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = MazashColors.Accent
                            )
                        }
                    }

                    DropdownMenu(
                        expanded = showDemoMenu,
                        onDismissRequest = { showDemoMenu = false }
                    ) {
                        demoSamples.forEach { sample ->
                            DropdownMenuItem(
                                text = { Text(sample.label) },
                                onClick = {
                                    showDemoMenu = false
                                    onDemoSample(sample)
                                }
                            )
                        }
                    }
                }
            }
        }

        // Live transcript / error card
        if (listeningState.transcript.isNotBlank() || listeningState.errorMessage != null) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(16.dp))
                    .background(MazashColors.Card)
                    .padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                if (listeningState.errorMessage != null) {
                    Text(
                        text = listeningState.errorMessage,
                        fontSize = 14.sp,
                        color = MazashColors.StreakOrange
                    )
                } else {
                    Row(modifier = Modifier.fillMaxWidth()) {
                        Text(
                            text = "HEARD",
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Bold,
                            color = MazashColors.TextSecondary
                        )
                        Spacer(Modifier.weight(1f))
                        listeningState.liveMatches.firstOrNull()?.let { top ->
                            Text(
                                text = "${top.verse.reference} · ${top.confidencePercent}%",
                                fontSize = 12.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = MazashColors.Accent
                            )
                        }
                    }
                    Text(
                        text = "“${listeningState.transcript}”",
                        fontSize = 15.sp,
                        color = MazashColors.TextPrimary
                    )
                    listeningState.liveMatches.firstOrNull()?.let { top ->
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(12.dp))
                                .background(MazashColors.CardElevated)
                                .clickable { onSelectCandidate(top) }
                                .padding(12.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text(top.verse.reference, fontWeight = FontWeight.Bold, fontSize = 14.sp)
                                Text(
                                    top.verse.text,
                                    fontSize = 12.sp,
                                    color = MazashColors.TextSecondary,
                                    maxLines = 2,
                                    overflow = TextOverflow.Ellipsis
                                )
                            }
                            Icon(
                                Icons.Default.ChevronRight,
                                contentDescription = null,
                                tint = MazashColors.TextSecondary
                            )
                        }
                    }
                }
            }
        }

        // Recent finds preview
        if (history.isNotEmpty()) {
            Text(
                text = "Recent finds",
                fontSize = 20.sp,
                fontWeight = FontWeight.Bold,
                color = MazashColors.TextPrimary
            )
            history.take(3).forEach { record ->
                IdentifiedVerseCard(record = record, onClick = { onOpenRecord(record) })
            }
        }
    }

    if (showTypeDialog) {
        AlertDialog(
            onDismissRequest = { showTypeDialog = false },
            title = { Text("Type to Mazash") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(
                        "Enter a few words you heard or a reference like John 3:16.",
                        fontSize = 13.sp,
                        color = MazashColors.TextSecondary
                    )
                    OutlinedTextField(
                        value = manualQuery,
                        onValueChange = { manualQuery = it },
                        placeholder = { Text("The Lord is my shepherd...") },
                        minLines = 2,
                        maxLines = 4
                    )
                }
            },
            confirmButton = {
                Button(
                    onClick = {
                        val trimmed = manualQuery.trim()
                        if (trimmed.isNotEmpty()) {
                            showTypeDialog = false
                            onIdentifyManual(trimmed)
                        }
                    },
                    colors = ButtonDefaults.buttonColors(containerColor = MazashColors.Accent)
                ) {
                    Text("Identify")
                }
            },
            dismissButton = {
                TextButton(onClick = { showTypeDialog = false }) {
                    Text("Cancel")
                }
            }
        )
    }

    if (activeSheetMatch != null) {
        val context = LocalContext.current
        val clipboard = LocalClipboardManager.current
        ModalBottomSheet(
            onDismissRequest = onDismissSheet,
            containerColor = MazashColors.Canvas
        ) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 20.dp, vertical = 8.dp),
                verticalArrangement = Arrangement.spacedBy(16.dp)
            ) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(24.dp))
                        .background(MazashColors.gradientBrush(activeSheetMatch.verse.themeIndex))
                        .padding(22.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp)
                ) {
                    Row(modifier = Modifier.fillMaxWidth()) {
                        Text(
                            text = "${activeSheetMatch.confidencePercent}% MATCH",
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Bold,
                            color = Color.White,
                            modifier = Modifier
                                .clip(RoundedCornerShape(99.dp))
                                .background(Color.Black.copy(alpha = 0.28f))
                                .padding(horizontal = 10.dp, vertical = 4.dp)
                        )
                        Spacer(Modifier.weight(1f))
                        Text(
                            text = activeSheetMatch.verse.translation,
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Bold,
                            color = Color.White,
                            modifier = Modifier
                                .clip(RoundedCornerShape(99.dp))
                                .background(Color.White.copy(alpha = 0.18f))
                                .padding(horizontal = 10.dp, vertical = 4.dp)
                        )
                    }
                    Text(
                        text = activeSheetMatch.verse.reference,
                        fontSize = 30.sp,
                        fontWeight = FontWeight.Bold,
                        color = Color.White
                    )
                    Text(
                        text = "“${activeSheetMatch.verse.text}”",
                        fontSize = 18.sp,
                        lineHeight = 26.sp,
                        color = Color.White
                    )
                    Text(
                        text = "${activeSheetMatch.verse.category} · ${activeSheetMatch.verse.testament} Testament",
                        fontSize = 12.sp,
                        color = Color.White.copy(alpha = 0.85f)
                    )
                }

                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    Surface(
                        onClick = { onToggleSaveSheet(activeSheetMatch) },
                        color = if (isSheetSaved) MazashColors.Accent else MazashColors.Card,
                        shape = RoundedCornerShape(14.dp),
                        modifier = Modifier.weight(1f)
                    ) {
                        Row(
                            modifier = Modifier.padding(vertical = 12.dp),
                            horizontalArrangement = Arrangement.Center,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Icon(
                                if (isSheetSaved) Icons.Default.Bookmark else Icons.Default.BookmarkBorder,
                                contentDescription = null,
                                modifier = Modifier.size(18.dp)
                            )
                            Spacer(Modifier.width(6.dp))
                            Text(if (isSheetSaved) "Saved" else "Save", fontWeight = FontWeight.SemiBold)
                        }
                    }

                    Surface(
                        onClick = {
                            clipboard.setText(
                                AnnotatedString("${activeSheetMatch.verse.reference} (${activeSheetMatch.verse.translation}) — ${activeSheetMatch.verse.text}")
                            )
                        },
                        color = MazashColors.Card,
                        shape = RoundedCornerShape(14.dp),
                        modifier = Modifier.weight(1f)
                    ) {
                        Row(
                            modifier = Modifier.padding(vertical = 12.dp),
                            horizontalArrangement = Arrangement.Center,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Icon(Icons.Default.ContentCopy, contentDescription = null, modifier = Modifier.size(18.dp))
                            Spacer(Modifier.width(6.dp))
                            Text("Copy", fontWeight = FontWeight.SemiBold)
                        }
                    }

                    Surface(
                        onClick = {
                            val shareText = "${activeSheetMatch.verse.reference} (${activeSheetMatch.verse.translation})\n“${activeSheetMatch.verse.text}”\n— Found with Mazash"
                            val intent = Intent(Intent.ACTION_SEND).apply {
                                type = "text/plain"
                                putExtra(Intent.EXTRA_TEXT, shareText)
                            }
                            context.startActivity(Intent.createChooser(intent, "Share verse"))
                        },
                        color = MazashColors.Card,
                        shape = RoundedCornerShape(14.dp),
                        modifier = Modifier.weight(1f)
                    ) {
                        Row(
                            modifier = Modifier.padding(vertical = 12.dp),
                            horizontalArrangement = Arrangement.Center,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Icon(Icons.Default.Share, contentDescription = null, modifier = Modifier.size(18.dp))
                            Spacer(Modifier.width(6.dp))
                            Text("Share", fontWeight = FontWeight.SemiBold)
                        }
                    }
                }

                Spacer(Modifier.height(16.dp))
            }
        }
    }
}

@Composable
private fun MazashOrb(
    isListening: Boolean,
    audioLevel: Float,
    onClick: () -> Unit
) {
    val infinite = rememberInfiniteTransition(label = "orbIdle")
    val idleScale by infinite.animateFloat(
        initialValue = 0.96f,
        targetValue = 1.06f,
        animationSpec = infiniteRepeatable(
            animation = tween(2200),
            repeatMode = RepeatMode.Reverse
        ),
        label = "idleScale"
    )
    val dynamicScale by animateFloatAsState(
        targetValue = if (isListening) 1.0f + audioLevel * 0.28f else idleScale,
        animationSpec = tween(180),
        label = "dynamicScale"
    )

    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .size(210.dp)
            .clickable(onClick = onClick)
    ) {
        Box(
            modifier = Modifier
                .size(204.dp)
                .scale(dynamicScale * 1.06f)
                .clip(CircleShape)
                .background(MazashColors.Accent.copy(alpha = if (isListening) 0.16f else 0.08f))
        )
        Box(
            modifier = Modifier
                .size(160.dp)
                .scale(dynamicScale)
                .clip(CircleShape)
                .background(MazashColors.Accent.copy(alpha = if (isListening) 0.28f else 0.16f))
        )
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .size(124.dp)
                .shadow(if (isListening) 24.dp else 10.dp, CircleShape)
                .clip(CircleShape)
                .background(
                    Brush.linearGradient(
                        listOf(MazashColors.Accent, MazashColors.AccentDeep)
                    )
                )
        ) {
            Icon(
                imageVector = if (isListening) Icons.Default.GraphicEq else Icons.Default.AutoStories,
                contentDescription = if (isListening) "Stop listening" else "Tap to Mazash",
                tint = Color.White,
                modifier = Modifier.size(44.dp)
            )
        }
    }
}
