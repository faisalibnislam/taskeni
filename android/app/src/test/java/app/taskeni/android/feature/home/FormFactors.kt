package app.taskeni.android.feature.home

import androidx.activity.ComponentActivity
import android.view.View
import android.view.ViewGroup
import androidx.compose.ui.test.junit4.AndroidComposeTestRule
import androidx.compose.ui.test.junit4.ComposeContentTestRule

/** Window sizes beyond `testing.Windows` (candidates to move there). */
object FormFactors {
    /** An unfolded book-style foldable (inner screen, portrait). */
    const val FOLDABLE = "w673dp-h841dp-xxhdpi"
    /** A phone on its side: compact height, medium width. */
    const val PHONE_LANDSCAPE = "w891dp-h411dp-xxhdpi"
}

/**
 * Switches the window to keyboard input (a key press does that on a real device), so clickable rows
 * can take focus as they do with a hardware keyboard.
 */
fun ComposeContentTestRule.useKeyboard() {
    @Suppress("UNCHECKED_CAST")
    val activity = (this as AndroidComposeTestRule<*, ComponentActivity>).activity
    runOnUiThread {
        val compose = (activity.window.decorView as ViewGroup).allViews().first { it.javaClass.simpleName == "AndroidComposeView" }
        compose.requestFocusFromTouch()
    }
    waitForIdle()
}

private fun View.allViews(): Sequence<View> = sequence {
    yield(this@allViews)
    if (this@allViews is ViewGroup) for (i in 0 until childCount) yieldAll(getChildAt(i).allViews())
}

/** Presses the system Back (the same path as the back gesture and button). */
fun ComposeContentTestRule.pressBack() {
    @Suppress("UNCHECKED_CAST")
    val activity = (this as AndroidComposeTestRule<*, ComponentActivity>).activity
    runOnUiThread { activity.onBackPressedDispatcher.onBackPressed() }
    waitForIdle()
}
