package app.taskeni.android.designsystem

import androidx.compose.material3.ColorScheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color

/*
 * Taskeni's colours: the web's sage palette (src/styles/skin.css, tokens/tints.css), light, dark and
 * high contrast, the same values as the iOS app (apple/iOSApp/Design/Shared/Palette.swift). Only colour
 * is the brand; shapes, type scale, controls and motion are Material 3 Expressive.
 *
 * Use roles (TaskeniTheme.colors.ink, MaterialTheme.colorScheme.primary), never hex in screens.
 */

private fun c(hex: Long) = Color(0xFF000000 or hex)

@Immutable
data class TaskeniColors(
    val dark: Boolean,
    /** The page behind lists and cards. */
    val page: Color,
    /** Cards, cells and sheets on the page. */
    val surface: Color,
    /** A well inside a card. */
    val raised: Color,
    /** Board columns and other recessed areas. */
    val sunken: Color,
    val ink: Color,
    val secondary: Color,
    val tertiary: Color,
    val placeholder: Color,
    val separator: Color,
    /** The tint: ink (near-black in light mode, near-white in dark). */
    val accent: Color,
    val onAccent: Color,
    /** A switch's "on" track. */
    val toggle: Color,
    /** Terracotta: today and the one thing that needs attention. Never text in light mode. */
    val highlight: Color,
    val highlightFill: Color,
    /** Keni AI's yellow (ink text only). */
    val keni: Color,
    /** Ink that stays dark in both modes (on pastel tiles and the Keni yellow). */
    val inkFixed: Color,
    val danger: Color,
    val success: Color,
    val warning: Color,
    val info: Color,
    val dangerFill: Color,
    val successFill: Color,
    val warningFill: Color,
    val infoFill: Color,
    val unread: Color,
    val swipeDone: Color,
    val swipeLater: Color,
    val swipeInfo: Color,
    val swipeDestructive: Color,
    /** Chart series. */
    val data: List<Color>,
    val track: Color,
)

object Palettes {
    val Light = TaskeniColors(
        dark = false,
        page = c(0xEEF0EE), surface = c(0xFFFFFF), raised = c(0xF6F7F6), sunken = c(0xE3E7E4),
        ink = c(0x1E2120), secondary = c(0x4F5652), tertiary = c(0x5B635E), placeholder = c(0x6F7772),
        separator = c(0x1E2120).copy(alpha = 0.12f),
        accent = c(0x1E2120), onAccent = c(0xFFFFFF), toggle = c(0x1E2120),
        highlight = c(0xCF7656), highlightFill = c(0xF7E6DE), keni = c(0xF8E77F), inkFixed = c(0x1E2120),
        danger = c(0xA23F28), success = c(0x4F6A2E), warning = c(0x7A5A12), info = c(0x36707A),
        dangerFill = c(0xFBEDE8), successFill = c(0xEEF4E6), warningFill = c(0xF8F1DF), infoFill = c(0xEAF3F4),
        unread = c(0xA23F28),
        swipeDone = c(0x4F6A2E), swipeLater = c(0x7A5A12), swipeInfo = c(0x36707A), swipeDestructive = c(0xA23F28),
        data = listOf(c(0xE3A58C), c(0xA9D0D4), c(0xB4D18E), c(0xE2C680), c(0xE6B8C4), c(0xC9C3E3)),
        track = c(0x1E2120).copy(alpha = 0.10f),
    )

    val Dark = TaskeniColors(
        dark = true,
        page = c(0x121514), surface = c(0x1A1E1C), raised = c(0x222725), sunken = c(0x0E100F),
        ink = c(0xEEF2EF), secondary = c(0xBFC6C1), tertiary = c(0xA3ABA6), placeholder = c(0x8E9691),
        separator = c(0xEEF2EF).copy(alpha = 0.12f),
        accent = c(0xEEF2EF), onAccent = c(0x121514), toggle = c(0x4F6A2E),
        highlight = c(0xE3A58C), highlightFill = c(0x2E1F19), keni = c(0xF8E77F), inkFixed = c(0x1E2120),
        danger = c(0xF2AE97), success = c(0xB5D38C), warning = c(0xE3C987), info = c(0x9FD0D5),
        dangerFill = c(0x2E1D17), successFill = c(0x1D2519), warningFill = c(0x2A2414), infoFill = c(0x162527),
        unread = c(0xF2AE97),
        swipeDone = c(0x4F6A2E), swipeLater = c(0x7A5A12), swipeInfo = c(0x36707A), swipeDestructive = c(0xA23F28),
        data = listOf(c(0xDDA088), c(0x97C3C7), c(0xA3C27E), c(0xD9BE78), c(0xD9A9B6), c(0xB4AED6)),
        track = c(0xEEF2EF).copy(alpha = 0.12f),
    )

