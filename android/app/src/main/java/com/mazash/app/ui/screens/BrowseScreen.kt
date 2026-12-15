package com.mazash.app.ui.screens

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.mazash.app.data.BibleVerse
import com.mazash.app.data.VerseMatch
import com.mazash.app.engine.VerseMatcher
import com.mazash.app.ui.theme.MazashColors

@Composable
fun BrowseScreen(
    corpus: List<BibleVerse>,
    matcher: VerseMatcher,
    onSelectVerse: (VerseMatch) -> Unit
) {
    var query by remember { mutableStateOf("") }
    var testament by remember { mutableStateOf("All") }

    val filtered = remember(corpus, query, testament) {
        val base = if (testament == "All") corpus else corpus.filter { it.testament == testament }
        val trimmed = query.trim()
        if (trimmed.isEmpty()) {
            base
        } else {
            val ranked = matcher.match(trimmed, limit = 20, minConfidence = 0.22).map { it.verse }
            val direct = base.filter {
                it.reference.contains(trimmed, ignoreCase = true) ||
                    it.text.contains(trimmed, ignoreCase = true) ||
                    it.category.contains(trimmed, ignoreCase = true)
            }
            (ranked + direct)
                .filter { testament == "All" || it.testament == testament }
                .distinctBy { it.id }
        }
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(MazashColors.Canvas)
            .padding(20.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        Text(
            text = "Browse",
            fontSize = 32.sp,
            fontWeight = FontWeight.Bold,
            color = MazashColors.TextPrimary
        )

        OutlinedTextField(
            value = query,
            onValueChange = { query = it },
            placeholder = { Text("Search verses, books, or phrases") },
            leadingIcon = { Icon(Icons.Default.Search, contentDescription = null) },
            singleLine = true,
            shape = RoundedCornerShape(16.dp),
            modifier = Modifier.fillMaxWidth()
        )

        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            listOf("All", "Old", "New").forEach { item ->
                FilterChip(
                    selected = testament == item,
                    onClick = { testament = item },
                    label = { Text(if (item == "All") "All" else "$item Testament") },
                    colors = FilterChipDefaults.filterChipColors(
                        selectedContainerColor = MazashColors.Accent,
                        selectedLabelColor = Color.White
                    )
                )
            }
        }

        LazyColumn(
            verticalArrangement = Arrangement.spacedBy(12.dp),
            modifier = Modifier.fillMaxSize()
        ) {
            items(filtered, key = { it.id }) { verse ->
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(16.dp))
                        .background(MazashColors.Card)
                        .clickable { onSelectVerse(VerseMatch(verse, 1.0, "")) }
                        .padding(16.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    Row(modifier = Modifier.fillMaxWidth()) {
                        Text(
                            text = verse.reference,
                            fontSize = 16.sp,
                            fontWeight = FontWeight.Bold,
                            color = MazashColors.TextPrimary
                        )
                        Spacer(Modifier.weight(1f))
                        Text(
                            text = verse.category,
                            fontSize = 12.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = MazashColors.Accent
                        )
                    }
                    Text(
                        text = "“${verse.text}”",
                        fontSize = 14.sp,
                        lineHeight = 20.sp,
                        color = MazashColors.TextSecondary
                    )
                }
            }
        }
    }
}
