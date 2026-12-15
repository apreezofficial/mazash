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
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Bookmark
import androidx.compose.material3.Icon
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
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.mazash.app.data.IdentifiedVerseRecord
import com.mazash.app.ui.theme.MazashColors

/**
 * Accomplivo GoalsView-inspired 2-column gradient card grid of saved Bible verses.
 */
@Composable
fun SavedScreen(
    saved: List<IdentifiedVerseRecord>,
    onOpenRecord: (IdentifiedVerseRecord) -> Unit
) {
    var selectedFilter by remember { mutableStateOf("All") }
    val filters = remember(saved) {
        listOf("All") + saved.map { it.category }.distinct().sorted()
    }
    val shown = remember(saved, selectedFilter) {
        if (selectedFilter == "All") saved else saved.filter { it.category == selectedFilter }
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(MazashColors.Canvas)
            .padding(20.dp),
        verticalArrangement = Arrangement.spacedBy(18.dp)
    ) {
        Text(
            text = "Saved",
            fontSize = 32.sp,
            fontWeight = FontWeight.Bold,
            color = MazashColors.TextPrimary
        )

        if (saved.isNotEmpty()) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .horizontalScroll(rememberScrollState()),
                horizontalArrangement = Arrangement.spacedBy(18.dp)
            ) {
                filters.forEach { category ->
                    Text(
                        text = category,
                        fontSize = 16.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = if (selectedFilter == category) MazashColors.TextPrimary else MazashColors.TextSecondary,
                        modifier = Modifier.clickable { selectedFilter = category }
                    )
                }
            }
        }

        if (saved.isEmpty()) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(top = 48.dp)
            ) {
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(
                        text = "Keep what speaks to you",
                        fontSize = 20.sp,
                        fontWeight = FontWeight.Bold,
                        color = MazashColors.TextPrimary
                    )
                    Text(
                        text = "Save verses after identifying them or while browsing Scripture.",
                        fontSize = 14.sp,
                        color = MazashColors.TextSecondary
                    )
                }
            }
        } else {
            LazyVerticalGrid(
                columns = GridCells.Fixed(2),
                horizontalArrangement = Arrangement.spacedBy(12.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
                modifier = Modifier.fillMaxSize()
            ) {
                items(shown, key = { it.id }) { item ->
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(136.dp)
                            .clip(RoundedCornerShape(14.dp))
                            .background(MazashColors.gradientBrush(item.themeIndex))
                            .clickable { onOpenRecord(item) }
                            .padding(14.dp)
                    ) {
                        Row(modifier = Modifier.fillMaxWidth()) {
                            Text(
                                text = item.category.uppercase(),
                                fontSize = 10.sp,
                                fontWeight = FontWeight.Bold,
                                color = Color.White.copy(alpha = 0.85f)
                            )
                            Spacer(Modifier.weight(1f))
                            Icon(
                                Icons.Default.Bookmark,
                                contentDescription = null,
                                tint = Color.White,
                                modifier = Modifier.size(14.dp)
                            )
                        }
                        Spacer(Modifier.weight(1f))
                        Text(
                            text = item.reference,
                            fontSize = 16.sp,
                            fontWeight = FontWeight.Bold,
                            color = Color.White
                        )
                        Spacer(Modifier.height(4.dp))
                        Text(
                            text = item.text,
                            fontSize = 11.sp,
                            lineHeight = 14.sp,
                            color = Color.White.copy(alpha = 0.9f),
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis
                        )
                    }
                }
            }
        }
    }
}
