package app.taskeni.android.designsystem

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
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.platform.LocalContext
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

/** Taskeni's own text roles on top of Material's type scale. Every size is in sp, so it follows font scale. */
@Immutable
data class TaskeniType(
    /** A task's name in a row or card. */
    val taskName: TextStyle,
    val taskNameEmphasized: TextStyle,
    val taskNameSmall: TextStyle,
    /** The task page's title. */
    val taskTitle: TextStyle,
    /** Home's and the large app bars' titles. */
    val bigTitle: TextStyle,
    /** Counts on Home cards, tabular figures. */
    val bigNumber: TextStyle,
    /** Task keys (TSK-12), tabular. */
    val key: TextStyle,
)

private val trim = LineHeightStyle(LineHeightStyle.Alignment.Center, LineHeightStyle.Trim.None)

internal val DefaultTaskeniType = TaskeniType(
    taskName = TextStyle(fontFamily = Geist, fontWeight = FontWeight.Normal, fontSize = 16.sp, lineHeight = 22.sp, lineHeightStyle = trim),
    taskNameEmphasized = TextStyle(fontFamily = Geist, fontWeight = FontWeight.Medium, fontSize = 16.sp, lineHeight = 22.sp, lineHeightStyle = trim),
    taskNameSmall = TextStyle(fontFamily = Geist, fontWeight = FontWeight.Normal, fontSize = 14.sp, lineHeight = 19.sp, lineHeightStyle = trim),
    taskTitle = TextStyle(fontFamily = Geist, fontWeight = FontWeight.SemiBold, fontSize = 26.sp, lineHeight = 32.sp, letterSpacing = (-0.3).sp),
    bigTitle = TextStyle(fontFamily = Geist, fontWeight = FontWeight.SemiBold, fontSize = 30.sp, lineHeight = 36.sp, letterSpacing = (-0.4).sp),
    bigNumber = TextStyle(fontFamily = Geist, fontWeight = FontWeight.Medium, fontSize = 34.sp, lineHeight = 38.sp, fontFeatureSettings = "tnum"),
    key = TextStyle(fontFamily = Geist, fontWeight = FontWeight.Medium, fontSize = 12.sp, lineHeight = 16.sp, fontFeatureSettings = "tnum", letterSpacing = 0.2.sp),
)

val LocalTaskeniType = staticCompositionLocalOf { DefaultTaskeniType }

/** Material 3 Expressive shapes: generous, rounded. */
internal val TaskeniShapes = Shapes(
    extraSmall = RoundedCornerShape(8.dp),
    small = RoundedCornerShape(12.dp),
    medium = RoundedCornerShape(16.dp),
    large = RoundedCornerShape(24.dp),
    extraLarge = RoundedCornerShape(32.dp),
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
    CompositionLocalProvider(LocalTaskeniColors provides colors, LocalTaskeniType provides DefaultTaskeniType) {
        MaterialExpressiveTheme(
            colorScheme = scheme,
            motionScheme = MotionScheme.expressive(),
            shapes = TaskeniShapes,
            typography = Typography(),
            content = content,
        )
    }
}

/** Taskeni's roles: `TaskeniTheme.colors.ink`, `TaskeniTheme.type.taskName`. */
object TaskeniTheme {
    val colors: TaskeniColors @Composable @ReadOnlyComposable get() = LocalTaskeniColors.current
    val type: TaskeniType @Composable @ReadOnlyComposable get() = LocalTaskeniType.current
}
