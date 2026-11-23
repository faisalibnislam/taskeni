package app.taskeni.android.testing

import androidx.compose.ui.test.junit4.ComposeContentTestRule
import androidx.compose.ui.test.onRoot
import com.github.takahirom.roborazzi.captureRoboImage

/**
 * Saves a PNG of the whole composition to `app/build/outputs/roborazzi/<name>.png` when run with
 * `./gradlew :app:recordRoborazziDebug` (plain `testDebugUnitTest` runs the test without writing).
 * Use Robolectric qualifiers for window sizes: phone "w411dp-h891dp-xxhdpi", tablet
 * "w1280dp-h800dp-xhdpi", desktop "w1600dp-h1000dp-mdpi".
 */
fun ComposeContentTestRule.captureScreen(name: String) {
    onRoot().captureRoboImage("build/outputs/roborazzi/$name.png")
}

object Windows {
    const val PHONE = "w411dp-h891dp-xxhdpi"
    const val TABLET = "w1280dp-h800dp-xhdpi"
    const val DESKTOP = "w1600dp-h1000dp-mdpi"
}
