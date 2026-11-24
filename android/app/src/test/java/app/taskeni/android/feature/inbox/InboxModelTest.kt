package app.taskeni.android.feature.inbox

import app.taskeni.android.model.InboxItem
import app.taskeni.android.model.InboxPage
import app.taskeni.android.model.Reminder
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant
import java.time.ZoneId
import java.time.ZonedDateTime

class InboxModelTest {
    private val zone = ZoneId.of("Europe/London")
    private val now: Instant = ZonedDateTime.of(2026, 11, 23, 14, 0, 0, 0, zone).toInstant() // a Monday
    private val items = InboxFixtures.items(now.toEpochMilli().toDouble())

    @Test fun groupsOneCardPerTaskNewestFirst() {
        val list = InboxModel.list(items, InboxTab.All, InboxFilters())
        assertEquals(listOf("t3", "t6", "t5", "t13", "t14"), list.groups.map { it.id })
        // The tour has two updates, newest first.
        assertEquals(listOf("n2", "n4"), list.groups[1].items.map { it.id })
        assertEquals(3, list.loadedUnread)
    }

    @Test fun tabsFollowTheWebRules() {
        val archived = items.map { if (it.id == "n2") it.copy(archived = true) else it }
        assertEquals(listOf("t3"), InboxModel.list(archived, InboxTab.Mentioned, InboxFilters()).groups.map { it.id })
        assertEquals(emptyList<String>(), InboxModel.list(archived, InboxTab.Assigned, InboxFilters()).groups.map { it.id })
        assertEquals(listOf("t6"), InboxModel.list(archived, InboxTab.Archive, InboxFilters()).groups.map { it.id })
        assertEquals(listOf("t14"), InboxModel.list(archived, InboxTab.Bookmarks, InboxFilters()).groups.map { it.id })
    }

    @Test fun filtersByUnreadKindPersonBoardAndWords() {
        assertEquals(listOf("t3", "t6", "t5"), InboxModel.list(items, InboxTab.All, InboxFilters(unreadOnly = true)).groups.map { it.id })
        assertEquals(listOf("t5", "t13"), InboxModel.list(items, InboxTab.All, InboxFilters(kinds = setOf("comment"))).groups.map { it.id })
        assertEquals(listOf("t3", "t14"), InboxModel.list(items, InboxTab.All, InboxFilters(person = "u_marco")).groups.map { it.id })
        assertEquals(listOf("t5"), InboxModel.list(items, InboxTab.All, InboxFilters(board = "b_website")).groups.map { it.id })
        // Every word must match somewhere: title, key, board, person, text or comment.
        assertEquals(listOf("t3"), InboxModel.list(items, InboxTab.All, InboxFilters(), InboxModel.words("pricing notes")).groups.map { it.id })
        assertEquals(listOf("t5"), InboxModel.list(items, InboxTab.All, InboxFilters(), InboxModel.words("TSK-17")).groups.map { it.id })
    }

    @Test fun alertsKindCoversTeamSystemAutomationAndForms() {
        val alert = InboxItem("a1", "automation", "ran a rule", now.toEpochMilli().toDouble())
        assertEquals(1, InboxModel.list(listOf(alert), InboxTab.All, InboxFilters(kinds = setOf("alert"))).groups.size)
    }

    @Test fun countsUnreadCardsPerTabAndAllCardsForBookmarksAndArchive() {
        val base = InboxModel.base(InboxPage(items = items, reminders = listOf(Reminder("r1", "t6", 1.0))))
        assertEquals(3, base.counts[InboxTab.All])
        assertEquals(1, base.counts[InboxTab.Mentioned])
        assertEquals(1, base.counts[InboxTab.Assigned])
        assertEquals(1, base.counts[InboxTab.Bookmarks])
        assertEquals(null, base.counts[InboxTab.Archive])
        assertEquals("r1", base.reminders["t6"]?.id)
        assertEquals(listOf("Dana Kim", "Jun Park", "Marco Ruiz", "Priya Shah"), base.people.map { it.name })
        assertEquals(listOf("b_marketing", "b_website"), base.boards.map { it.id })
    }

    @Test fun daySections() {
        fun at(daysAgo: Long, hour: Int) = ZonedDateTime.of(2026, 11, 23, hour, 0, 0, 0, zone).minusDays(daysAgo).toInstant().toEpochMilli().toDouble()
        assertEquals(InboxDay.Today, InboxModel.day(at(0, 0), now, zone))
        assertEquals(InboxDay.Yesterday, InboxModel.day(at(1, 23), now, zone))
        assertEquals(InboxDay.ThisWeek, InboxModel.day(at(6, 9), now, zone))
        assertEquals(InboxDay.Earlier, InboxModel.day(at(7, 9), now, zone))

        val list = InboxModel.list(items, InboxTab.All, InboxFilters())
        val sections = InboxModel.sections(list, InboxModel.base(InboxPage(items = items)), emptySet(), InboxTab.All, "2026-11-23", now, zone)
        assertEquals(listOf(InboxDay.Today, InboxDay.Yesterday, InboxDay.ThisWeek), sections.map { it.day })
        assertEquals(listOf("t3", "t6", "t5"), sections[0].cards.map { it.id })
    }

