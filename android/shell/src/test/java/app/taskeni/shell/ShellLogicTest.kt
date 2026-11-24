package app.taskeni.shell

import android.content.ComponentName
import android.content.Intent
import android.net.Uri
import app.taskeni.shell.share.SharedText
import app.taskeni.shell.widget.WidgetData
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

private val config = ShellConfig("https://app.taskeni.app")

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
class LinksTest {
    private fun classify(s: String) = Links.classify(Uri.parse(s), config)

    @Test fun appPagesLoadInTheWebView() {
        assertEquals(LinkAction.Load, classify("https://app.taskeni.app/b/abc"))
        assertEquals(LinkAction.Load, classify("https://APP.taskeni.app:443/my"))
    }

    @Test fun otherSitesOpenInACustomTab() {
        assertEquals(LinkAction.External(Uri.parse("https://taskeni.app/pricing")), classify("https://taskeni.app/pricing"))
        assertEquals(LinkAction.External(Uri.parse("https://app.taskeni.app.evil.com/")), classify("https://app.taskeni.app.evil.com/"))
        // Plain http leaves over https, except local hosts.
        assertEquals(LinkAction.External(Uri.parse("https://example.com/a")), classify("http://example.com/a"))
        assertEquals(LinkAction.External(Uri.parse("http://localhost:3000/")), classify("http://localhost:3000/"))
    }

    @Test fun oauthStartGoesThroughTheAppsStartPage() {
        val action = classify("https://intent-heron-742.convex.site/api/auth/signin/google?redirectTo=%2Foauth%2Fdone")
        assertTrue(action is LinkAction.OAuth)
        val start = (action as LinkAction.OAuth).startUrl
        assertEquals("https://app.taskeni.app/oauth/start", start.scheme + "://" + start.host + start.path)
        assertEquals("https://intent-heron-742.convex.site/api/auth/signin/google?redirectTo=%2Foauth%2Fdone", start.getQueryParameter("u"))
    }

    @Test fun systemSchemesAndEverythingElse() {
        assertEquals(LinkAction.System(Uri.parse("mailto:a@b.c")), classify("mailto:a@b.c"))
        assertEquals(LinkAction.System(Uri.parse("tel:+15551234")), classify("tel:+15551234"))
        assertEquals(LinkAction.Block, classify("javascript:alert(1)"))
        assertEquals(LinkAction.Block, classify("intent://x#Intent;scheme=http;end"))
        assertEquals(LinkAction.Block, classify("file:///sdcard/x"))
        assertEquals(LinkAction.Block, classify("content://x/y"))
        assertEquals(LinkAction.Retry, classify("taskeni-shell://retry"))
    }

    @Test fun safePaths() {
        assertEquals("/b/x?v=list", ShellConfig.safePath("/b/x?v=list"))
        assertEquals("/", ShellConfig.safePath("//evil.com/x"))
        assertEquals("/", ShellConfig.safePath("https://evil.com"))
        assertEquals("/", ShellConfig.safePath("/\\evil.com"))
        assertEquals("/", ShellConfig.safePath(null))
        assertEquals("https://app.taskeni.app/my", config.appUrl("/my"))
    }
}

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
class OAuthHandoffTest {
    @Test fun callbackLoadsThePageWithTheCode() {
        val url = OAuthHandoff.returnUrl(Uri.parse("taskeni://auth-callback?path=%2Fsignin%3Finvite%3Dabc&code=Xy_9-z"), config)
        assertEquals("https://app.taskeni.app/signin?invite=abc&code=Xy_9-z", url)
    }

    @Test fun aCodeInThePathIsReplaced() {
        val url = OAuthHandoff.returnUrl(Uri.parse("taskeni://auth-callback?path=%2Fsignin%3Fcode%3Dold&code=new"), config)
        assertEquals("https://app.taskeni.app/signin?code=new", url)
    }

    @Test fun badCallbacksAreRefused() {
        assertNull(OAuthHandoff.returnUrl(Uri.parse("taskeni://auth-callback?path=%2Fsignin"), config))
        assertNull(OAuthHandoff.returnUrl(Uri.parse("taskeni://auth-callback?code=a%3Cb"), config))
        assertNull(OAuthHandoff.returnUrl(Uri.parse("other://auth-callback?code=abc"), config))
    }

    @Test fun pathsStayOnTheAppsOrigin() {
        assertEquals("https://app.taskeni.app/signin?code=abc", OAuthHandoff.returnUrl(Uri.parse("taskeni://auth-callback?path=%2F%2Fevil.com&code=abc"), config))
        assertEquals("https://app.taskeni.app/signin?code=abc", OAuthHandoff.returnUrl(Uri.parse("taskeni://auth-callback?code=abc"), config))
    }

    @Test fun strictEncodingKeepsOneParameter() {
        assertEquals("a%2Fb%3Fc%3Dd%26e%2D1", OAuthHandoff.strictEncode("a/b?c=d&e-1"))
    }
}

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
class LaunchCommandTest {
    private fun internal(action: String) = Intent(action).setComponent(ComponentName("app.taskeni.android", LaunchCommand.INTERNAL))
    private fun public(action: String) = Intent(action).setComponent(ComponentName("app.taskeni.android", "app.taskeni.shell.MainActivity"))

