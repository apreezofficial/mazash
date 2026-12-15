package com.mazash.app.ui.screens

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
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
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Switch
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
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.mazash.app.data.IdentifiedVerseRecord
import com.mazash.app.ui.theme.MazashColors

@Composable
fun VerseDetailScreen(
    record: IdentifiedVerseRecord,
    onBack: () -> Unit,
    onToggleSave: () -> Unit,
    onUpdateTheme: (Int) -> Unit,
    onAddNote: (String) -> Unit,
    onDelete: () -> Unit
) {
    var noteInput by remember { mutableStateOf("") }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(MazashColors.Canvas)
            .verticalScroll(rememberScrollState())
            .padding(20.dp),
        verticalArrangement = Arrangement.spacedBy(18.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = onBack) {
                Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Back", tint = Color.White)
            }
            Text(
                text = record.reference,
                fontSize = 22.sp,
                fontWeight = FontWeight.Bold,
                color = MazashColors.TextPrimary
            )
        }

        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(20.dp))
                .background(MazashColors.gradientBrush(record.themeIndex))
                .padding(20.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Text(
                text = "${record.category.uppercase()} · ${record.translation}",
                fontSize = 11.sp,
                fontWeight = FontWeight.Bold,
                color = Color.White.copy(alpha = 0.85f)
            )
            Text(
                text = record.reference,
                fontSize = 26.sp,
                fontWeight = FontWeight.Bold,
                color = Color.White
            )
            Text(
                text = "“${record.text}”",
                fontSize = 17.sp,
                lineHeight = 25.sp,
                color = Color.White
            )
        }

        // Accomplivo-inspired gradient theme picker
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(16.dp))
                .background(MazashColors.Card)
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Text("Card theme", fontSize = 14.sp, fontWeight = FontWeight.Bold, color = MazashColors.TextPrimary)
            Row(
                modifier = Modifier.horizontalScroll(rememberScrollState()),
                horizontalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                MazashColors.VerseGradients.indices.forEach { idx ->
                    Box(
                        contentAlignment = Alignment.Center,
                        modifier = Modifier
                            .width(50.dp)
                            .height(36.dp)
                            .clip(RoundedCornerShape(10.dp))
                            .background(MazashColors.gradientBrush(idx))
                            .clickable { onUpdateTheme(idx) }
                    ) {
                        if (record.themeIndex == idx) {
                            Icon(
                                Icons.Default.CheckCircle,
                                contentDescription = null,
                                tint = Color.White,
                                modifier = Modifier.size(18.dp)
                            )
                        }
                    }
                }
            }
        }

        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(16.dp))
                .background(MazashColors.Card)
                .padding(horizontal = 16.dp, vertical = 12.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text("Saved to Library", fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
            Switch(checked = record.isSaved, onCheckedChange = { onToggleSave() })
        }

        if (record.heardSnippet.isNotBlank()) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(16.dp))
                    .background(MazashColors.Card)
                    .padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(4.dp)
            ) {
                Text("HEARD TRANSCRIPT", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = MazashColors.TextSecondary)
                Text("“${record.heardSnippet}”", fontSize = 14.sp, color = MazashColors.TextPrimary)
                Text("${record.confidencePercent}% match", fontSize = 12.sp, color = MazashColors.Accent)
            }
        }

        // Reflection notes
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(16.dp))
                .background(MazashColors.Card)
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Text("Reflections & Notes", fontSize = 16.sp, fontWeight = FontWeight.Bold)
            record.notes.forEach { note ->
                Text(
                    text = note.text,
                    fontSize = 14.sp,
                    color = MazashColors.TextPrimary,
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(10.dp))
                        .background(MazashColors.CardElevated)
                        .padding(12.dp)
                )
            }
            OutlinedTextField(
                value = noteInput,
                onValueChange = { noteInput = it },
                placeholder = { Text("Write a reflection...") },
                modifier = Modifier.fillMaxWidth()
            )
            Button(
                onClick = {
                    if (noteInput.isNotBlank()) {
                        onAddNote(noteInput)
                        noteInput = ""
                    }
                },
                colors = ButtonDefaults.buttonColors(containerColor = MazashColors.Accent),
                modifier = Modifier.fillMaxWidth()
            ) {
                Text("Save reflection")
            }
        }

        TextButton(
            onClick = onDelete,
            modifier = Modifier.fillMaxWidth()
        ) {
            Text("Delete from history", color = Color(0xFFFF453A), fontWeight = FontWeight.SemiBold)
        }
    }
}
