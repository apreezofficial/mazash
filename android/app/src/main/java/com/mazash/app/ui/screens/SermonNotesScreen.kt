package com.mazash.app.ui.screens

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Add
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.mazash.app.data.SermonNote
import com.mazash.app.ui.theme.MazashColors

@Composable
fun SermonNotesScreen(
    notes: List<SermonNote>,
    onSaveNote: (SermonNote) -> Unit,
    onDeleteNote: (String) -> Unit
) {
    var editingNote by remember { mutableStateOf<SermonNote?>(null) }

    if (editingNote != null) {
        val current = editingNote!!
        var title by remember(current.id) { mutableStateOf(current.title) }
        var speaker by remember(current.id) { mutableStateOf(current.speaker) }
        var body by remember(current.id) { mutableStateOf(current.body) }

        Column(
            modifier = Modifier
                .fillMaxSize()
                .background(MazashColors.Canvas)
                .padding(20.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                IconButton(onClick = {
                    onSaveNote(current.copy(title = title, speaker = speaker, body = body))
                    editingNote = null
                }) {
                    Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Back", tint = Color.White)
                }
                Text("Sermon Note", fontSize = 22.sp, fontWeight = FontWeight.Bold, color = MazashColors.TextPrimary)
                Spacer(Modifier.weight(1f))
                TextButton(onClick = {
                    onSaveNote(current.copy(title = title, speaker = speaker, body = body))
                    editingNote = null
                }) {
                    Text("Save", color = MazashColors.Accent, fontWeight = FontWeight.Bold)
                }
            }

            OutlinedTextField(
                value = title,
                onValueChange = { title = it },
                placeholder = { Text("Sermon title") },
                singleLine = true,
                modifier = Modifier.fillMaxWidth()
            )
            OutlinedTextField(
                value = speaker,
                onValueChange = { speaker = it },
                placeholder = { Text("Speaker / Preacher") },
                singleLine = true,
                modifier = Modifier.fillMaxWidth()
            )
            OutlinedTextField(
                value = body,
                onValueChange = { body = it },
                placeholder = { Text("Write your sermon notes…") },
                minLines = 8,
                modifier = Modifier
                    .fillMaxWidth()
                    .weight(1f)
            )
            TextButton(
                onClick = {
                    onDeleteNote(current.id)
                    editingNote = null
                },
                modifier = Modifier.fillMaxWidth()
            ) {
                Text("Delete note", color = Color(0xFFFF453A))
            }
        }
        return
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(MazashColors.Canvas)
            .padding(20.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = "Notes",
                fontSize = 32.sp,
                fontWeight = FontWeight.Bold,
                color = MazashColors.TextPrimary,
                modifier = Modifier.weight(1f)
            )
            Button(
                onClick = { editingNote = SermonNote() },
                colors = ButtonDefaults.buttonColors(containerColor = MazashColors.Accent),
                shape = RoundedCornerShape(14.dp)
            ) {
                Icon(Icons.Default.Add, contentDescription = "New note")
            }
        }

        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(24.dp))
                .background(MazashColors.HeroCard)
                .padding(22.dp),
            verticalArrangement = Arrangement.spacedBy(6.dp)
        ) {
            Text("SERMON NOTES", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = MazashColors.TextOnHeroSecondary)
            Text("Capture the word as you hear it.", fontSize = 26.sp, lineHeight = 32.sp, fontWeight = FontWeight.Bold, color = MazashColors.TextOnHero)
            Text("${notes.size} sermon notes saved", fontSize = 12.sp, color = MazashColors.TextOnHeroSecondary)
        }

        if (notes.isEmpty()) {
            Spacer(Modifier.height(12.dp))
            Text("Tap + to start taking sermon notes.", color = MazashColors.TextSecondary, fontSize = 14.sp)
        } else {
            LazyColumn(
                verticalArrangement = Arrangement.spacedBy(12.dp),
                modifier = Modifier.fillMaxSize()
            ) {
                items(notes, key = { it.id }) { note ->
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(16.dp))
                            .background(MazashColors.Card)
                            .clickable { editingNote = note }
                            .padding(16.dp),
                        verticalArrangement = Arrangement.spacedBy(4.dp)
                    ) {
                        Text(
                            text = note.title.ifBlank { "Untitled Sermon" },
                            fontSize = 16.sp,
                            fontWeight = FontWeight.Bold,
                            color = MazashColors.TextPrimary
                        )
                        if (note.speaker.isNotBlank()) {
                            Text(note.speaker, fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = MazashColors.Accent)
                        }
                        if (note.body.isNotBlank()) {
                            Text(
                                text = note.body,
                                fontSize = 13.sp,
                                color = MazashColors.TextSecondary,
                                maxLines = 3,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                    }
                }
            }
        }
    }
}