    @Test fun navigateKeepsPathsSafe() {
        assertEquals(LaunchCommand.Navigate("/inbox"), LaunchCommand.from(public(LaunchCommand.ACTION_NAVIGATE).putExtra("path", "/inbox"), config))
        assertEquals(LaunchCommand.Navigate("/"), LaunchCommand.from(public(LaunchCommand.ACTION_NAVIGATE).putExtra("path", "//evil.com"), config))
    }

    @Test fun onlyTheAppsOwnSurfacesStopTheTimer() {
        assertNull(LaunchCommand.from(public(LaunchCommand.ACTION_STOP_TIMER).putExtra("taskKey", "TSK-1"), config))
        assertEquals(LaunchCommand.StopTimer("TSK-1"), LaunchCommand.from(internal(LaunchCommand.ACTION_STOP_TIMER).putExtra("taskKey", "TSK-1"), config))
    }

    @Test fun linksAndSchemes() {
        fun view(s: String) = LaunchCommand.from(Intent(Intent.ACTION_VIEW, Uri.parse(s)), config)
        assertEquals(LaunchCommand.Navigate("/b/abc/t/def?x=1"), view("https://app.taskeni.app/b/abc/t/def?x=1"))
        assertEquals(LaunchCommand.NewTask, view("taskeni://add"))
        assertEquals(LaunchCommand.Navigate("/my"), view("taskeni://open?path=%2Fmy"))
        assertEquals(LaunchCommand.OAuthReturn("https://app.taskeni.app/signin?code=abc"), view("taskeni://auth-callback?path=%2Fsignin&code=abc"))
        assertEquals(LaunchCommand.OAuthFailed, view("taskeni://auth-callback?path=%2Fsignin"))
        assertNull(view("https://example.com/"))
        assertNull(LaunchCommand.from(Intent(Intent.ACTION_MAIN), config))
    }

    @Test fun pushTapsOpenTheirPage() {
        assertEquals(LaunchCommand.Navigate("/b/b1/t/t2"), LaunchCommand.from(Intent(Intent.ACTION_MAIN).putExtra("url", "/b/b1/t/t2"), config))
        assertEquals(LaunchCommand.Navigate("/inbox"), LaunchCommand.from(Intent(Intent.ACTION_MAIN).putExtra("url", "https://evil.com/x"), config))
        assertEquals("/b/x?y=1", LaunchCommand.pushPath("https://app.taskeni.app/b/x?y=1"))
        assertEquals("/", LaunchCommand.pushPath("//evil.com"))
        assertNull(LaunchCommand.pushPath(""))
    }
}

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
class BridgeTest {
    @Test fun linkNeedsATokenAndASafeApiBase() {
        val ok = Bridge.parse("""{"type":"link","token":"tk_1","apiBase":"https://x.convex.site/","workspaceId":"w1","workspaceName":"Acme","userName":"Ada"}""")
        assertEquals(BridgeMessage.Link("tk_1", "https://x.convex.site", "w1", "Acme", "Ada"), ok)
        assertNull(Bridge.parse("""{"type":"link","token":"tk_1","apiBase":"http://evil.com"}"""))
        assertNull(Bridge.parse("""{"type":"link","apiBase":"https://x.convex.site"}"""))
        assertEquals("http://10.0.2.2:3211", (Bridge.parse("""{"type":"link","token":"t","apiBase":"http://10.0.2.2:3211"}""") as BridgeMessage.Link).apiBase)
    }

    @Test fun timerBadgeBoards() {
        assertEquals(BridgeMessage.TimerStarted("TSK-2", "Write", "Marketing", 1764000000000), Bridge.parse("""{"type":"timer","state":"started","taskKey":"TSK-2","taskTitle":"Write","boardName":"Marketing","startedAt":1764000000000}"""))
        assertEquals(BridgeMessage.TimerStopped("TSK-2"), Bridge.parse("""{"type":"timer","state":"stopped","taskKey":"TSK-2"}"""))
        assertEquals(BridgeMessage.TimerStopped(null), Bridge.parse("""{"type":"timer","state":"stopped"}"""))
        assertEquals(BridgeMessage.Badge(9999), Bridge.parse("""{"type":"badge","count":123456}"""))
        assertEquals(BridgeMessage.Badge(0), Bridge.parse("""{"type":"badge","count":-3}"""))
        val boards = Bridge.parse("""{"type":"boards","workspaceId":"w","boards":[{"id":"b1","name":"Web","color":"#ff0000","section":"Starred"},{"name":"no id"}]}""") as BridgeMessage.Boards
        assertEquals(listOf(BridgeMessage.BoardRef("b1", "Web", "#ff0000", "Starred")), boards.boards)
    }

