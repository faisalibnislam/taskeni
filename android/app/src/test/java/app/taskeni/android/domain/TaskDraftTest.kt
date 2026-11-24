package app.taskeni.android.domain

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

// DeepLink and SharedContent cases from BridgeAndQueueTests.swift, QuickAddService cases from
// APIClientTests.swift (the parts that don't need a network), plus Android additions.
class TaskDraftTest {
    @Test fun deepLinksRoundTrip() {
        val links = listOf(
            DeepLink.AddTask("Read this & that", "https://x.com/?a=1"),
            DeepLink.OpenTask("TSK-4"),
            DeepLink.OpenPath("/b/1/t/2"),
            DeepLink.QuickAdd,
        )
        for (link in links) assertEquals(link, DeepLink.parse(link.url))
        assertNull(DeepLink.parse("taskeni://open?path=//evil"))
        assertNull(DeepLink.parse("https://x.com"))
    }

    @Test fun deepLinkUrlsMatchUrlComponents() {
        // Expected strings are what URLComponents produces on iOS for the same links.
        assertEquals(
            "taskeni://add?title=Read%20this%20%26%20that%20+%20%C3%A9/?%3D%23x&description=https://x.com/?a%3D1%20b",
            DeepLink.AddTask("Read this & that + é/?=#x", "https://x.com/?a=1 b").url,
        )
        assertEquals("taskeni://quick-add", DeepLink.QuickAdd.url)
        assertEquals("taskeni://task?key=TSK-4", DeepLink.OpenTask("TSK-4").url)
        assertEquals("taskeni://open?path=/b/1/t/2", DeepLink.OpenPath("/b/1/t/2").url)
    }

    @Test fun deepLinkParsing() {
        assertEquals(DeepLink.OpenTask("TSK 42"), DeepLink.parse("taskeni://task/TSK%2042?x"))
        assertEquals(DeepLink.QuickAdd, DeepLink.parse("TASKENI://QUICK-ADD"))
        // "+" is not a space in a URL query.
        assertEquals(DeepLink.AddTask("a+b c"), DeepLink.parse("taskeni://add?title=a+b%20c&title=2"))
        // Unencoded spaces are tolerated, as URL(string:) does on iOS 17+.
        assertEquals(DeepLink.AddTask("Buy milk"), DeepLink.parse("taskeni://add?title=Buy milk"))
        assertEquals(DeepLink.AddTask("Buy milk"), DeepLink.parse("taskeni://add?title=Buy%20milk&description="))
        assertNull(DeepLink.parse("taskeni://add?title=%20%20"))
        assertNull(DeepLink.parse("taskeni://add"))
        assertNull(DeepLink.parse("taskeni://task"))
        assertNull(DeepLink.parse("taskeni://open?path=b/1"))
        assertNull(DeepLink.parse("taskeni://elsewhere"))
    }

    @Test fun sharedContentDrafts() {
        val a = SharedContent.draft(title = "Great article", text = null, url = "https://x.com/a")
        assertEquals("Great article", a.title)
        assertEquals("https://x.com/a", a.description)
        val b = SharedContent.draft(title = null, text = "\nFirst line\nmore detail", url = null)
        assertEquals("First line", b.title)
        assertEquals("more detail", b.description)
        val c = SharedContent.draft(title = null, text = null, url = "https://example.com/x")
        assertEquals("Read example.com", c.title)
    }

    @Test fun sharedContentEdges() {
        assertEquals(SharedDraft("Shared item", ""), SharedContent.draft(null, "  \n ", null))
        val long = SharedContent.draft("x".repeat(600), null, null)
        assertEquals(498, long.title.length)
        assertTrue(long.title.endsWith("…"))
        val withText = SharedContent.draft("Title", "Title", "https://x.com")
        assertEquals("https://x.com", withText.description)
        val both = SharedContent.draft("Title", "Body\nmore", "https://x.com")
        assertEquals("https://x.com\n\nBody\nmore", both.description)
    }

    @Test fun newTaskBodyOmitsEmptyFields() {
        val body = NewTask(board = "b_1", title = "A", assignees = emptyList(), priority = "none", labels = emptyList(), clientKey = "k")
        assertEquals(mapOf("board" to "b_1", "title" to "A", "client_key" to "k"), body.toBody())
        assertEquals("""{"board":"b_1","title":"A","client_key":"k"}""", body.toJson().toString())
    }

    @Test fun quickAddDraftAndStrictRetry() {
        val first = QuickAddService.draft("Write brief #nope !high", boardId = "b_1", today = "2026-10-14", clientKey = "key-1")
        assertEquals("Write brief", first.body.title)
        assertEquals(listOf("nope"), first.body.labels)
        assertEquals("key-1", first.body.toBody()["client_key"])

        val serverMessage = "The Design board has no label \"nope\". Its labels: Bug."
        assertTrue(QuickAddService.shouldRetryStrict(400, serverMessage))
        val strict = QuickAddService.draft("Write brief #nope !high", boardId = "b_1", today = "2026-10-14", strict = true, clientKey = "key-1")
        val json = strict.body.toBody()
        assertEquals("Write brief #nope", json["title"])
        assertEquals("high", json["priority"])
        assertNull(json["labels"])
        assertEquals("key-1", json["client_key"])
        assertTrue(QuickAddService.strictRetryNote(serverMessage).contains("Left it in the title"))
    }

    @Test fun unresolvedReferenceDecision() {
        assertTrue(QuickAddService.isUnresolvedReference("The Design board has no label \"x\"."))
        assertFalse(QuickAddService.isUnresolvedReference("Give the task a title."))
        assertTrue(QuickAddService.shouldRetryStrict(422, "No one called \"zed\" is on this board."))
        assertFalse(QuickAddService.shouldRetryStrict(500, "has no label"))
        assertFalse(QuickAddService.shouldRetryStrict(400, "Give the task a title."))
    }

    @Test fun quickAddOverridesAndNotes() {
        val d = QuickAddService.draft("Water plants daily", "b_1", "2026-10-14", dueDate = "2026-12-01", priority = QuickAddPriority.LOW)
        assertEquals("2026-12-01", d.body.dueDate)
        assertEquals("low", d.body.priority)
        assertEquals(QuickAddService.REPEAT_NOTE, QuickAddService.successNote(d.parsed))
        assertNull(QuickAddService.successNote(QuickAddService.draft("A", "b_1", "2026-10-14").parsed))
        assertEquals(QuickAddService.EMPTY_TITLE_MESSAGE, QuickAddService.validate(NewTask(board = "b", title = "")))
        assertNull(QuickAddService.validate(NewTask(board = "b", title = "A")))
        assertEquals("Taskeni couldn't accept that request. Left it in the title.", QuickAddService.strictRetryNote(""))
    }
}
