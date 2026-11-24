package app.taskeni.android.designsystem

import android.app.Activity
import android.app.UiModeManager
import android.os.Build
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ExperimentalMaterial3ExpressiveApi
import androidx.compose.material3.MaterialExpressiveTheme
import androidx.compose.material3.MotionScheme
import androidx.compose.material3.Shapes
import androidx.compose.material3.Typography
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.core.view.WindowCompat
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.LineHeightStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.taskeni.android.R

/** The in-app appearance switch (shared with the web through `users.prefs.theme`). */
enum class Appearance(val wire: String, val label: String) {
    System("system", "Automatic"), Light("light", "Light"), Dark("dark", "Dark");

    companion object {
        fun of(wire: String?) = entries.firstOrNull { it.wire == wire } ?: System
    }
}

/** Geist: task names, the task title, big titles and numbers (the iOS rule). UI text is the system font. */
val Geist = FontFamily(
    Font(R.font.geist_light, FontWeight.Light),
    Font(R.font.geist_regular, FontWeight.Normal),
    Font(R.font.geist_medium, FontWeight.Medium),
    Font(R.font.geist_semibold, FontWeight.SemiBold),
    Font(R.font.geist_semibold, FontWeight.Bold),
)

/**
 * Taskeni's own text roles on top of Material's type scale (docs/TYPE_SCALE.md, Android column). Every
 * size is in sp, so it follows font scale. Geist is for what people read as theirs (titles, task names,
 * big numbers); everything they operate uses the system face through [TaskeniTypography].
 */
@Immutable
data class TaskeniType(
    /** A task's name in a row or card: bodyLarge 16, Geist Regular. */
    val taskName: TextStyle,
    /** An unread or emphasised task name: Geist Medium (never heavier). */
    val taskNameEmphasized: TextStyle,
    /** A task's name in a dense card (board columns): 14, Geist Regular. */
    val taskNameSmall: TextStyle,
    /** The task page's title: headlineSmall 24, Geist Medium. */
    val taskTitle: TextStyle,
    /** A page's title (Home's greeting, the large app bars): headlineMedium 28, Geist Medium. */
    val bigTitle: TextStyle,
    /** Counts on Home cards: displaySmall 36, Geist Light, tabular figures. */
    val bigNumber: TextStyle,
    /** Task keys (TSK-12): 12, Geist Medium, tabular (a badge). */
    val key: TextStyle,
)

private val trim = LineHeightStyle(LineHeightStyle.Alignment.Center, LineHeightStyle.Trim.None)

/** Material 3's type scale and default weights, untouched. */
private val M3 = Typography()

/**
 * The app's Material type scale: Material 3's sizes and default weights (never heavier), with Geist as
 * the display and headline face. Title, body and label roles stay in the system face.
 */
internal val TaskeniTypography = Typography(
    displayLarge = M3.displayLarge.copy(fontFamily = Geist),
    displayMedium = M3.displayMedium.copy(fontFamily = Geist),
    displaySmall = M3.displaySmall.copy(fontFamily = Geist),
    headlineLarge = M3.headlineLarge.copy(fontFamily = Geist),
    headlineMedium = M3.headlineMedium.copy(fontFamily = Geist),
    headlineSmall = M3.headlineSmall.copy(fontFamily = Geist),
    titleLarge = M3.titleLarge,
    titleMedium = M3.titleMedium,
    titleSmall = M3.titleSmall,
    bodyLarge = M3.bodyLarge,
    bodyMedium = M3.bodyMedium,
    bodySmall = M3.bodySmall,
    labelLarge = M3.labelLarge,
    labelMedium = M3.labelMedium,
    labelSmall = M3.labelSmall,
)

internal val DefaultTaskeniType = TaskeniType(
    taskName = TextStyle(fontFamily = Geist, fontWeight = FontWeight.Normal, fontSize = 16.sp, lineHeight = 22.sp, lineHeightStyle = trim),
    taskNameEmphasized = TextStyle(fontFamily = Geist, fontWeight = FontWeight.Medium, fontSize = 16.sp, lineHeight = 22.sp, lineHeightStyle = trim),
    taskNameSmall = TextStyle(fontFamily = Geist, fontWeight = FontWeight.Normal, fontSize = 14.sp, lineHeight = 19.sp, lineHeightStyle = trim),
    taskTitle = TaskeniTypography.headlineSmall.copy(fontWeight = FontWeight.Medium, letterSpacing = (-0.2).sp),
    bigTitle = TaskeniTypography.headlineMedium.copy(fontWeight = FontWeight.Medium, letterSpacing = (-0.3).sp),
    bigNumber = TaskeniTypography.displaySmall.copy(fontWeight = FontWeight.Light, fontFeatureSettings = "tnum"),
    key = TextStyle(fontFamily = Geist, fontWeight = FontWeight.Medium, fontSize = 12.sp, lineHeight = 16.sp, fontFeatureSettings = "tnum", letterSpacing = 0.2.sp),
)