    /** Stronger text and separators when the system asks for more contrast. */
    val LightHighContrast = Light.copy(
        page = c(0xE6E9E6), raised = c(0xEEF0EE), sunken = c(0xD8DDD9),
        ink = c(0x000000), secondary = c(0x343937), tertiary = c(0x444A46), placeholder = c(0x4F5652),
        separator = c(0x1E2120).copy(alpha = 0.35f),
        danger = c(0x7E2C19), success = c(0x3A4F20), warning = c(0x5C430A), info = c(0x24525A),
        track = c(0x1E2120).copy(alpha = 0.25f),
    )

    val DarkHighContrast = Dark.copy(
        page = c(0x0B0D0C), surface = c(0x202523), raised = c(0x2A302D), sunken = c(0x060707),
        ink = c(0xFFFFFF), secondary = c(0xD8DEDA), tertiary = c(0xC4CBC6), placeholder = c(0xB4BBB6),
        separator = c(0xEEF2EF).copy(alpha = 0.35f),
        danger = c(0xFFC9B8), success = c(0xCDEAA6), warning = c(0xF4DEA6), info = c(0xBFE6EA),
        track = c(0xEEF2EF).copy(alpha = 0.3f),
    )
}

/** Maps the palette onto Material 3's roles so every M3 component wears Taskeni's colours. */
internal fun TaskeniColors.toColorScheme(): ColorScheme = if (!dark) lightColorScheme(
    primary = accent, onPrimary = onAccent,
    primaryContainer = c(0xDDE3DE), onPrimaryContainer = ink,
    inversePrimary = c(0xBFC6C1),
    secondary = secondary, onSecondary = c(0xFFFFFF),
    secondaryContainer = c(0xDCE3DD), onSecondaryContainer = ink,
    tertiary = highlight, onTertiary = inkFixed,
    tertiaryContainer = highlightFill, onTertiaryContainer = c(0x5C2A18),
    background = page, onBackground = ink,
    surface = page, onSurface = ink,
    surfaceVariant = sunken, onSurfaceVariant = secondary,
    surfaceTint = Color.Transparent,
    inverseSurface = c(0x2B2F2D), inverseOnSurface = c(0xEEF2EF),
    error = danger, onError = c(0xFFFFFF), errorContainer = dangerFill, onErrorContainer = danger,
    outline = c(0x7D857F), outlineVariant = c(0xCDD3CF),
    scrim = Color.Black,
    surfaceBright = surface, surfaceDim = c(0xDDE1DE),
    surfaceContainerLowest = surface, surfaceContainerLow = raised,
    surfaceContainer = c(0xE8EBE8), surfaceContainerHigh = sunken, surfaceContainerHighest = c(0xDCE1DD),
) else darkColorScheme(
    primary = accent, onPrimary = onAccent,
    primaryContainer = c(0x2E3532), onPrimaryContainer = ink,
    inversePrimary = c(0x4F5652),
    secondary = secondary, onSecondary = c(0x121514),
    secondaryContainer = c(0x2C3330), onSecondaryContainer = ink,
    tertiary = highlight, onTertiary = inkFixed,
    tertiaryContainer = highlightFill, onTertiaryContainer = c(0xF7D2C3),
    background = page, onBackground = ink,
    surface = page, onSurface = ink,
    surfaceVariant = raised, onSurfaceVariant = secondary,
    surfaceTint = Color.Transparent,
    inverseSurface = c(0xE3E7E4), inverseOnSurface = c(0x1E2120),
    error = danger, onError = c(0x121514), errorContainer = dangerFill, onErrorContainer = danger,
    outline = c(0x7F8782), outlineVariant = c(0x343B38),
    scrim = Color.Black,
    surfaceBright = c(0x2A302D), surfaceDim = page,
    surfaceContainerLowest = sunken, surfaceContainerLow = surface,
    surfaceContainer = c(0x1D2220), surfaceContainerHigh = raised, surfaceContainerHighest = c(0x2B312E),
)

