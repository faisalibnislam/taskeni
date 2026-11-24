package app.taskeni.android.feature.signin

import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.test.ext.junit.runners.AndroidJUnit4
import app.taskeni.android.designsystem.Appearance
import app.taskeni.android.designsystem.TaskeniTheme
import app.taskeni.android.session.WorkspaceChoice
import app.taskeni.android.testing.Windows
import app.taskeni.android.testing.captureScreen
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

private val welcome = SignInUiState(showDemo = true)

/** Behaviour of the stateless sign-in content. */
@RunWith(AndroidJUnit4::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = Windows.PHONE)
class SignInScreenTest {
    @get:Rule val compose = createComposeRule()

    @Test fun waysInCallTheirActions() {
        val asked = mutableListOf<String>()
        compose.setContent {
            TaskeniTheme(Appearance.Light) {
                SignInContent(
                    welcome,
                    SignInActions(onGoogle = { asked += "google" }, onApple = { asked += "apple" }, onEmail = { asked += it.name }, onDemo = { asked += "demo" }),
                )
            }
        }
        compose.onNodeWithText("Continue with Google").performClick()
        compose.onNodeWithText("Continue with Apple").performClick()
        compose.onNodeWithText("Continue with email").performClick()
        compose.onNodeWithText("Create an account", substring = true).performClick()
        compose.onNodeWithText("Try sample data").performClick()
        assertEquals(listOf("google", "apple", "SignIn", "SignUp", "demo"), asked)
    }

    @Test fun signInNeedsAnEmailAndPassword() {
        var submitted: Pair<String, String>? = null
        compose.setContent {
            TaskeniTheme(Appearance.Light) {
                SignInContent(SignInUiState(emailMode = EmailMode.SignIn), SignInActions(onSignIn = { e, p -> submitted = e to p }))
            }
        }
        compose.onNodeWithText("Email").performTextInput("priya@example.com")
        compose.onNodeWithText("Password").performTextInput("secret1")
        compose.onNode(androidx.compose.ui.test.hasText("Sign in") and androidx.compose.ui.test.hasClickAction()).assertIsEnabled().performClick()
        assertEquals("priya@example.com" to "secret1", submitted)
    }

    @Test fun signUpWaitsForAStrongPassword() {
        compose.setContent {
            TaskeniTheme(Appearance.Light) { SignInContent(SignInUiState(emailMode = EmailMode.SignUp), SignInActions()) }
        }
        val button = compose.onNode(androidx.compose.ui.test.hasText("Create account") and androidx.compose.ui.test.hasClickAction())
        compose.onNodeWithText("Your name").performTextInput("Priya Shah")
        compose.onNodeWithText("Email").performTextInput("priya@example.com")
        compose.onNodeWithText("Password").performTextInput("short")
        button.assertIsNotEnabled()
        compose.onNodeWithText("Password").performTextInput("ish123")
        button.assertIsEnabled()
    }

    @Test fun theSecondStepSubmitsAtSixDigits() {
        var code: String? = null
        compose.setContent {
            TaskeniTheme(Appearance.Light) {
                SignInContent(SignInUiState(step = SignInStep.SecondStep("priya@example.com")), SignInActions(onVerify = { code = it }))
            }
        }
        compose.onNodeWithText("6-digit code or backup code").performTextInput("123456")
        assertEquals("123456", code)
    }

    @Test fun anErrorOnTheWelcomePageIsAnAlert() {
        compose.setContent {
            TaskeniTheme(Appearance.Light) { SignInContent(welcome.copy(error = "Couldn't open the browser."), SignInActions()) }
        }
        compose.onNodeWithText("Couldn't sign in").assertExists()
    }
}

/** Screenshots: `./gradlew :app:recordRoborazziDebug --tests '*SignIn*'`. */
@RunWith(AndroidJUnit4::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = Windows.PHONE)
class SignInPhoneScreenshotTest {
    @get:Rule val compose = createComposeRule()

    private fun shot(name: String, state: SignInUiState, appearance: Appearance = Appearance.Light) {
        compose.setContent { TaskeniTheme(appearance) { SignInContent(state, SignInActions()) } }
        compose.captureScreen("signin/$name")
    }

