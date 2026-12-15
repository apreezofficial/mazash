package com.mazash.app.ui.screens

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
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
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
import com.mazash.app.data.BibleBook
import com.mazash.app.data.VerseMatch
import com.mazash.app.engine.VerseMatcher
import com.mazash.app.ui.theme.MazashColors

@Composable
fun BrowseScreen(
    books: List<BibleBook>,
    matcher: VerseMatcher,
    onSelectVerse: (VerseMatch) -> Unit
) {
    var query by remember { mutableStateOf("") }
    var testament by remember { mutableStateOf("All") }
    var selectedBook by remember { mutableStateOf<BibleBook?>(null) }
    var selectedChapter by remember { mutableIntStateOf(0) }

    if (selectedBook != null && selectedChapter > 0) {
        val book = selectedBook!!
        val verses = remember(book, selectedChapter) { book.versesInChapter(selectedChapter) }
        Column(
            modifier = Modifier
                .fillMaxSize()
                .background(MazashColors.Canvas)
                .padding(20.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                IconButton(onClick = { selectedChapter = 0 }) {
                    Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Back", tint = Color.White)
                }
                Text(
                    text = "${book.name} $selectedChapter",
                    fontSize = 22.sp,
                    fontWeight = FontWeight.Bold,
                    color = MazashColors.TextPrimary
                )
            }

            LazyColumn(
                verticalArrangement = Arrangement.spacedBy(10.dp),
                modifier = Modifier.weight(1f)
            ) {
                items(verses, key = { it.id }) { verse ->
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable { onSelectVerse(VerseMatch(verse, 1.0, "")) }
                            .padding(vertical = 4.dp),
                        horizontalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        Text(
                            text = "${verse.verse}",
                            fontSize = 12.sp,
                            fontWeight = FontWeight.Bold,
                            color = MazashColors.Accent,
                            modifier = Modifier.width(24.dp)
                        )
                        Text(
                            text = verse.text,
                            fontSize = 15.sp,
                            lineHeight = 22.sp,
                            color = MazashColors.TextPrimary
                        )
                    }
                }
            }

            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                if (selectedChapter > 1) {
                    Button(
                        onClick = { selectedChapter -= 1 },
                        colors = ButtonDefaults.buttonColors(containerColor = MazashColors.Card),
                        modifier = Modifier.weight(1f)
                    ) {
                        Text("Ch. ${selectedChapter - 1}")
                    }
                }
                if (selectedChapter < book.chapterCount) {
                    Button(
                        onClick = { selectedChapter += 1 },
                        colors = ButtonDefaults.buttonColors(containerColor = MazashColors.Accent),
                        modifier = Modifier.weight(1f)
                    ) {
                        Text("Ch. ${selectedChapter + 1}")
                    }
                }
            }
        }
        return
    }

    if (selectedBook != null) {
        val book = selectedBook!!
        Column(
            modifier = Modifier
                .fillMaxSize()
                .background(MazashColors.Canvas)
                .padding(20.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                IconButton(onClick = { selectedBook = null }) {
                    Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Back", tint = Color.White)
                }
                Text(
                    text = book.name,
                    fontSize = 24.sp,
                    fontWeight = FontWeight.Bold,
                    color = MazashColors.TextPrimary
                )
            }

            LazyVerticalGrid(
                columns = GridCells.Fixed(5),
                horizontalArrangement = Arrangement.spacedBy(10.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp),
                modifier = Modifier.fillMaxSize()
            ) {
                items((1..book.chapterCount).toList()) { chapter ->
                    Box(
                        contentAlignment = Alignment.Center,
                        modifier = Modifier
                            .height(52.dp)
                            .clip(RoundedCornerShape(14.dp))
                            .background(MazashColors.Card)
                            .clickable { selectedChapter = chapter }
                    ) {
                        Text("$chapter", fontWeight = FontWeight.Bold, color = MazashColors.TextPrimary)
                    }
                }
            }
        }
        return
    }

    val filteredBooks = remember(books, testament) {
        if (testament == "All") books else books.filter { it.testament == testament }
    }
    val searchResults = remember(query) {
        val trimmed = query.trim()
        if (trimmed.isEmpty()) emptyList() else matcher.match(trimmed, limit = 25, minConfidence = 0.25)
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(MazashColors.Canvas)
            .padding(20.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        Text(
            text = "Bible",
            fontSize = 32.sp,
            fontWeight = FontWeight.Bold,
            color = MazashColors.TextPrimary
        )

        OutlinedTextField(
            value = query,
            onValueChange = { query = it },
            placeholder = { Text("Search all 31,102 verses or references") },
            leadingIcon = { Icon(Icons.Default.Search, contentDescription = null) },
            singleLine = true,
            shape = RoundedCornerShape(16.dp),
            modifier = Modifier.fillMaxWidth()
        )

        if (query.isBlank()) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                listOf("All", "Old", "New").forEach { item ->
                    FilterChip(
                        selected = testament == item,
                        onClick = { testament = item },
                        label = { Text(if (item == "All") "All (66)" else "$item Testament") },
                        colors = FilterChipDefaults.filterChipColors(
                            selectedContainerColor = MazashColors.Accent,
                            selectedLabelColor = Color.White
                        )
                    )
                }
            }

            LazyColumn(
                verticalArrangement = Arrangement.spacedBy(10.dp),
                modifier = Modifier.fillMaxSize()
            ) {
                items(filteredBooks, key = { it.abbrev }) { book ->
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(16.dp))
                            .background(MazashColors.Card)
                            .clickable { selectedBook = book }
                            .padding(16.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Column(modifier = Modifier.weight(1f)) {
                            Text(book.name, fontSize = 16.sp, fontWeight = FontWeight.Bold, color = MazashColors.TextPrimary)
                            Text(
                                "${book.chapterCount} chapters · ${book.testament} Testament",
                                fontSize = 12.sp,
                                color = MazashColors.TextSecondary
                            )
                        }
                        Icon(Icons.Default.ChevronRight, contentDescription = null, tint = MazashColors.TextSecondary)
                    }
                }
            }
        } else {
            LazyColumn(
                verticalArrangement = Arrangement.spacedBy(12.dp),
                modifier = Modifier.fillMaxSize()
            ) {
                items(searchResults, key = { it.verse.id }) { match ->
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(16.dp))
                            .background(MazashColors.Card)
                            .clickable { onSelectVerse(match) }
                            .padding(16.dp),
                        verticalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        Row(modifier = Modifier.fillMaxWidth()) {
                            Text(match.verse.reference, fontSize = 16.sp, fontWeight = FontWeight.Bold, color = MazashColors.TextPrimary)
                            Spacer(Modifier.weight(1f))
                            Text("${match.confidencePercent}%", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = MazashColors.Accent)
                        }
                        Text("“${match.verse.text}”", fontSize = 14.sp, lineHeight = 20.sp, color = MazashColors.TextSecondary)
                    }
                }
            }
        }
    }
}
