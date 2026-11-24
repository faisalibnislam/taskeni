package app.taskeni.android.shell

import android.content.Intent
import android.net.Uri
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config

/** MainActivity is exported: everything an intent carries is untrusted until LaunchIntents accepts it. */
@RunWith(AndroidJUnit4::class)
@Config(sdk = [36])
class LaunchIntentsTest {
    private fun view(uri: String) = Intent(Intent.ACTION_VIEW, Uri.parse(uri))

    @Test fun knownPathsAreCanonical() {
        assertEquals("/t/TSK-12", LaunchIntents.safePath("t/TSK-12"))
        assertEquals("/b/b_marketing", LaunchIntents.safePath("/b/b_marketing/"))
        assertEquals("/b/b1/t/t3", LaunchIntents.safePath("/b/b1/t/t3"))
        assertEquals("/inbox", LaunchIntents.safePath("/inbox"))
        assertEquals("/settings", LaunchIntents.safePath("settings"))
    }

    @Test fun unknownOrHostilePathsAreDropped() {
        listOf(
            "", "/", "/admin", "/t", "/t/a/b", "/b/../t/x", "/t/%2e%2e", "/t/a b", "/t/" + "x".repeat(65),
            "https://evil.example/t/1", "/b/x/y/z", "/settings/../../", "javascript:alert(1)",
        ).forEach { assertNull(it, LaunchIntents.safePath(it)) }
    }

    @Test fun pathExtraIsValidated() {
        val ok = LaunchIntents.parse(Intent().putExtra("path", "/t/t3"), demoAllowed = false)
        assertEquals(LaunchRequest.Path("/t/t3"), ok.request)
        val bad = LaunchIntents.parse(Intent().putExtra("path", "/../../data"), demoAllowed = false)
        assertNull(bad.request)
    }

    @Test fun demoAndSectionOnlyWhereAllowed() {
        val intent = Intent().putExtra("demo", true).putExtra("section", "board-list")
        val release = LaunchIntents.parse(intent, demoAllowed = false)
        assertFalse(release.demo)
        assertNull(release.request)
        val debug = LaunchIntents.parse(intent, demoAllowed = true)
        assertTrue(debug.demo)
        assertEquals(LaunchRequest.Section("board-list"), debug.request)
        assertNull(LaunchIntents.parse(Intent().putExtra("section", "../x;rm"), demoAllowed = true).request)
    }

    @Test fun taskeniLinks() {
        assertEquals(LaunchRequest.Path("/t/TSK-12"), LaunchIntents.parse(view("taskeni://task/TSK-12"), false).request)
        assertNull(LaunchIntents.parse(view("taskeni://task/..%2F..%2Fx"), false).request)
        assertEquals(LaunchRequest.QuickAdd("Buy milk"), LaunchIntents.parse(view("taskeni://add?title=Buy%20milk"), false).request)
        assertEquals(LaunchRequest.QuickAdd(null), LaunchIntents.parse(view("taskeni://add"), false).request)
        assertNull(LaunchIntents.parse(view("taskeni://unknown/x"), false).request)
        // Other schemes never route, even if a filter were added later.
        assertNull(LaunchIntents.parse(view("https://app.taskeni.app/t/1"), false).request)
    }

    @Test fun oauthCallbacksGoOnlyToTheCallbackHandler() {
        val parsed = LaunchIntents.parse(view("taskeni://auth-callback?code=abc"), false)
        assertEquals("abc", parsed.oauthCallback?.getQueryParameter("code"))
        assertNull(parsed.request)
        assertNull(LaunchIntents.parse(view("taskeni://auth-callback?code=" + "a".repeat(5_000)), false).oauthCallback)
    }

    @Test fun sharedTextIsPlainAndBounded() {
        val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, "  Call Sam\u0000 tomorrow \u0007 ")
        assertEquals(LaunchRequest.QuickAdd("Call Sam tomorrow"), LaunchIntents.parse(send, false).request)
        val long = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, "x".repeat(10_000))
        assertEquals(2_000, (LaunchIntents.parse(long, false).request as LaunchRequest.QuickAdd).text?.length)
        val image = Intent(Intent.ACTION_SEND).setType("image/png").putExtra(Intent.EXTRA_TEXT, "hi")
        assertNull(LaunchIntents.parse(image, false).request)
        val empty = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, " \n ")
        assertNull(LaunchIntents.parse(empty, false).request)
    }

    @Test fun reopeningFromRecentsDoesNotReplayTheLink() {
        val intent = view("taskeni://task/t3").addFlags(Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY)
        assertEquals(ParsedLaunch(), LaunchIntents.parse(intent, false))
    }
}