    @Test fun welcomeLight() = shot("welcome-phone-light", welcome)
    @Test fun welcomeDark() = shot("welcome-phone-dark", welcome.copy(serverNote = "Server: Local (10.0.2.2)"), Appearance.Dark)
    @Test fun emailSignIn() = shot("email-signin-phone-light", SignInUiState(emailMode = EmailMode.SignIn, error = "That email and password don't match. Check them and try again."))
    @Test fun emailSignUpDark() = shot("email-signup-phone-dark", SignInUiState(emailMode = EmailMode.SignUp), Appearance.Dark)
    @Test fun resetCode() = shot("email-reset-phone-light", SignInUiState(emailMode = EmailMode.ResetCode))
    @Test fun secondStep() = shot("second-step-phone-light", SignInUiState(step = SignInStep.SecondStep("priya@example.com")))
    @Test fun chooseWorkspaceDark() = shot(
        "choose-workspace-phone-dark",
        SignInUiState(step = SignInStep.ChooseWorkspace(listOf(WorkspaceChoice("ws_side", "Northlight Studio", "N"), WorkspaceChoice("ws_team", "Taskeni Team", "T")), "ws_team")),
        Appearance.Dark,
    )
    @Test fun createWorkspace() = shot("create-workspace-phone-light", SignInUiState(step = SignInStep.CreateWorkspace("Priya Shah")))
    @Test fun finishing() = shot("finishing-phone-light", SignInUiState(step = SignInStep.Finishing, busy = true))
    @Test fun googleDark() = shot("google-phone-dark", SignInUiState(provider = "google", busy = true), Appearance.Dark)
}

@RunWith(AndroidJUnit4::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = Windows.TABLET)
class SignInTabletScreenshotTest {
    @get:Rule val compose = createComposeRule()

    private fun shot(name: String, state: SignInUiState, appearance: Appearance) {
        compose.setContent { TaskeniTheme(appearance) { SignInContent(state, SignInActions()) } }
        compose.captureScreen("signin/$name")
    }

    @Test fun welcomeLight() = shot("welcome-tablet-light", welcome, Appearance.Light)
    @Test fun welcomeDark() = shot("welcome-tablet-dark", welcome, Appearance.Dark)
    @Test fun emailLight() = shot("email-signin-tablet-light", SignInUiState(emailMode = EmailMode.SignIn), Appearance.Light)
    @Test fun signUpDark() = shot("email-signup-tablet-dark", SignInUiState(emailMode = EmailMode.SignUp), Appearance.Dark)
    @Test fun secondStepLight() = shot("second-step-tablet-light", SignInUiState(step = SignInStep.SecondStep("priya@example.com")), Appearance.Light)
    @Config(qualifiers = app.taskeni.android.feature.board.FOLDABLE_WINDOW) @Test fun welcomeFoldable() = shot("welcome-foldable-light", welcome, Appearance.Light)
    @Config(qualifiers = app.taskeni.android.feature.board.FOLDABLE_WINDOW) @Test fun emailFoldable() = shot("email-signin-foldable-light", SignInUiState(emailMode = EmailMode.SignIn), Appearance.Light)
    @Config(qualifiers = Windows.DESKTOP) @Test fun welcomeDesktop() = shot("welcome-desktop-light", welcome, Appearance.Light)
    @Config(qualifiers = Windows.DESKTOP) @Test fun emailDesktopDark() = shot("email-signin-desktop-dark", SignInUiState(emailMode = EmailMode.SignIn), Appearance.Dark)
}

/** 200% font scale on a phone: nothing may clip. */
@RunWith(AndroidJUnit4::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = Windows.PHONE, fontScale = 2.0f)
class SignInLargeTextScreenshotTest {
    @get:Rule val compose = createComposeRule()

    @Test fun welcome() {
        compose.setContent { TaskeniTheme(Appearance.Light) { SignInContent(welcome, SignInActions()) } }
        compose.captureScreen("signin/welcome-phone-font200")
    }

    @Test fun email() {
        compose.setContent { TaskeniTheme(Appearance.Light) { SignInContent(SignInUiState(emailMode = EmailMode.SignUp), SignInActions()) } }
        compose.captureScreen("signin/email-signup-phone-font200")
    }
}
