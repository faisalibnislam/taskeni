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

object Windows {
    const val PHONE = "w411dp-h891dp-xxhdpi"
    /** A book-style foldable unfolded (Pixel Fold inner screen): medium width, collapsed rail, one pane. */
    const val FOLDABLE = "w673dp-h841dp-xxhdpi"
    const val TABLET = "w1280dp-h800dp-xhdpi"
    const val DESKTOP = "w1600dp-h1000dp-mdpi"
}
