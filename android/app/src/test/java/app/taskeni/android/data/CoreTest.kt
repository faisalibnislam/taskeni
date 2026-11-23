package app.taskeni.android.data

import app.taskeni.android.data.TaskEdits.applying
import app.taskeni.android.data.TaskEdits.moving
import app.taskeni.android.model.BoardDetail
import app.taskeni.android.model.BoardList
import app.taskeni.android.model.BoardTask
import app.taskeni.android.model.HomeData
import app.taskeni.android.model.LabelTag
import app.taskeni.android.model.Person
import app.taskeni.android.model.TaskSummary
import app.taskeni.android.network.ApiException
import app.taskeni.android.network.ConvexHttp
import app.taskeni.android.network.ServerConfig
import app.taskeni.android.network.Wire
import app.taskeni.android.session.NativeAuth
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate

class TaskEditsTest {
    private val summary = TaskSummary(id = "t1", key = "TSK-1", title = "Old", dueDate = "2026-11-20", dueTime = "09:00", priority = "low")

    @Test fun patchSetsAndClearsDates() {
        val p = TaskPatch(title = "New", dueDate = Change("2026-11-25"), dueTime = Change(null))
        val s = summary.applying(p)
        assertEquals("New", s.title)
        assertEquals("2026-11-25", s.dueDate)
        assertNull(s.dueTime)
        assertEquals("low", s.priority)
    }

    @Test fun absentFieldsAreKept() {
        val s = summary.applying(TaskPatch(done = true))
        assertTrue(s.done)
        assertEquals("2026-11-20", s.dueDate)
        assertEquals("09:00", s.dueTime)
    }

    @Test fun assigneesAndLabelsReachEveryShape() {
        val p = TaskPatch(assignees = listOf(Person("u1", "Ada")), labels = listOf(LabelTag("l1", "Bug", "red")))
        assertEquals(listOf("Ada"), summary.applying(p).assignees)
        val b = BoardTask("t1").applying(p)
        assertEquals(listOf("u1"), b.assigneeIds)
        assertEquals(listOf("l1"), b.labelIds)
    }

    @Test fun homeEditMatchesByIdOrKey() {
        val home = HomeData(today = "2026-11-23", dueToday = listOf(summary))
        assertTrue(home.applying("TSK-1", TaskPatch(done = true)).dueToday.single().done)
        assertFalse(home.applying("other", TaskPatch(done = true)).dueToday.single().done)
    }

    @Test fun patchJsonUsesWireNames() {
        val json = TaskPatch(dueDate = Change(null), labels = listOf(LabelTag("l1", "Bug")), assignees = listOf(Person("u1", "Ada")), listId = "l2").toJson()
        assertEquals("null", json["due_date"].toString())
        assertEquals("Bug", json["labels"]!!.jsonArray.single().jsonPrimitive.content)
        assertEquals("u1", json["assignees"]!!.jsonArray.single().jsonPrimitive.content)
        assertEquals("l2", json["list"]!!.jsonPrimitive.content)
        assertTrue(TaskPatch().isEmpty)
    }
}

class BoardMoveTest {
    private val board = BoardDetail(
        id = "b", completionListId = "done",
        lists = listOf(BoardList("todo"), BoardList("doing"), BoardList("done")),
        tasks = listOf(
            BoardTask("a", listId = "todo", order = 1.0), BoardTask("b", listId = "todo", order = 2.0),
            BoardTask("c", listId = "doing", order = 1.0),
        ),
    )

    @Test fun moveBetweenListsKeepsOrder() {
        val moved = board.moving("a", "doing", 0)
        val doing = moved.tasks.filter { it.listId == "doing" }
        assertEquals(listOf("a", "c"), doing.map { it.id })
        assertTrue(doing[0].order < doing[1].order)
    }

    @Test fun moveToEnd() {
        val moved = board.moving("a", "todo", null)
        assertEquals(listOf("b", "a"), moved.tasks.filter { it.listId == "todo" }.map { it.id })
    }

    @Test fun completionListCompletesAndReopens() {
        val done = board.moving("c", "done", null)
        assertTrue(done.tasks.first { it.id == "c" }.done)
        val back = done.moving("c", "todo", 0)
        assertFalse(back.tasks.first { it.id == "c" }.done)
    }
}

class WireTest {
    @Test fun cursorsAreWrittenPlain() {
        assertEquals("1763912345678.123", Wire.plain(1763912345678.123))
        assertFalse(Wire.plain(1.7e12).contains("E"))
    }

    @Test fun snakeCaseDecoding() {
        val t = Wire.rest.decodeFromString(TaskSummary.serializer(), """{"id":"t1","due_date":"2026-11-23","label_tags":[{"id":"l","name":"Bug"}],"unknown":1}""")
        assertEquals("2026-11-23", t.dueDate)
        assertEquals("Bug", t.labelTags.single().name)
    }

    @Test fun convexErrorsMapToKinds() {
        assertTrue(ConvexHttp.mapError("", ConvexHttp.SIGN_IN_TO_CONTINUE) is ApiException.SignedOut)
        assertTrue(ConvexHttp.mapError("", ConvexHttp.SECOND_STEP) is ApiException.SecondStep)
        assertTrue(ConvexHttp.mapError("Could not verify OIDC token claim", null) is ApiException.SignedOut)
        assertEquals("That email and password don't match. Check them and try again.", ConvexHttp.mapError("Uncaught Error: InvalidSecret", null).message)
        assertEquals("Board name is taken", ConvexHttp.mapError("x", "\"Board name is taken\"").message)
    }

    @Test fun oauthUrlEncodesEverythingButAlphanumerics() {
        assertEquals("a%2Fb%3Fc%3Dd%26e%2D1", NativeAuth.strictEncode("a/b?c=d&e-1"))
    }

    @Test fun customServerDerivesCloudUrl() {
        val prod = ServerConfig.custom("https://foo-bar-123.convex.site", "https://app.example.com")
        assertEquals("https://foo-bar-123.convex.cloud", prod.cloudUrl)
        val local = ServerConfig.custom("http://192.168.1.5:3213", "http://192.168.1.5:3100")
        assertEquals("http://192.168.1.5:3212", local.cloudUrl)
    }
}

class DemoApiTest {
    @Test fun demoWorldAnswersAndEdits() = runTest {
        val api = DemoApi().apply { reset(LocalDate.of(2026, 11, 23)) }
        val home = api.home()
        assertEquals("2026-11-23", home.today)
        assertTrue(home.dueToday.any { it.key == "TSK-12" })
        api.updateTask("TSK-12", TaskPatch(done = true))
        assertTrue(api.task("t3").done)
        val created = api.createTask(NewTask(board = "Marketing", title = "From a test"), clientKey = "ck1")
        val again = api.createTask(NewTask(board = "Marketing", title = "From a test"), clientKey = "ck1")
        assertEquals("client keys de-duplicate creates", created.id, again.id)
        val page = api.inbox(2, null)
        assertEquals(2, page.items.size)
        val next = api.inbox(2, page.next)
        assertTrue(next.items.none { it.id in page.items.map { i -> i.id } })
    }
}