    @Test fun linesReadLikeIos() {
        assertEquals("Marco Ruiz mentioned you", InboxModel.line(items[0]))
        assertEquals("Dana Kim assigned you", InboxModel.line(items[1]))
        assertEquals("Jun Park commented", InboxModel.line(items[2]))
        assertEquals("Is due tomorrow", InboxModel.line(items[3]))
        assertEquals("Jun Park moved this to Review", InboxModel.line(items[4]))
        assertEquals("Reminder for you", InboxModel.line(items[3].copy(kind = "reminder")))
        assertEquals("Ana joined the workspace", InboxModel.line(InboxItem("x", "team", "joined the workspace", 0.0, actor = InboxFixtures.marco.copy(name = "Ana"))))
    }

    @Test fun relativeTime() {
        val ms = now.toEpochMilli().toDouble()
        assertEquals("just now", InboxModel.relativeTime(ms - 20_000, now, zone))
        assertEquals("1 minute ago", InboxModel.relativeTime(ms - 60_000, now, zone))
        assertEquals("9 minutes ago", InboxModel.relativeTime(ms - 9 * 60_000, now, zone))
        assertEquals("3 hours ago", InboxModel.relativeTime(ms - 3 * 3_600_000, now, zone))
        assertEquals("yesterday", InboxModel.relativeTime(ms - 26 * 3_600_000, now, zone))
        assertEquals("4 days ago", InboxModel.relativeTime(ms - 4 * 86_400_000, now, zone))
        assertEquals("Nov 11, 2026", InboxModel.relativeTime(ms - 12 * 86_400_000, now, zone))
    }

    @Test fun quickReminders() {
        val q = InboxModel.quickReminders(now, zone)
        assertEquals(listOf("later", "tomorrow", "monday"), q.map { it.id })
        assertEquals("5:00 PM", q[0].time)
        assertEquals(ZonedDateTime.of(2026, 11, 24, 9, 0, 0, 0, zone).toInstant().toEpochMilli(), q[1].atMillis)
        assertEquals(ZonedDateTime.of(2026, 11, 30, 9, 0, 0, 0, zone).toInstant().toEpochMilli(), q[2].atMillis)
        // 22:10 + 3 h is tomorrow: no "Later today".
        val late = ZonedDateTime.of(2026, 11, 23, 22, 10, 0, 0, zone).toInstant()
        assertEquals(listOf("tomorrow", "monday"), InboxModel.quickReminders(late, zone).map { it.id })
        // Rounds up to the quarter hour.
        val odd = ZonedDateTime.of(2026, 11, 23, 9, 7, 0, 0, zone).toInstant()
        assertEquals("12:15 PM", InboxModel.quickReminders(odd, zone)[0].time)
    }

    @Test fun cardModel() {
        val list = InboxModel.list(items, InboxTab.All, InboxFilters())
        val base = InboxModel.base(InboxPage(items = items, reminders = listOf(Reminder("r1", "t6", now.toEpochMilli() + 3_600_000.0))))
        val tour = InboxModel.card(list.groups[1], base, emptySet(), InboxTab.All, "2026-11-23", now, zone)
        assertEquals("TSK-20 · Marketing · Doing", tour.meta)
        assertTrue(tour.unread)
        assertEquals(listOf("n2"), tour.unreadIds)
        assertEquals("Reminder Mon, Nov 23, 3:00 PM", tour.reminderText)
        assertEquals("Tomorrow", tour.due?.text)
        val done = InboxModel.card(list.groups[4], base, emptySet(), InboxTab.All, "2026-11-23", now, zone)
        assertTrue(done.done)
        assertEquals(null, done.due)
        assertFalse(done.mine)
    }

    @Test fun showsThreeUpdatesUntilExpanded() {
        val many = (1..5).map { i -> items[0].copy(id = "m$i", at = items[0].at - i * 1000) }
        val g = InboxModel.list(many, InboxTab.All, InboxFilters()).groups.single()
        val base = InboxBase()
        val closed = InboxModel.card(g, base, emptySet(), InboxTab.All, "2026-11-23", now, zone)
        assertEquals(3, closed.updates.size)
        assertEquals(2, closed.hiddenUpdates)
        val open = InboxModel.card(g, base, setOf(g.id), InboxTab.All, "2026-11-23", now, zone)
        assertEquals(5, open.updates.size)
        assertTrue(open.canCollapse)
    }

    @Test fun undoMarkAllSkipsRowsThatWereReadAlready() {
        val restore = InboxModel.undoMarkAll(listOf("n1", "n2", "n4", "unloaded"), items)
        assertEquals(listOf("n1", "n2", "unloaded"), restore)
    }
}
