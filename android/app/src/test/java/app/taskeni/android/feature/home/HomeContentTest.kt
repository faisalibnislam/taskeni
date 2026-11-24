package app.taskeni.android.feature.home

import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.junit4.StateRestorationTester
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertIsOn
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.isPopup
import androidx.compose.ui.test.isToggleable
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.pressKey
import androidx.compose.ui.test.swipeUp
import androidx.compose.ui.test.withKeyDown
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.hasScrollAction
import androidx.compose.ui.unit.Density
import androidx.test.ext.junit.runners.AndroidJUnit4
import app.taskeni.android.designsystem.Appearance
import app.taskeni.android.designsystem.TaskeniTheme
import app.taskeni.android.shell.AccountInfo
import app.taskeni.android.shell.LocalAccount
import app.taskeni.android.shell.LocalNavigator
import app.taskeni.android.testing.Windows
import app.taskeni.android.testing.captureScreen
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.util.Locale

@RunWith(AndroidJUnit4::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = Windows.PHONE)
class HomeContentTest {
    @get:Rule val compose = createComposeRule()

    private val data = DemoFixtures.load()
    private val loaded = HomeBuilder.build(data.home, data.mine, data.inbox, data.people, localDay = "2026-11-23", hour = 9, locale = Locale.US)

    private fun show(state: HomeUiState, appearance: Appearance = Appearance.Light, actions: HomeActions = HomeActions(), fontScale: Float? = null) {
        compose.setContent {
            Frame(appearance, fontScale) { HomeContent(state, actions) }
        }
    }

    @Composable
    private fun Frame(appearance: Appearance, fontScale: Float?, content: @Composable () -> Unit) {
        val density = LocalDensity.current
        CompositionLocalProvider(
            LocalNavigator provides FakeNavigator(),
            LocalAccount provides AccountInfo(data.home.me, "Taskeni Team", demo = true),
            LocalDensity provides (fontScale?.let { Density(density.density, it) } ?: density),
        ) {
            TaskeniTheme(appearance) { content() }
        }
    }

    // ---- Behaviour ----

    @Test fun showsTheCardsAndOpensMyTasks() {
        var opened = 0
        var set: TaskSetSource? = null
        show(loaded, actions = HomeActions(openMyTasks = { opened++ }, openSet = { set = it }))
        compose.onNodeWithText("At a glance").assertIsDisplayed()
        compose.onNodeWithContentDescription("Assigned to you").performClick()
        assertEquals(1, opened)
        compose.onAllNodesWithText("Overdue")[0].performClick()
        assertEquals(TaskSetSource.Overdue, set)
        compose.onNode(hasScrollAction()).performScrollToNode(hasText("See all"))
        compose.onNodeWithText("See all").performClick()
        assertEquals(2, opened)
    }

    @Test fun yourTasksTabsShowTheirEmptyCopy() {
        val noLate = loaded.copy(yourTasks = loaded.yourTasks + (YourTasksTab.Overdue to emptyList()))
        show(noLate)
        compose.onNode(hasScrollAction()).performScrollToNode(hasText("No date"))
        // The second "Overdue" is Your tasks' tab (the first is At a glance's well).
        compose.onAllNodesWithText("Overdue")[1].performClick()
        compose.onNode(hasScrollAction()).performScrollToNode(hasText("Nothing overdue"))
        compose.onNodeWithText("Every task assigned to you is still inside its due date.").assertIsDisplayed()
    }

    @Test fun errorOffersTryAgain() {
        var retried = 0
        show(HomeUiState(error = "You're offline."), actions = HomeActions(retry = { retried++ }))
        compose.onNodeWithText("Couldn't load your work").assertIsDisplayed()
        compose.onNodeWithText("Try again").performClick()
        assertEquals(1, retried)
    }

    // ---- Screenshots ----

    @Test fun phoneLight() { show(loaded); compose.captureScreen("home/phone-light") }

    @Test fun phoneDark() { show(loaded, Appearance.Dark); compose.captureScreen("home/phone-dark") }

