package app.taskeni.android.feature.settings

import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.ext.junit.runners.AndroidJUnit4
import app.taskeni.android.designsystem.Appearance
import app.taskeni.android.designsystem.TaskeniTheme
import app.taskeni.android.network.ServerConfig
import app.taskeni.android.testing.Windows
import app.taskeni.android.testing.captureScreen
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

internal fun sampleState(appearance: Appearance = Appearance.System, debug: Boolean = true): SettingsUiState {
    SettingsDemo.reset()
    return SettingsUiState(
        account = AccountParser.parse(SettingsDemo.current()),
        userName = "Priya Shah",
        workspaceId = "ws_demo",
        workspaceName = "Taskeni Team",
        server = ServerConfig.Production,
        appearance = appearance,
        unread = 3,
        version = "1.2.06 (1)",
        debug = debug,
    )
}

@RunWith(AndroidJUnit4::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = Windows.PHONE)
class SettingsScreenTest {
    @get:Rule val compose = createComposeRule()

    @Test fun rowsOpenTheirPages() {
        val opened = mutableListOf<String>()
        compose.setContent {
            TaskeniTheme(Appearance.Light) {
                SettingsPageContent(null, sampleState(), SettingsActions(onOpen = { opened += it }, onOpenWeb = { opened += "web:$it" }))
            }
        }
        compose.onNodeWithText("Notifications").performClick()
        compose.onNodeWithText("Sign-in and security").performClick()
        compose.onNodeWithText("Members").performScrollTo().performClick()
        compose.onNodeWithText("Plan").performScrollTo().performClick()
        assertEquals(listOf("notifications", "security", "web:members", "web:billing"), opened)
    }

    @Test fun signOutAsksFirst() {
        var signedOut = false
        compose.setContent {
            TaskeniTheme(Appearance.Light) { SettingsPageContent(null, sampleState(), SettingsActions(onSignOut = { signedOut = true })) }
        }
        compose.onNode(hasText("Sign out") and hasClickAction()).performScrollTo().performClick()
        compose.onNodeWithText("Sign out of Taskeni on this device?").assertExists()
        assertEquals(false, signedOut)
        compose.onNodeWithText("Unsent changes stay on this device.").assertExists()
        compose.onNode(hasText("Sign out") and hasClickAction() and androidx.compose.ui.test.hasAnyAncestor(androidx.compose.ui.test.isDialog())).performClick()
        assertEquals(true, signedOut)
    }

    @Test fun togglesChangeTheAccount() {
        val changes = mutableListOf<Pair<String, Boolean>>()
        compose.setContent {
            TaskeniTheme(Appearance.Light) { SettingsPageContent("notifications", sampleState(), SettingsActions(onNotify = { k, on -> changes += k to on })) }
        }
        compose.onNodeWithText("Comments on tasks you follow").performClick()
        compose.onNodeWithText("Mentions").performClick()
        assertEquals(listOf("comments" to true, "mentions" to false), changes)
    }

    @Test fun choosingAnotherWorkspaceSwitches() {
        val switched = mutableListOf<String>()
        compose.setContent {
            TaskeniTheme(Appearance.Light) { SettingsPageContent("workspace", sampleState(), SettingsActions(onSwitch = { switched += it.id })) }
        }
        compose.onNodeWithText("Taskeni Team").performClick() // current: nothing
        compose.onNodeWithText("Northlight Studio").performClick()
        assertEquals(listOf("ws_side"), switched)
    }

    @Test fun appearancePicks() {
        val picked = mutableListOf<Appearance>()
        compose.setContent {
            TaskeniTheme(Appearance.Light) { SettingsPageContent("appearance", sampleState(), SettingsActions(onAppearance = { picked += it })) }
        }
        compose.onNodeWithText("Dark").performClick()
        assertEquals(listOf(Appearance.Dark), picked)
    }
}

/** Screenshots: `./gradlew :app:recordRoborazziDebug --tests '*settings*'`. */
@RunWith(AndroidJUnit4::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = Windows.PHONE)
class SettingsPhoneScreenshotTest {
    @get:Rule val compose = createComposeRule()

    private fun shot(name: String, page: String?, appearance: Appearance = Appearance.Light, state: SettingsUiState = sampleState(appearance)) {
        compose.setContent { TaskeniTheme(appearance) { SettingsPageContent(page, state, SettingsActions(), notificationsAllowed = false) } }
        compose.captureScreen("settings/$name")
    }

    @Test fun rootLight() = shot("root-phone-light", null)
    @Test fun rootDark() = shot("root-phone-dark", null, Appearance.Dark)
    @Test fun profile() = shot("profile-phone-light", "profile")
    @Test fun appearanceDark() = shot("appearance-phone-dark", "appearance", Appearance.Dark)
    @Test fun notifications() = shot("notifications-phone-light", "notifications")
    @Test fun notificationsDark() = shot("notifications-phone-dark", "notifications", Appearance.Dark)
    @Test fun workspace() = shot("workspace-phone-light", "workspace")
    @Test fun workspaceSwitching() = shot("workspace-switching-phone-dark", "workspace", Appearance.Dark,
        sampleState(Appearance.Dark).let { it.copy(work = it.work.copy(switchingTo = "ws_side")) })
    @Test fun security() = shot("security-phone-light", "security")
    @Test fun password() = shot("password-phone-light", "password")
    @Test fun advanced() = shot("advanced-phone-light", "advanced")
    @Test fun webOnly() = shot("members-phone-light", "members")
    @Test fun loading() = shot("root-loading-phone-light", null, state = SettingsUiState(userName = "Priya Shah", workspaceName = "Taskeni Team", version = "1.2.06 (1)"))
}

@RunWith(AndroidJUnit4::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = Windows.TABLET)
class SettingsTabletScreenshotTest {
    @get:Rule val compose = createComposeRule()

    private fun shot(name: String, page: String?, appearance: Appearance) {
        compose.setContent { TaskeniTheme(appearance) { SettingsPageContent(page, sampleState(appearance), SettingsActions()) } }
        compose.captureScreen("settings/$name")
    }

    @Test fun rootLight() = shot("root-tablet-light", null, Appearance.Light)
    @Test fun rootDark() = shot("root-tablet-dark", null, Appearance.Dark)
    @Test fun securityDark() = shot("security-tablet-dark", "security", Appearance.Dark)
    @Test fun passwordLight() = shot("password-tablet-light", "password", Appearance.Light)
    @Config(qualifiers = app.taskeni.android.feature.board.FOLDABLE_WINDOW) @Test fun rootFoldable() = shot("root-foldable-light", null, Appearance.Light)
    @Config(qualifiers = Windows.DESKTOP) @Test fun rootDesktop() = shot("root-desktop-light", null, Appearance.Light)
    @Config(qualifiers = Windows.DESKTOP) @Test fun notificationsDesktopDark() = shot("notifications-desktop-dark", "notifications", Appearance.Dark)
}

@RunWith(AndroidJUnit4::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = Windows.PHONE, fontScale = 2.0f)
class SettingsLargeTextScreenshotTest {
    @get:Rule val compose = createComposeRule()

    private fun shot(name: String, page: String?) {
        compose.setContent { TaskeniTheme(Appearance.Light) { SettingsPageContent(page, sampleState(), SettingsActions()) } }
        compose.captureScreen("settings/$name")
    }

    @Test fun root() = shot("root-phone-font200", null)
    @Test fun appearance() = shot("appearance-phone-font200", "appearance")
    @Test fun notifications() = shot("notifications-phone-font200", "notifications")
}
