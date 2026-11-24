package app.taskeni.android.feature.board

import androidx.compose.ui.test.junit4.createComposeRule
import androidx.test.ext.junit.runners.AndroidJUnit4
import app.taskeni.android.designsystem.Appearance
import app.taskeni.android.testing.Windows
import app.taskeni.android.testing.captureScreen
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** The board's three views at phone and tablet sizes, light and dark (`./gradlew :app:recordRoborazziDebug`). */
@RunWith(AndroidJUnit4::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = Windows.PHONE)
class BoardScreenshotTest {
    @get:Rule val compose = createComposeRule()

    private fun shot(name: String, state: BoardUiState, appearance: Appearance) {
        compose.setContent { TestHost(appearance) { BoardContent(state, NoBoardActions) } }
        compose.waitForIdle()
        compose.captureScreen("board/$name-${appearance.wire}")
    }

    @Test fun boardPhoneLight() = shot("board-phone", BoardFixtures.state(BoardView.Board), Appearance.Light)
    @Test fun boardPhoneDark() = shot("board-phone", BoardFixtures.state(BoardView.Board), Appearance.Dark)
    @Test fun listPhoneLight() = shot("list-phone", BoardFixtures.state(BoardView.List), Appearance.Light)
    @Test fun listPhoneDark() = shot("list-phone", BoardFixtures.state(BoardView.List), Appearance.Dark)
    @Test fun calendarPhoneLight() = shot("calendar-phone", BoardFixtures.state(BoardView.Calendar), Appearance.Light)
    @Test fun calendarPhoneDark() = shot("calendar-phone", BoardFixtures.state(BoardView.Calendar), Appearance.Dark)

    @Config(qualifiers = Windows.TABLET) @Test fun boardTabletLight() = shot("board-tablet", BoardFixtures.state(BoardView.Board), Appearance.Light)
    @Config(qualifiers = Windows.TABLET) @Test fun boardTabletDark() = shot("board-tablet", BoardFixtures.state(BoardView.Board), Appearance.Dark)
    @Config(qualifiers = Windows.TABLET) @Test fun listTabletLight() = shot("list-tablet", BoardFixtures.state(BoardView.List), Appearance.Light)
    @Config(qualifiers = Windows.TABLET) @Test fun listTabletDark() = shot("list-tablet", BoardFixtures.state(BoardView.List), Appearance.Dark)
    @Config(qualifiers = Windows.TABLET) @Test fun calendarTabletLight() = shot("calendar-tablet", BoardFixtures.state(BoardView.Calendar), Appearance.Light)
    @Config(qualifiers = Windows.TABLET) @Test fun calendarTabletDark() = shot("calendar-tablet", BoardFixtures.state(BoardView.Calendar), Appearance.Dark)

    @Config(qualifiers = FOLDABLE_WINDOW) @Test fun boardFoldableLight() = shot("board-foldable", BoardFixtures.state(BoardView.Board), Appearance.Light)
    @Config(qualifiers = FOLDABLE_WINDOW) @Test fun calendarFoldableDark() = shot("calendar-foldable", BoardFixtures.state(BoardView.Calendar), Appearance.Dark)
    @Config(qualifiers = Windows.DESKTOP) @Test fun boardDesktopLight() = shot("board-desktop", BoardFixtures.state(BoardView.Board), Appearance.Light)
    @Config(qualifiers = Windows.DESKTOP) @Test fun boardDesktopDark() = shot("board-desktop", BoardFixtures.state(BoardView.Board), Appearance.Dark)
    @Config(qualifiers = Windows.DESKTOP) @Test fun listDesktopLight() = shot("list-desktop", BoardFixtures.state(BoardView.List), Appearance.Light)
    @Config(qualifiers = Windows.DESKTOP) @Test fun calendarDesktopLight() = shot("calendar-desktop", BoardFixtures.state(BoardView.Calendar), Appearance.Light)
    @Config(qualifiers = Windows.TABLET, fontScale = 2.0f) @Test fun boardTabletLargeText() = shot("board-tablet-200pct", BoardFixtures.state(BoardView.Board), Appearance.Light)

    /** 200% font size on a phone: nothing clipped. */
    @Config(qualifiers = "${Windows.PHONE}", fontScale = 2.0f) @Test fun boardPhoneLargeText() = shot("board-phone-200pct", BoardFixtures.state(BoardView.Board), Appearance.Light)
    @Config(qualifiers = "${Windows.PHONE}", fontScale = 2.0f) @Test fun listPhoneLargeText() = shot("list-phone-200pct", BoardFixtures.state(BoardView.List), Appearance.Light)

    @Test fun boardWithDraftLight() = shot(
        "board-draft-phone",
        BoardFixtures.state(BoardView.Board).copy(
            drafts = listOf(Draft("d1", app.taskeni.android.data.NewTask(board = "b_marketing", title = "Call the printer about the flyers", list = "l_m1"), "d1", "To do")),
        ),
        Appearance.Light,
    )
}
