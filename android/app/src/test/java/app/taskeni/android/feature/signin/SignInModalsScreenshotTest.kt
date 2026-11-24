package app.taskeni.android.feature.signin

import androidx.compose.ui.test.junit4.createComposeRule
import androidx.test.ext.junit.runners.AndroidJUnit4
import app.taskeni.android.designsystem.Appearance
import app.taskeni.android.designsystem.TaskeniTheme
import app.taskeni.android.testing.Windows
import app.taskeni.android.testing.captureModal
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** "Couldn't sign in" over the welcome page. */
@RunWith(AndroidJUnit4::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = Windows.PHONE)
class SignInModalsScreenshotTest {
    @get:Rule val compose = createComposeRule()

    private fun shot(form: String, appearance: Appearance = Appearance.Light) {
        compose.setContent {
            TaskeniTheme(appearance) { SignInContent(SignInUiState(showDemo = true, error = "Couldn't open the browser. Install or turn on a browser, then try again."), SignInActions()) }
        }
        compose.captureModal("signin/error-$form-${appearance.wire}")
    }

    @Test fun errorPhone() = shot("phone")
    @Test fun errorPhoneDark() = shot("phone", Appearance.Dark)
    @Config(qualifiers = Windows.TABLET) @Test fun errorTablet() = shot("tablet")
}