val LocalTaskeniType = staticCompositionLocalOf { DefaultTaskeniType }

/** Material 3 Expressive shapes: generous, rounded. extraLarge is Material's 28dp (dialogs, sheets, pickers). */
internal val TaskeniShapes = Shapes(
    extraSmall = RoundedCornerShape(8.dp),
    small = RoundedCornerShape(12.dp),
    medium = RoundedCornerShape(16.dp),
    large = RoundedCornerShape(24.dp),
    extraLarge = RoundedCornerShape(28.dp),
)

/** Spacing and sizes used across screens. */
object Metrics {
    val gutter = 16.dp
    val cardRadius = 24.dp
    val rowRadius = 16.dp
    /** Minimum touch target (Material: 48dp). */
    val touch = 48.dp
    /** Content never gets wider than this, even in a desktop window. */
    val readableWidth = 720.dp
    /**
     * Space a phone list leaves under its last row so the New task FAB never covers it: add it to the
     * list's bottom `contentPadding` (on top of the Scaffold's inner padding) when the page shows
     * `NewTaskFab`. The shell also lifts snackbars by this much while a FAB is on screen.
     */
    val fabClearance = 88.dp
    /** The list pane beside an open task on wide windows: never narrower than this … */
    val listPaneMinWidth = 360.dp
    /** … and never wider than this, however wide the window (the task takes the rest). */
    val listPaneMaxWidth = 480.dp
}

/**
 * Progress indicator defaults. Material's wavy indicators are tuned for 48dp spinners; at gauge sizes
 * the default wave reads as heavy. Use these for large gauges (Home "At a glance") and in-row bars.
 */
object ProgressTokens {
    /** A calm wave: about a third of Material's height, flat when nearly empty or full. */
    val gaugeAmplitude: (Float) -> Float = { p -> if (p <= 0.1f || p >= 0.95f) 0f else 0.35f }
    /** A long wave for gauges of 150dp and more. */
    val gaugeWavelength = 56.dp
    val gaugeStrokeWidth = 10.dp
    val gaugeGap = 6.dp
    /** Linear bars in rows and cards (checklists, subtasks): a gentle ripple. */
    val barAmplitude: (Float) -> Float = { p -> if (p <= 0.1f || p >= 0.95f) 0f else 0.5f }
    val barWavelength = 40.dp
}

/** Whether the system asks for more contrast (Settings › Accessibility › Contrast, Android 14+). */
@Composable
private fun highContrast(): Boolean {
    val context = LocalContext.current
    return remember(context) {
        if (Build.VERSION.SDK_INT >= 34) {
            (context.getSystemService(UiModeManager::class.java)?.contrast ?: 0f) >= 0.5f
        } else false
    }
}

@OptIn(ExperimentalMaterial3ExpressiveApi::class)
@Composable
fun TaskeniTheme(appearance: Appearance = Appearance.System, content: @Composable () -> Unit) {
    val dark = when (appearance) {
        Appearance.System -> isSystemInDarkTheme()
        Appearance.Light -> false
        Appearance.Dark -> true
    }
    val contrast = highContrast()
    val colors = when {
        dark && contrast -> Palettes.DarkHighContrast
        dark -> Palettes.Dark
        contrast -> Palettes.LightHighContrast
        else -> Palettes.Light
    }
    val scheme = remember(colors) { colors.toColorScheme() }
    SystemBarIcons(dark)
    CompositionLocalProvider(LocalTaskeniColors provides colors, LocalTaskeniType provides DefaultTaskeniType) {
        MaterialExpressiveTheme(
            colorScheme = scheme,
            motionScheme = MotionScheme.expressive(),
            shapes = TaskeniShapes,
            typography = TaskeniTypography,
            content = content,
        )
    }
}

/**
 * Keeps the status and navigation bar icons legible when the in-app appearance differs from the
 * system's (Settings › Appearance › Dark on a light phone): dark icons on light pages, light on dark.
 */
@Composable
private fun SystemBarIcons(dark: Boolean) {
    val view = LocalView.current
    if (view.isInEditMode) return
    SideEffect {
        val window = (view.context as? Activity)?.window ?: return@SideEffect
        val controller = WindowCompat.getInsetsController(window, view)
        controller.isAppearanceLightStatusBars = !dark
        controller.isAppearanceLightNavigationBars = !dark
    }
}

/** Taskeni's roles:`TaskeniTheme.colors.ink`, `TaskeniTheme.type.taskName`. */
object TaskeniTheme {
    val colors: TaskeniColors @Composable @ReadOnlyComposable get() = LocalTaskeniColors.current
    val type: TaskeniType @Composable @ReadOnlyComposable get() = LocalTaskeniType.current
}
