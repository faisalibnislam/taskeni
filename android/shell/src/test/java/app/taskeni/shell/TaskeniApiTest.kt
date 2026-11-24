package app.taskeni.shell

import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import mockwebserver3.MockResponse
import mockwebserver3.MockWebServer
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Before
import org.junit.Test

class TaskeniApiTest {
    private lateinit var server: MockWebServer
    private lateinit var api: TaskeniApi

    @Before fun start() {
        server = MockWebServer().apply { start() }
        val base = server.url("/").toString().trimEnd('/')
        api = TaskeniApi(DeviceStore.Link("tk_secret", base, "w1", "Acme", "Ada"), userAgent = "test")
    }

    @After fun stop() = server.close()

    @Test fun homeDecodesSnakeCaseWithTheToken() = runTest {
        server.enqueue(MockResponse.Builder().body(
            """{"today":"2026-11-24","workspace":{"id":"w1","name":"Acme"},"counts":{"overdue":2,"today":1},
               "overdue":[{"id":"t1","key":"T-1","title":"Old","board_id":"b1","due_date":"2026-11-20"}],
               "due_today":[{"id":"t2","key":"T-2","title":"Now","due_time":"09:30"}],
               "unread":4,"running_timer":{"id":"t2","key":"T-2","title":"Now","started_at":1764000000000.5},"extra":true}""",
        ).build())
        val home = api.home()
        val req = server.takeRequest()
        assertEquals("/api/v1/home", req.url.encodedPath)
        assertEquals("Bearer tk_secret", req.headers["Authorization"])
        assertEquals("b1", home.overdue.single().boardId)
        assertEquals("09:30", home.dueToday.single().dueTime)
        assertEquals(4, home.unread)
        assertEquals(1764000000000L, home.runningTimer!!.startedAt.toLong())
    }

    @Test fun createTaskSendsAClientKey() = runTest {
        server.enqueue(MockResponse.Builder().code(201).body("""{"id":"t9","key":"T-9","title":"Shared"}""").build())
        val created = api.createTask("b1", "Shared", "https://x.y", "ck-1")
        val req = server.takeRequest()
        assertEquals("POST", req.method)
        assertEquals("ck-1", req.headers["Idempotency-Key"])
        val body = Json.parseToJsonElement(req.body!!.utf8()).jsonObject
        assertEquals("b1", body["board"]!!.jsonPrimitive.content)
        assertEquals("ck-1", body["client_key"]!!.jsonPrimitive.content)
        assertEquals("https://x.y", body["description"]!!.jsonPrimitive.content)
        assertEquals("T-9", created.key)
    }

    @Test fun revokedTokenIsSignedOut() = runTest {
        server.enqueue(MockResponse.Builder().code(401).body("""{"error":"unauthorized"}""").build())
        try { api.boards(); fail() } catch (e: TaskeniApi.ApiError.SignedOut) { assertTrue(true) }
    }
}
