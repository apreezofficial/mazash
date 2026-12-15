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
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Bookmark
import androidx.compose.material.icons.filled.LocalFireDepartment
import androidx.compose.material.icons.filled.MenuBook
import androidx.compose.material3.Icon
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.mazash.app.data.IdentifiedVerseRecord
import com.mazash.app.data.MazashStats
import com.mazash.app.ui.theme.MazashColors
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.TextStyle
import java.util.Locale

@Composable
fun HistoryScreen(
    history: List<IdentifiedVerseRecord>,
    onOpenRecord: (IdentifiedVerseRecord) -> Unit
) {
    val dailyCounts = remember(history) {
        MazashStats.dailyCounts(history.map { it.identifiedAtMillis })
    }
    val weekTotal = remember(dailyCounts) { dailyCounts.sumOf { it.count } }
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
            text = "History",
            fontSize = 32.sp,
            fontWeight = FontWeight.Bold,
            color = MazashColors.TextPrimary
        )

        // Accomplivo TodayView-inspired light hero card
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(24.dp))
                .background(MazashColors.HeroCard)
                .padding(22.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Text(todayLabel, fontSize = 14.sp, color = MazashColors.TextOnHeroSecondary)
            Text(
                text = "Scripture found, remembered.",
                fontSize = 28.sp,
                lineHeight = 34.sp,
                fontWeight = FontWeight.Bold,
                color = MazashColors.TextOnHero
            )
            LinearProgressIndicator(
                progress = { (weekTotal.coerceAtMost(10) / 10f) },
                modifier = Modifier
                    .fillMaxWidth()
                    .height(6.dp)
                    .clip(RoundedCornerShape(99.dp)),
                color = MazashColors.Accent,
                trackColor = Color.Black.copy(alpha = 0.12f)
            )
            Text(
                text = "$weekTotal verses identified in the last 7 days · ${history.size} total",
                fontSize = 12.sp,
                color = MazashColors.TextOnHeroSecondary
            )
        }

        // Accomplivo-inspired 7-day bar chart card
        if (history.isNotEmpty()) {
            val maxBar = (dailyCounts.maxOfOrNull { it.count } ?: 1).coerceAtLeast(3)
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(16.dp))
                    .background(MazashColors.Card)
                    .padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        text = "Last 7 days",
                        fontSize = 18.sp,
                        fontWeight = FontWeight.Bold,
                        color = MazashColors.TextPrimary
                    )
                    Spacer(Modifier.weight(1f))
                    if (streak > 0) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Icon(
                                Icons.Default.LocalFireDepartment,
                                contentDescription = null,
                                tint = MazashColors.StreakOrange,
                                modifier = Modifier.size(16.dp)
                            )
                            Spacer(Modifier.width(4.dp))
                            Text(
                                "${streak}d streak",
                                fontSize = 13.sp,
                                fontWeight = FontWeight.Bold,
                                color = MazashColors.StreakOrange
                            )
                        }
                    }
                }

                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(110.dp),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.Bottom
                ) {
                    dailyCounts.forEach { day ->
                        val fraction = (day.count.toFloat() / maxBar.toFloat()).coerceIn(0.06f, 1f)
                        Column(
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.Bottom,
                            modifier = Modifier.weight(1f)
                        ) {
                            Box(
                                modifier = Modifier
                                    .width(22.dp)
                                    .height((82 * fraction).dp)
                                    .clip(RoundedCornerShape(6.dp))
                                    .background(
                                        if (day.count > 0) MazashColors.Accent else MazashColors.CardElevated
                                    )
                            )
                            Spacer(Modifier.height(6.dp))
                            Text(
                                text = day.date.dayOfWeek.getDisplayName(TextStyle.NARROW, Locale.getDefault()),
                                fontSize = 11.sp,
                                color = MazashColors.TextSecondary
                            )
                        }
                    }
                }
            }
        }

        Text(
            text = "Your identifications",
            fontSize = 20.sp,
            fontWeight = FontWeight.Bold,
            color = MazashColors.TextPrimary
        )

        if (history.isEmpty()) {
            Text(
                text = "Tap the Mazash orb on the Listen tab to identify your first Bible verse.",
                fontSize = 14.sp,
                color = MazashColors.TextSecondary
            )
        } else {
            history.forEach { record ->
                IdentifiedVerseCard(record = record, onClick = { onOpenRecord(record) })
            }
        }
    }
}

@Composable
fun IdentifiedVerseCard(
    record: IdentifiedVerseRecord,
    onClick: () -> Unit
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(16.dp))
            .background(MazashColors.Card)
            .clickable(onClick = onClick)
            .padding(16.dp),
        horizontalArrangement = Arrangement.spacedBy(14.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .size(44.dp)
                .clip(RoundedCornerShape(12.dp))
                .background(MazashColors.gradientBrush(record.themeIndex))
        ) {
            Icon(
                imageVector = if (record.isSaved) Icons.Default.Bookmark else Icons.Default.MenuBook,
                contentDescription = null,
                tint = Color.White,
                modifier = Modifier.size(20.dp)
            )
        }

        Column(
            modifier = Modifier.weight(1f),
            verticalArrangement = Arrangement.spacedBy(4.dp)
        ) {
            Row(modifier = Modifier.fillMaxWidth()) {
                Text(
                    text = record.reference,
                    fontSize = 16.sp,
                    fontWeight = FontWeight.Bold,
                    color = MazashColors.TextPrimary
                )
                Spacer(Modifier.weight(1f))
                Text(
                    text = "${record.confidencePercent}%",
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Bold,
                    color = MazashColors.Accent
                )
            }
            Text(
                text = record.text,
                fontSize = 13.sp,
                color = MazashColors.TextSecondary,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis
            )
        }
    }
}