    /** The whole page on a very tall phone, to review every card at phone width. */
    @Config(qualifiers = "w411dp-h3000dp-xxhdpi")
    @Test fun phoneAllCards() { show(loaded); compose.captureScreen("home/phone-all-cards") }

    @Config(qualifiers = "w411dp-h3000dp-xxhdpi")
    @Test fun phoneAllCardsDark() { show(loaded, Appearance.Dark); compose.captureScreen("home/phone-all-cards-dark") }

    @Config(qualifiers = "w411dp-h3600dp-xxhdpi")
    @Test fun phoneLargeText() { show(loaded, fontScale = 2f); compose.captureScreen("home/phone-font-200") }

    @Config(qualifiers = Windows.TABLET)
    @Test fun tabletLight() { show(loaded); compose.captureScreen("home/tablet-light") }

    @Config(qualifiers = Windows.TABLET)
    @Test fun tabletDark() { show(loaded, Appearance.Dark); compose.captureScreen("home/tablet-dark") }

    @Config(qualifiers = "w1280dp-h2000dp-xhdpi")
    @Test fun tabletAllCards() { show(loaded); compose.captureScreen("home/tablet-all-cards") }

    @Test fun phoneLoading() { show(HomeUiState()); compose.captureScreen("home/phone-loading") }

    @Config(qualifiers = FormFactors.FOLDABLE)
    @Test fun foldableLight() { show(loaded); compose.captureScreen("home/foldable-light") }

    @Config(qualifiers = FormFactors.PHONE_LANDSCAPE)
    @Test fun phoneLandscape() { show(loaded); compose.captureScreen("home/phone-landscape") }

    @Config(qualifiers = Windows.DESKTOP)
    @Test fun desktopLight() { show(loaded); compose.captureScreen("home/desktop-light") }

    @Config(qualifiers = Windows.DESKTOP)
    @Test fun desktopDark() { show(loaded, Appearance.Dark); compose.captureScreen("home/desktop-dark") }

    @Config(qualifiers = Windows.TABLET)
    @Test fun tabletLargeText() { show(loaded, fontScale = 2f); compose.captureScreen("home/tablet-font-200") }

    /** Scrolled to the end on a phone: the last card clears the New task button. */
    @Test fun phoneEndClearsTheFab() {
        show(loaded)
        compose.onNode(hasScrollAction()).performScrollToNode(hasText("Analytics"))
        repeat(3) { compose.onNode(hasScrollAction()).performTouchInput { swipeUp() } }
        compose.captureScreen("home/phone-end")
    }

    // ---- Adaptive behaviour ----

    @Test fun yourTasksTabSurvivesRecreation() {
        val restore = StateRestorationTester(compose)
        restore.setContent { Frame(Appearance.Light, null) { HomeContent(loaded, HomeActions()) } }
        val overdueTab = hasText("Overdue") and isToggleable()
        compose.onNode(hasScrollAction()).performScrollToNode(overdueTab)
        compose.onNode(overdueTab).performClick().assertIsOn()
        restore.emulateSavedInstanceStateRestore()
        compose.onNode(hasScrollAction()).performScrollToNode(overdueTab)
        compose.onNode(overdueTab).assertIsOn()
    }

    @OptIn(ExperimentalTestApi::class)
    @Test fun f5AndCtrlRRefresh() {
        var refreshed = 0
        show(loaded, actions = HomeActions(refresh = { refreshed++ }))
        val glance = compose.onNodeWithContentDescription("Assigned to you")
        compose.useKeyboard()
        glance.performSemanticsAction(SemanticsActions.RequestFocus)
        glance.assertIsFocused()
        glance.performKeyInput { pressKey(Key.F5) }
        glance.performKeyInput { withKeyDown(Key.CtrlLeft) { pressKey(Key.R) } }
        assertEquals(2, refreshed)
    }

    @Test fun aboutButtonsHaveTooltips() {
        show(loaded)
        compose.onNode(hasScrollAction()).performScrollToNode(hasContentDescription("About Waiting on me"))
        compose.onNodeWithContentDescription("About Waiting on me").performTouchInput { longClick() }
        compose.onNode(hasText("About Waiting on me") and hasAnyAncestor(isPopup())).assertIsDisplayed()
    }
}