    @Test fun malformedAndUnknownMessagesAreDropped() {
        assertNull(Bridge.parse("not json"))
        assertNull(Bridge.parse("[1,2]"))
        assertNull(Bridge.parse("""{"type":"evalThis","code":"x"}"""))
        assertNull(Bridge.parse("""{"type":"timer","state":"started","taskKey":"T"}"""))
        assertEquals(BridgeMessage.Unlinked, Bridge.parse("""{"type":"unlinked"}"""))
        assertEquals(BridgeMessage.Overlay(true), Bridge.parse("""{"type":"androidOverlay","open":true}"""))
        assertNull(Bridge.parse("""{"type":"androidOverlay"}"""))
    }

    @Test fun startScriptDescribesThisShell() {
        val js = Bridge.documentStartScript(Bridge.Identity("1.3.07", "dev-1", "Pixel \"9\"", null))
        val json = js.substringAfter("var n = ").substringBefore(";\n")
        val n = kotlinx.serialization.json.Json.parseToJsonElement(json).jsonObject
        assertEquals("android", n["platform"]!!.jsonPrimitive.content)
        assertEquals("Pixel \"9\"", n["deviceName"]!!.jsonPrimitive.content)
        assertEquals("null", n["linkedWorkspaceId"].toString())
        assertTrue(n["features"]!!.jsonArray.any { it.jsonPrimitive.content == "oauth" })
        assertTrue(js.contains("--taskeni-safe-top"))
    }

    @Test fun eventsReportWhetherTheyWereHandled() {
        val js = Bridge.eventScript(Bridge.navigateEvent("//evil"))
        assertTrue(js.contains("\"path\":\"/\""))
        assertTrue(js.contains("CustomEvent('taskeni-native'"))
        assertTrue(js.endsWith("return d.handled===true;})()"))
    }
}

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
class DownloadsTest {
    @Test fun dataUrls() {
        val (mime, bytes) = Downloads.decodeDataUrl("data:text/csv;base64,YSxiCjEsMg==")!!
        assertEquals("text/csv", mime)
        assertEquals("a,b\n1,2", String(bytes))
        assertEquals("hi there", String(Downloads.decodeDataUrl("data:text/plain,hi%20there")!!.second))
        assertNull(Downloads.decodeDataUrl("https://x"))
    }

    @Test fun fileNamesCantEscapeDownloads() {
        assertEquals("_.._etc_passwd", Downloads.sanitize("/../etc/passwd"))
        assertEquals("report.csv", Downloads.sanitize("  report.csv "))
        assertFalse(Downloads.sanitize(".hidden").startsWith("."))
    }
}

class SharedTextTest {
    @Test fun titleAndBody() {
        assertEquals(SharedText("Read this", "Read this\nhttps://x.y"), SharedText.of("", "Read this\nhttps://x.y"))
        assertEquals(SharedText("An article", "https://x.y/a"), SharedText.of("An article", "https://x.y/a"))
        assertEquals(SharedText("Just one line", null), SharedText.of("", "Just one line"))
        assertNull(SharedText.of("", ""))
    }
}

class WidgetAndShortcutTest {
    private fun t(id: String, time: String? = null, done: Boolean = false) = TaskeniApi.TaskSummary(id = id, key = "T-$id", title = "Task $id", board = "B", boardId = "b", dueTime = time, done = done)

    @Test fun overdueFirstThenTodayByTime() {
        val home = TaskeniApi.Home(
            today = "2026-11-24", counts = TaskeniApi.Counts(overdue = 1, today = 3),
            overdue = listOf(t("o")), dueToday = listOf(t("late", "17:00"), t("none"), t("early", "09:00"), t("done", done = true)),
        )
        val s = WidgetData.snapshotFrom(home, now = 1)
        assertEquals(listOf("o", "early", "late", "none"), s.tasks.map { it.id })
        assertTrue(s.tasks.first().overdue)
        assertEquals(2, WidgetData.snapshotFrom(home, now = 1, limit = 2).tasks.size)
    }

    @Test fun boardShortcutsPreferStarred() {
        val boards = listOf(
            TaskeniApi.BoardEntry("a", "A"), TaskeniApi.BoardEntry("b", "B", starred = true),
            TaskeniApi.BoardEntry("c", "C"), TaskeniApi.BoardEntry("d", "D", starred = true),
        )
        assertEquals(listOf("b", "d"), ShortcutsPublisher.pick(boards).map { it.id })
        assertEquals(listOf("a", "c", "e"), ShortcutsPublisher.pick(listOf("a", "c", "e", "f").map { TaskeniApi.BoardEntry(it, it) }).map { it.id })
    }
}


class UpdateCheckTest {
    private val feed = """{"displayVersion":"1.4.08","versionCode":720,"commit":"abc","apk":{"url":"https://99hjnor5vkdn6n82.public.blob.vercel-storage.com/android/b720/Taskeni-1.4.08.apk","size":4300000,"sha256":"ab"},"minimumAndroid":"12"}"""

    @Test fun offersOnlyNewerBuildsFromTheDownloadStore() {
        val f = UpdateCheck.parse(feed)
        assertEquals("1.4.08", f.displayVersion)
        assertEquals(f.apk, UpdateCheck.newer(f, 710))
        assertNull(UpdateCheck.newer(f, 720))
        assertNull(UpdateCheck.newer(f.copy(apk = f.apk.copy(url = "https://evil.example/x.apk")), 710))
    }
}
