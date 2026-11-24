package app.taskeni.android.feature.settings

import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.test.ext.junit.runners.AndroidJUnit4
import app.taskeni.android.designsystem.Appearance
import app.taskeni.android.designsystem.TaskeniTheme
import app.taskeni.android.testing.Windows
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config

/** The notification permission flow and Settings across configuration changes. */
@RunWith(AndroidJUnit4::class)
@Config(sdk = [36], qualifiers = Windows.PHONE)
class SettingsAdaptiveTest {
    @get:Rule val compose = createComposeRule()

    @Test fun permissionFlowDecidesFresh() {
        // Before Android 13 there's no runtime permission: Android's settings.
        assertEquals(NotifyStep.OpenSettings, notifyStep(sdk = 32, granted = false, showRationale = false))
        // Granted but notifications are still off: switched off in Android's settings.
        assertEquals(NotifyStep.OpenSettings, notifyStep(sdk = 36, granted = true, showRationale = false))
        // Said no once: explain, then ask.
        assertEquals(NotifyStep.Rationale, notifyStep(sdk = 36, granted = false, showRationale = true))
        // Never asked (or "don't ask again", which the result then sends to settings): ask.
        assertEquals(NotifyStep.Request, notifyStep(sdk = 36, granted = false, showRationale = false))
        assertTrue(deniedForGood(showRationaleNow = false))
        assertFalse(deniedForGood(showRationaleNow = true))
    }

    @Test fun turnOnNotificationsAppearsWhenTheyAreOff() {
        var asked = false
        compose.setContent {
            TaskeniTheme(Appearance.Light) {
                SettingsPageContent("notifications", sampleState(), SettingsActions(onTurnOnNotifications = { asked = true }), notificationsAllowed = false)
            }
        }
        compose.onNodeWithText("Turn on notifications").performClick()
        assertTrue(asked)
    }

    @Test fun allowedShowsTheSettingsLinkInstead() {
        compose.setContent {
            TaskeniTheme(Appearance.Light) { SettingsPageContent("notifications", sampleState(), SettingsActions(), notificationsAllowed = true) }
        }
        compose.onNodeWithText("Turn on notifications").assertDoesNotExist()
        compose.onNodeWithText("Open notification settings").assertExists()
    }

    @Test fun signOutConfirmationSurvivesRecreation() {
        val restore = StateRestorationTester(compose)
        restore.setContent { TaskeniTheme(Appearance.Light) { SettingsPageContent("security", sampleState(), SettingsActions()) } }
        compose.onNodeWithText("Sign out everywhere else").performClick()
        restore.emulateSavedInstanceStateRestore()
        compose.onNodeWithText("Cancel").assertExists()
    }
}
