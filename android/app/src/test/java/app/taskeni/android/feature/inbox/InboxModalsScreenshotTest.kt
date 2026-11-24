package app.taskeni.android.feature.inbox

import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.test.ext.junit.runners.AndroidJUnit4
import app.taskeni.android.designsystem.Appearance
import app.taskeni.android.designsystem.TaskeniTheme
import app.taskeni.android.model.InboxPage
import app.taskeni.android.model.Reminder
import app.taskeni.android.shell.LocalNavigator
import app.taskeni.android.testing.Windows
import app.taskeni.android.testing.captureModal
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.time.Instant
import java.time.ZoneId
import java.time.ZonedDateTime

/** The Inbox's filters sheet, reminder picker and batch confirmation, over the Inbox. */
@RunWith(AndroidJUnit4::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = Windows.PHONE)
class InboxModalsScreenshotTest {
    @get:Rule val compose = createComposeRule()

    private val zone = ZoneId.systemDefault()
    private val now: Instant = ZonedDateTime.now(zone).withHour(14).withMinute(0).toInstant()

    private fun state(filters: InboxFilters = InboxFilters()): InboxUiState {
        val items = InboxFixtures.items(now.toEpochMilli().toDouble())
        val page = InboxPage(unread = 3, items = items, reminders = listOf(Reminder("r1", "t6", now.toEpochMilli() + 3 * 3_600_000.0)))
        val list = InboxModel.list(items, InboxTab.All, filters)
        val base = InboxModel.base(page)
        return InboxUiState(
            loaded = true, tab = InboxTab.All, filters = filters, filtered = filters.count > 0,
            sections = InboxModel.sections(list, base, emptySet(), InboxTab.All, todayIn(zone, now), now, zone),
            counts = base.counts, people = base.people, boards = base.boards,
            unreadToMark = list.loadedUnread, cardCount = list.groups.size, totalUnread = 3,
        )
    }

    private fun show(appearance: Appearance, modal: @Composable (InboxUiState) -> Unit) {
        val s = state(InboxFilters(unreadOnly = true, kinds = setOf(InboxKind.all.first().value)))
        compose.setContent {
            CompositionLocalProvider(LocalNavigator provides TestNavigator()) {
                TaskeniTheme(appearance) {
                    InboxContent(s, RecordingInboxActions(), onOpenTask = {})
                    modal(s)
                }
            }
        }
        compose.waitForIdle()
    }

    private fun filters(form: String, appearance: Appearance = Appearance.Light) {
        show(appearance) { s -> InboxFiltersSheet(s.filters, s.people, s.boards, onChange = {}, onDismiss = {}) }
        compose.captureModal("inbox/filters-$form-${appearance.wire}")
    }

    private fun remind(form: String, time: Boolean, appearance: Appearance = Appearance.Light) {
        show(appearance) { RemindPicker("Write the launch brief", onPick = {}, onDismiss = {}) }
        if (time) { compose.onNodeWithText("Next").performClick(); compose.waitForIdle() }
        compose.captureModal("inbox/remind-${if (time) "time" else "date"}-$form-${appearance.wire}")
    }

    private fun confirm(form: String, appearance: Appearance = Appearance.Light) {
        show(appearance) { ConfirmDialog("Archive 30 cards?", "Archive all", onConfirm = {}, onDismiss = {}) }
        compose.captureModal("inbox/confirm-$form-${appearance.wire}")
    }

    @Test fun filtersPhone() = filters("phone")
    @Test fun filtersPhoneDark() = filters("phone", Appearance.Dark)
    @Config(qualifiers = Windows.TABLET) @Test fun filtersTablet() = filters("tablet")
    @Test fun remindDatePhone() = remind("phone", time = false)
    @Test fun remindTimePhone() = remind("phone", time = true)
    @Test fun remindTimePhoneDark() = remind("phone", time = true, Appearance.Dark)
    @Config(qualifiers = Windows.TABLET) @Test fun remindTimeTablet() = remind("tablet", time = true)
    @Test fun confirmPhone() = confirm("phone")
    @Test fun confirmPhoneDark() = confirm("phone", Appearance.Dark)
    @Config(qualifiers = Windows.TABLET) @Test fun confirmTablet() = confirm("tablet")
}