/** Label, avatar and board tones (src/ds/tints.js): soft fill, readable ink, dot, solid. */
@Immutable
data class Tone(val fill: Color, val ink: Color, val dot: Color, val solid: Color) {
    companion object {
        private val aliases = mapOf(
            "gray" to "gray", "neutral" to "gray", "amber" to "yellow", "yellow" to "yellow", "melon" to "yellow",
            "leaf" to "green", "green" to "green", "teal" to "green", "blue" to "blue", "orange" to "peach", "peach" to "peach",
            "pink" to "pink", "lavender" to "lavender", "purple" to "lavender", "danger" to "red", "red" to "red",
        )
        private fun t(f: Long, i: Long, d: Long, s: Long) = Tone(c(f), c(i), c(d), c(s))
        private val light = mapOf(
            "gray" to t(0xE3E7E4, 0x4A514D, 0x98A19B, 0xC9D0CB), "yellow" to t(0xFEF6CC, 0x6B5800, 0xE3C534, 0xFBE77C),
            "green" to t(0xEDF4DE, 0x4E6630, 0x92A96B, 0xBEDC8C), "blue" to t(0xE2F0F1, 0x2F6B71, 0x7AB5BA, 0xAED8DC),
            "peach" to t(0xFDEADB, 0x8A4A1C, 0xE8A06A, 0xF8C59C), "pink" to t(0xFBE6ED, 0x8C3650, 0xE295AA, 0xF4C2CE),
            "lavender" to t(0xEDEAF7, 0x4E4582, 0xA99DD6, 0xD2CBEA), "red" to t(0xFBEBE6, 0x963B2B, 0xC68577, 0xF2AE9F),
        )
        private val dark = mapOf(
            "gray" to t(0x262B29, 0xBFC6C1, 0x5E6662, 0xA3ABA6), "yellow" to t(0x2E2A14, 0xEBD56A, 0xC9AE33, 0xDCCB6C),
            "green" to t(0x1F2818, 0xB9D68B, 0x7E9A55, 0xA9C77C), "blue" to t(0x172628, 0x9FD0D5, 0x5E9AA0, 0x9CC6CA),
            "peach" to t(0x2E2017, 0xF0B587, 0xC98552, 0xE3B188), "pink" to t(0x2E1A21, 0xEDAFC0, 0xC07A8D, 0xDDA9B6),
            "lavender" to t(0x221F31, 0xC3BAE8, 0x8C80BE, 0xB9B1D8), "red" to t(0x2E1B17, 0xF2AE9F, 0xB5705F, 0xE09A8B),
        )

        fun of(name: String?, dark: Boolean): Tone {
            val key = aliases[name.orEmpty()] ?: "gray"
            return (if (dark) this.dark else light)[key] ?: light.getValue("gray")
        }

        /** A stable tone for something without one, from its id. */
        fun hashed(key: String, dark: Boolean): Tone {
            val names = listOf("yellow", "blue", "green", "peach", "lavender", "pink")
            var h = 0
            for (ch in key) h = (h * 31 + ch.code) and 0x7fffffff
            return of(names[h % names.size], dark)
        }
    }
}

@Immutable
data class PriorityLook(val dot: Color, val ink: Color, val label: String)

fun TaskeniColors.priority(p: String?): PriorityLook = when (p) {
    "urgent" -> PriorityLook(if (dark) c(0xE5876C) else c(0xB4553B), if (dark) c(0xF4AA95) else c(0x96391F), "Urgent")
    "high" -> PriorityLook(if (dark) c(0xEC9C5F) else c(0xC8692A), if (dark) c(0xF2B585) else c(0x8A4512), "High")
    "medium" -> PriorityLook(if (dark) c(0x7FBDC3) else c(0x4A8C93), if (dark) c(0x9FD0D5) else c(0x2D676D), "Medium")
    "low" -> PriorityLook(if (dark) c(0xA3C27A) else c(0x6A8642), if (dark) c(0xB9D68B) else c(0x4A622C), "Low")
    else -> PriorityLook(if (dark) c(0x7F8782) else c(0x7D857F), if (dark) c(0xBFC6C1) else c(0x4F5652), "No priority")
}

val PriorityOrder = listOf("urgent", "high", "medium", "low", "none")

/** Board tiles: the server's hex, else the palette colour for its key, else a stable colour for its id. */
object BoardStyle {
    val palette = listOf(
        "pistachio" to "#B9E7AE", "mint" to "#A8EABD", "seafoam" to "#9AEBCE", "aqua" to "#90EBDF",
        "lagoon" to "#8CEAEE", "sky" to "#8EE7FC", "glacier" to "#A6E1FE", "cornflower" to "#B6DDFE",
        "periwinkle" to "#C1D9FF", "iris" to "#CBD5FF", "lavender" to "#D6D1FF", "lilac" to "#E2CCFF",
        "orchid" to "#F2C5FD", "bubblegum" to "#FDC2F0", "rose" to "#FEC4DF", "blush" to "#FFC6D2",
        "coral" to "#FEC8C7", "salmon" to "#FFC9BC", "peach" to "#FFCBAF", "apricot" to "#FFCD9D",
    )

    fun hex(serverHex: String?, key: String? = null, id: String): String {
        if (serverHex != null && serverHex.length == 7 && serverHex.startsWith("#") && serverHex.drop(1).toLongOrNull(16) != null) return serverHex.uppercase()
        key?.let { k -> palette.firstOrNull { it.first == k }?.let { return it.second } }
        var h = 0x811c9dc5L
        for (unit in id) {
            h = h xor unit.code.toLong()
            h = (h * 0x01000193L) and 0xFFFFFFFFL
        }
        return palette[(h % palette.size).toInt()].second
    }

    fun color(serverHex: String?, id: String, key: String? = null): Color = c(hex(serverHex, key, id).drop(1).toLong(16))

    /** The pastel for a board's [index]th list (Timeline bars, list markers). */
    fun list(index: Int): Color = c(palette[(index * 5 + 2) % palette.size].second.drop(1).toLong(16))
}

val LocalTaskeniColors = staticCompositionLocalOf { Palettes.Light }
