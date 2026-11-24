package app.taskeni.android.feature.settings

import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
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

/** Settings' confirmations and alerts, over their pages. */
@RunWith(AndroidJUnit4::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = Windows.PHONE)
class SettingsModalsScreenshotTest {
    @get:Rule val compose = createComposeRule()

    private fun page(page: String?, appearance: Appearance, state: SettingsUiState = sampleState()) {
        compose.setContent { TaskeniTheme(appearance) { SettingsPageContent(page, state, SettingsActions()) } }
        compose.waitForIdle()
    }

    private fun signOut(form: String, appearance: Appearance = Appearance.Light) {
        page(null, appearance)
        compose.onNodeWithText("Sign out").performScrollTo().performClick()
        compose.captureModal("settings/sign-out-$form-${appearance.wire}")
    }

    private fun signOutOthers(form: String, appearance: Appearance = Appearance.Light) {
        page("security", appearance)
        compose.onNodeWithText("Sign out everywhere else").performScrollTo().performClick()
        compose.captureModal("settings/sign-out-others-$form-${appearance.wire}")
    }

    private fun server(form: String, appearance: Appearance = Appearance.Light) {
        page("advanced", appearance)
        compose.onNodeWithText("Local dev").performScrollTo().performClick()
        compose.onNodeWithText("Apply").performScrollTo().performClick()
        compose.captureModal("settings/server-$form-${appearance.wire}")
    }

    private fun error(form: String, appearance: Appearance = Appearance.Light) {
        val s = sampleState()
        page("profile", appearance, s.copy(work = s.work.copy(error = "Couldn't save your name" to "Check your connection and try again.")))
        compose.captureModal("settings/error-$form-${appearance.wire}")
    }

    private fun rationale(form: String, appearance: Appearance = Appearance.Light) {
        compose.setContent {
            TaskeniTheme(appearance) {
                SettingsPageContent("notifications", sampleState(), SettingsActions())
                NotificationRationaleDialog(onContinue = {}, onDismiss = {})
            }
        }
        compose.captureModal("settings/notifications-rationale-$form-${appearance.wire}")
    }

    @Test fun signOutPhone() = signOut("phone")
    @Test fun signOutPhoneDark() = signOut("phone", Appearance.Dark)
    @Config(qualifiers = Windows.TABLET) @Test fun signOutTablet() = signOut("tablet")
    @Test fun signOutOthersPhone() = signOutOthers("phone")
    @Config(qualifiers = Windows.TABLET) @Test fun signOutOthersTablet() = signOutOthers("tablet")
    @Test fun serverPhone() = server("phone")
    @Test fun serverPhoneDark() = server("phone", Appearance.Dark)
    @Test fun errorPhone() = error("phone")
    @Config(qualifiers = Windows.TABLET) @Test fun errorTablet() = error("tablet")
    @Test fun rationalePhone() = rationale("phone")
    @Test fun rationalePhoneDark() = rationale("phone", Appearance.Dark)
    @Config(qualifiers = Windows.TABLET) @Test fun rationaleTablet() = rationale("tablet")
}
