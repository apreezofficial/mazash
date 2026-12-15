package com.mazash.app.ui.theme

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color

/**
 * Accomplivo-inspired dark design tokens for Mazash.
 */
object MazashColors {
    val Canvas = Color(0xFF0F0F0F)
    val Card = Color(0xFF242424)
    val CardElevated = Color(0xFF2E2E2E)
    val HeroCard = Color(0xFFEBEBEB)
    val Accent = Color(0xFF7D4AFA)
    val AccentDeep = Color(0xFF572ED9)
    val StreakOrange = Color(0xFFFF9F0A)
    val TextPrimary = Color(0xFFFFFFFF)
    val TextSecondary = Color(0xFF9E9E9E)
    val TextOnHero = Color(0xFF0F0F0F)
    val TextOnHeroSecondary = Color(0xFF5A5A5A)

    val VerseGradients: List<List<Color>> = listOf(
        listOf(Color(0xFF7D4AFA), Color(0xFF3F51B5)),
        listOf(Color(0xFF00897B), Color(0xFF1976D2)),
        listOf(Color(0xFFFB8C00), Color(0xFFE53935)),
        listOf(Color(0xFFEC407A), Color(0xFF7B1FA2)),
        listOf(Color(0xFF43A047), Color(0xFF00897B)),
        listOf(Color(0xFFFDD835), Color(0xFFFB8C00)),
        listOf(Color(0xFF3949AB), Color(0xFF111111)),
        listOf(Color(0xFF26A69A), Color(0xFF00ACC1))
    )

    fun gradientBrush(themeIndex: Int): Brush {
        val colors = VerseGradients[Math.floorMod(themeIndex, VerseGradients.size)]
        return Brush.linearGradient(colors = colors)
    }
}

private val MazashDarkScheme = darkColorScheme(
    primary = MazashColors.Accent,
    secondary = MazashColors.StreakOrange,
    background = MazashColors.Canvas,
    surface = MazashColors.Card,
    surfaceVariant = MazashColors.CardElevated,
    onPrimary = Color.White,
    onBackground = MazashColors.TextPrimary,
    onSurface = MazashColors.TextPrimary,
    onSurfaceVariant = MazashColors.TextSecondary
)

@Composable
fun MazashTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = MazashDarkScheme,
        content = content
    )
}
