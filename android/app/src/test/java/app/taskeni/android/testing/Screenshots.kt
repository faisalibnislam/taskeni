package app.taskeni.android.testing

import androidx.compose.ui.test.junit4.ComposeContentTestRule
import androidx.compose.ui.test.onRoot
import com.github.takahirom.roborazzi.captureRoboImage

/**
 * Saves a PNG of the whole composition to `app/build/outputs/roborazzi/<name>.png` when run with
 * `./gradlew :app:recordRoborazziDebug` (plain `testDebugUnitTest` runs the test without writing).
 * Use Robolectric qualifiers for window sizes ([Windows]): phone, foldable (open, medium width),
 * tablet and desktop, so every screen can be shot on each form factor.
 */
fun ComposeContentTestRule.captureScreen(name: String) {
    onRoot().captureRoboImage("build/outputs/roborazzi/$name.png")
}

/**
 * Saves a PNG of every window on screen, so dialogs and bottom sheets (their own windows) are in the
 * picture with the scrim over the page: `app/build/outputs/roborazzi/modals/<name>.png`.
 */
@OptIn(com.github.takahirom.roborazzi.ExperimentalRoborazziApi::class)
fun ComposeContentTestRule.captureModal(name: String) {
    waitForIdle()
    com.github.takahirom.roborazzi.captureScreenRoboImage("build/outputs/roborazzi/modals/$name.png")
}

/**
 * A text field inside a dialog window never lets Robolectric go idle. Inside this, `TaskeniDialog`s draw
 * in place over a scrim (the same card, without the window) and skip focusing their first field.
 */
@androidx.compose.runtime.Composable
fun InlineModals(content: @androidx.compose.runtime.Composable () -> Unit) {
    androidx.compose.runtime.CompositionLocalProvider(app.taskeni.android.designsystem.LocalInlineModals provides true, content = content)
}

object Windows {
    const val PHONE = "w411dp-h891dp-xxhdpi"
    /** A book-style foldable unfolded (Pixel Fold inner screen): medium width, collapsed rail, one pane. */
    const val FOLDABLE = "w673dp-h841dp-xxhdpi"
    const val TABLET = "w1280dp-h800dp-xhdpi"
    const val DESKTOP = "w1600dp-h1000dp-mdpi"
}
