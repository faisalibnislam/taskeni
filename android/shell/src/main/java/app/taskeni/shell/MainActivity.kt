package app.taskeni.shell

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.view.ViewGroup
import android.webkit.ValueCallback
import android.webkit.WebChromeClient
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.OnBackPressedCallback
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.browser.customtabs.CustomTabColorSchemeParams
import androidx.browser.customtabs.CustomTabsIntent
import androidx.compose.foundation.background
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.displayCutout
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.systemBars
import androidx.compose.foundation.layout.union
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.splashscreen.SplashScreen.Companion.installSplashScreen
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.lifecycleScope
import androidx.lifecycle.repeatOnLifecycle
import androidx.window.layout.FoldingFeature
import androidx.window.layout.WindowInfoTracker
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewStartUpConfig
import androidx.webkit.WebViewStartUpResult
import java.util.concurrent.Executors
import kotlinx.coroutines.Dispatchers
import app.taskeni.shell.push.Push
import app.taskeni.shell.widget.WidgetData
import app.taskeni.shell.widget.WidgetSnapshot
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import kotlin.math.roundToInt

/**
 * The shell's only screen: the web app, edge to edge. Recreated on rotation, folding, resizing and
 * theme changes like any activity (no `configChanges`), it re-attaches the same [ShellWebView], so
 * nothing on the page is lost. Everything the page can't do itself happens here: sign-in in a Custom
 * Tab, other sites in Custom Tabs, files, downloads, back, insets, the fold, and the bridge.
 */
class MainActivity : ComponentActivity(), ShellWebView.Host {
    private val config by lazy { (application as ShellApp).config }
    private val store by lazy { DeviceStore(this) }
    private lateinit var shell: ShellWebView
    /** The web view exists (WebView starts in the background on a cold start; see [startWebView]). */
    private var ready by mutableStateOf(false)

    private var loading by mutableStateOf(true)
    private var failed by mutableStateOf(false)
    /** The page draws under the system bars itself (WebView reports `env(safe-area-inset-*)`). */
    private var nativeSafeArea by mutableStateOf<Boolean?>(null)
    private var insetsDp = SafeArea.ZERO
    private var firstPageDone = false
    private val startedAt = SystemClock.elapsedRealtime()
    private var fileCallback: ValueCallback<Array<Uri>>? = null

    private val back = object : OnBackPressedCallback(false) {
        override fun handleOnBackPressed() {
            when {
                !ready -> { isEnabled = false; onBackPressedDispatcher.onBackPressed() }
                overlayOpen -> shell.webView.evaluateJavascript(Bridge.ESCAPE_SCRIPT, null)
                shell.webView.canGoBack() -> shell.webView.goBack()
                else -> { isEnabled = false; onBackPressedDispatcher.onBackPressed() }
            }
        }
    }

    private val fileLauncher = registerForActivityResult(ActivityResultContracts.StartActivityForResult()) { result ->
        val cb = fileCallback ?: return@registerForActivityResult
        fileCallback = null
        val data = result.data
        val uris = if (result.resultCode != RESULT_OK || data == null) null else {
            val clip = data.clipData
            if (clip != null) Array(clip.itemCount) { clip.getItemAt(it).uri } else data.data?.let { arrayOf(it) }
        }
        cb.onReceiveValue(uris)
    }

    private val notificationPermission = registerForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        if (granted) store.timer?.let { ShellNotifications.showTimer(this, it) }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        val splash = installSplashScreen()
        splash.setKeepOnScreenCondition { !firstPageDone && SystemClock.elapsedRealtime() - startedAt < 2500 }
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)

        onBackPressedDispatcher.addCallback(this, back)
        val command = if (savedInstanceState == null) LaunchCommand.from(intent, config) else null
        val restored = savedInstanceState?.getString(STATE_URL)?.takeIf { config.isAppOrigin(Uri.parse(it)) }
        setContent { ShellScreen() }
        startWebView { attachWebView(command, restored) }
        watchFold()
    }

    /**
     * WebView's first start (loading Chromium) is slow, and on the main thread it can freeze a busy
     * device for seconds. On a cold start it runs on a background thread while the splash screen
     * shows; the view itself is then created on the main thread.
     */
    @OptIn(WebViewCompat.ExperimentalAsyncStartUp::class)
    private fun startWebView(then: () -> Unit) {
        if (ShellWebView.isLive || webViewStarted) return then()
        val done = { runOnUiThread { webViewStarted = true; if (!isDestroyed) then() } }
        try {
            WebViewCompat.startUpWebView(
                applicationContext,
                WebViewStartUpConfig.Builder(Executors.newSingleThreadExecutor()).build(),
                object : WebViewCompat.WebViewStartUpCallback {
                    override fun onSuccess(result: WebViewStartUpResult) { done() }
                },
            )
        } catch (_: Throwable) {
            done()
        }
    }

    private fun attachWebView(command: LaunchCommand?, restored: String?) {
        val (s, fresh) = ShellWebView.obtain(this, config, "TaskeniAndroid/${BuildConfig.VERSION_NAME}")
        shell = s
        shell.attach(this)
        shell.host = this
        installStartScript()
        ready = true
        if (fresh) {
            shell.webView.loadUrl(initialUrl(command) ?: restored ?: config.appUrl("/"))
            if (command is LaunchCommand.NewTask || command is LaunchCommand.StopTimer) pendingAfterLoad = command
        } else {
            firstPageDone = true
            loading = false
            updateBack()
            command?.let { run(it) }
        }
        pendingIntents.forEach { run(it) }
        pendingIntents.clear()
    }

    private val pendingIntents = mutableListOf<LaunchCommand>()

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val command = LaunchCommand.from(intent, config) ?: return
        if (ready) run(command) else pendingIntents += command
    }

    override fun onResume() {
        super.onResume()
        updateBack()
        // The token is sealed with a Keystore key: open it off the main thread.
        lifecycleScope.launch(Dispatchers.IO) { if (store.link != null) WidgetData.refreshSoon(this@MainActivity) }
    }

    override fun onPause() {
        super.onPause()
        if (ready) android.webkit.CookieManager.getInstance().flush()
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        if (ready) shell.webView.url?.let { outState.putString(STATE_URL, it) }
    }

    override fun onDestroy() {
        fileCallback?.onReceiveValue(null)
        fileCallback = null
        if (ready) {
            if (isChangingConfigurations) shell.detach(applicationContext) else if (isFinishing) ShellWebView.release()
        }
        super.onDestroy()
    }

    // ── UI ──

    @Composable
    private fun ShellScreen() {
        val dark = isSystemInDarkTheme()
        val page = if (dark) Color(0xFF121514) else Color(0xFFEEF0EE)
        val density = LocalDensity.current
        val dir = LocalLayoutDirection.current
        val bars = WindowInsets.systemBars.union(WindowInsets.displayCutout)
        val ime = WindowInsets.ime
        val top = bars.getTop(density); val bottom = bars.getBottom(density)
        val left = bars.getLeft(density, dir); val right = bars.getRight(density, dir)
        val imeBottom = ime.getBottom(density)
        // Full-bleed until the probe has run (the splash covers that first moment): WebView only reports
        // env(safe-area-inset-*) for bars it actually lies under.
        val native = nativeSafeArea != false

        // What the page itself must keep clear of (CSS px). With padding, nothing: the view is inset.
        val forPage = if (native) SafeArea(
            (top / density.density).roundToInt(), (right / density.density).roundToInt(),
            (if (imeBottom > 0) 0 else bottom / density.density).toInt(), (left / density.density).roundToInt(),
        ) else SafeArea.ZERO
        LaunchedEffect(forPage, ready) {
            insetsDp = forPage
            if (ready) shell.updateSafeArea(forPage)
        }

        val pad = with(density) {
            if (native) androidx.compose.foundation.layout.PaddingValues(bottom = imeBottom.toDp())
            else androidx.compose.foundation.layout.PaddingValues(
                start = (if (dir == LayoutDirection.Ltr) left else right).toDp(),
                top = top.toDp(),
                end = (if (dir == LayoutDirection.Ltr) right else left).toDp(),
                bottom = maxOf(bottom, imeBottom).toDp(),
            )
        }

        Box(Modifier.fillMaxSize().background(page)) {
            if (ready) AndroidView(
                factory = {
                    shell.webView.also {
                        (it.parent as? ViewGroup)?.removeView(it)
                        it.layoutParams = ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT)
                    }
                },
                modifier = Modifier.fillMaxSize().padding(pad),
            )
            if (loading && firstPageDone) {
                LinearProgressIndicator(Modifier.align(Alignment.TopCenter).padding(top = with(density) { top.toDp() }).widthIn(max = 4000.dp))
            }
            if (failed) Offline(page, if (dark) Color(0xFFEEF2EF) else Color(0xFF1E2120))
        }
    }

    @Composable
    private fun Offline(bg: Color, ink: Color) {
        Box(Modifier.fillMaxSize().background(bg), contentAlignment = Alignment.Center) {
            Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp), modifier = Modifier.padding(32.dp).widthIn(max = 420.dp)) {
                Text("Taskeni can't connect", color = ink, fontSize = 20.sp)
                Text("Check the connection and try again. Once Taskeni has opened online, it also works offline.", color = ink.copy(alpha = 0.72f), fontSize = 15.sp, textAlign = TextAlign.Center)
                Button(onClick = { failed = false; shell.webView.reload() }, colors = ButtonDefaults.buttonColors(containerColor = ink, contentColor = bg)) { Text("Try again") }
            }
        }
    }

    // ── The page's requests (ShellWebView.Host) ──

    override fun onLink(action: LinkAction) {
        when (action) {
            is LinkAction.OAuth -> openTab(action.startUrl)
            is LinkAction.External -> openTab(action.uri)
            is LinkAction.System -> try { startActivity(Intent(Intent.ACTION_VIEW, action.uri)) } catch (_: ActivityNotFoundException) { toast("No app can open this link") }
            LinkAction.Retry -> shell.webView.reload()
            LinkAction.Load, LinkAction.Block -> Unit
        }
    }

    override fun onBridge(message: BridgeMessage) {
        when (message) {
            is BridgeMessage.Link -> {
                val first = store.link == null
                store.link = DeviceStore.Link(message.token, message.apiBase, message.workspaceId, message.workspaceName, message.userName)
                installStartScript()
                WidgetData.refreshSoon(this)
                WidgetData.schedulePeriodic(this)
                Push.register(this)
                if (first) askForNotifications()
            }
            BridgeMessage.Unlinked -> signedOut()
            is BridgeMessage.TimerStarted -> {
                val t = DeviceStore.Timer(message.taskKey, message.taskTitle, message.boardName, message.startedAt)
                store.timer = t
                ShellNotifications.showTimer(this, t)
                redrawWidgets()
            }
            is BridgeMessage.TimerStopped -> {
                val running = store.timer
                if (message.taskKey == null || running == null || running.taskKey == message.taskKey) {
                    store.timer = null
                    ShellNotifications.clearTimer(this)
                    redrawWidgets()
                }
            }
            is BridgeMessage.Badge -> store.badge = message.count
            is BridgeMessage.Boards -> {
                val starred = message.boards.filter { it.section == "Starred" }.ifEmpty { message.boards }
                ShortcutsPublisher.publish(this, starred.distinctBy { it.id }.take(ShortcutsPublisher.MAX_BOARDS).map { ShortcutsPublisher.Board(it.id, it.name) })
            }
            is BridgeMessage.Shell -> Unit
            is BridgeMessage.Overlay -> { overlayOpen = message.open; updateBack() }
            is BridgeMessage.Download -> lifecycleScope.launch {
                val name = Downloads.saveDataUrl(this@MainActivity, message.dataUrl, message.name, message.mime)
                toast(if (name != null) "Saved $name to Downloads" else "Couldn't save the file")
            }
        }
    }

    override fun onFileChooser(callback: ValueCallback<Array<Uri>>, params: WebChromeClient.FileChooserParams): Boolean {
        fileCallback?.onReceiveValue(null)
        fileCallback = callback
        val intent = params.createIntent().apply {
            if (params.mode == WebChromeClient.FileChooserParams.MODE_OPEN_MULTIPLE) putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
        }
        return try {
            fileLauncher.launch(intent); true
        } catch (_: ActivityNotFoundException) {
            fileCallback = null; callback.onReceiveValue(null); toast("No app can pick files"); true
        }
    }

    override fun onDownload(url: String, userAgent: String, contentDisposition: String?, mimeType: String?) {
        when {
            url.startsWith("blob:") -> shell.webView.evaluateJavascript(
                "window.__taskeniAndroidDownload && window.__taskeniAndroidDownload(${JsonPrimitive(url)}, ${JsonPrimitive(Downloads.fileName(url, contentDisposition, mimeType))})", null,
            )
            url.startsWith("data:") -> lifecycleScope.launch {
                val name = Downloads.saveDataUrl(this@MainActivity, url, Downloads.fileName(url, contentDisposition, mimeType), mimeType.orEmpty())
                toast(if (name != null) "Saved $name to Downloads" else "Couldn't save the file")
            }
            url.startsWith("https://") || url.startsWith("http://") -> runCatching {
                toast("Downloading ${Downloads.enqueue(this, url, userAgent, contentDisposition, mimeType)}")
            }.onFailure { toast("Couldn't download the file") }
        }
    }

    override fun onPageState(loading: Boolean, failed: Boolean) {
        this.loading = loading
        if (loading) { overlayOpen = false; updateBack() }
        if (failed) { this.failed = true; firstPageDone = true }
        if (!loading && !failed) {
            this.failed = false
            if (!firstPageDone) firstPageDone = true
            detectSafeArea()
            pendingAfterLoad?.let { pendingAfterLoad = null; dispatchWithRetry(eventFor(it)) }
        }
    }

    /** An open dialog or sheet in the page (Back sends Escape to close it). */
    private var overlayOpen = false

    /** Back is ours while the page has somewhere to go back to; otherwise the system's (predictive exit). */
    private fun updateBack() {
        back.isEnabled = ready && (overlayOpen || shell.webView.canGoBack())
    }

    override fun onHistoryChanged() {
        updateBack()
    }

    override fun onRendererGone() {
        // The view is gone; a new activity instance makes a new one and loads the app again.
        recreate()
    }

    // ── Helpers ──

    private var pendingAfterLoad: LaunchCommand? = null

    private fun initialUrl(command: LaunchCommand?): String? = when (command) {
        is LaunchCommand.Navigate -> config.appUrl(command.path)
        is LaunchCommand.OAuthReturn -> command.url
        else -> null
    }

    private fun run(command: LaunchCommand) {
        when (command) {
            is LaunchCommand.Navigate -> shell.dispatch(Bridge.navigateEvent(command.path)) { handled ->
                if (!handled) shell.webView.loadUrl(config.appUrl(command.path))
            }
            is LaunchCommand.OAuthReturn -> shell.webView.loadUrl(command.url)
            LaunchCommand.OAuthFailed -> toast("Sign-in didn't finish. Try again.")
            LaunchCommand.NewTask, is LaunchCommand.StopTimer -> dispatchWithRetry(eventFor(command))
        }
    }

    private fun eventFor(command: LaunchCommand): JsonObject = when (command) {
        is LaunchCommand.StopTimer -> Bridge.stopTimerEvent(command.taskKey)
        is LaunchCommand.Navigate -> Bridge.navigateEvent(command.path)
        else -> Bridge.simpleEvent("newTask")
    }

    /** The web app may still be starting: try a few times until a listener handles the event. */
    private fun dispatchWithRetry(detail: JsonObject, attempt: Int = 0) {
        shell.dispatch(detail) { handled ->
            if (!handled && attempt < 8 && detail["type"].toString() != "\"stopTimer\"") {
                lifecycleScope.launch { delay(500); dispatchWithRetry(detail, attempt + 1) }
            }
        }
    }

    private fun installStartScript() {
        shell.installStartScript(Bridge.Identity(BuildConfig.VERSION_NAME, store.deviceId, store.deviceName, store.linkedWorkspaceId), insetsDp)
    }

    private fun signedOut() {
        store.link = null
        installStartScript()
        WidgetData.cancelAll(this)
        WidgetData.write(this, WidgetSnapshot(signedIn = false))
        redrawWidgets()
        ShortcutsPublisher.clear(this)
        Push.unregister()
        ShellNotifications.clearTimer(this)
        ShellNotifications.clearUnread(this)
    }

    private fun redrawWidgets() {
        lifecycleScope.launch { WidgetData.redraw(this@MainActivity) }
    }

    private fun askForNotifications() {
        if (Build.VERSION.SDK_INT < 33 || ShellNotifications.canPost(this) || store.askedNotifications) return
        store.askedNotifications = true
        notificationPermission.launch(Manifest.permission.POST_NOTIFICATIONS)
    }

    /** Does this WebView give the page `env(safe-area-inset-*)`? If not, inset the view instead. */
    private fun detectSafeArea() {
        if (nativeSafeArea != null || shell.webView.url?.let { config.isAppOrigin(Uri.parse(it)) } != true) return
        shell.webView.evaluateJavascript(SAFE_AREA_PROBE) { result ->
            val reported = result?.trim('"')?.toDoubleOrNull() ?: return@evaluateJavascript
            val statusBarDp = window.decorView.rootWindowInsets
                ?.getInsets(android.view.WindowInsets.Type.statusBars())?.top?.div(resources.displayMetrics.density) ?: 0f
            nativeSafeArea = statusBarDp > 0 && reported >= statusBarDp * 0.5
        }
    }

    private fun openTab(uri: Uri) {
        val dark = (resources.configuration.uiMode and android.content.res.Configuration.UI_MODE_NIGHT_MASK) == android.content.res.Configuration.UI_MODE_NIGHT_YES
        val bar = CustomTabColorSchemeParams.Builder().setToolbarColor(if (dark) 0xFF121514.toInt() else 0xFFEEF0EE.toInt()).build()
        val tab = CustomTabsIntent.Builder()
            .setShowTitle(true)
            .setDefaultColorSchemeParams(bar)
            .setShareState(CustomTabsIntent.SHARE_STATE_ON)
            .build()
        try { tab.launchUrl(this, uri) } catch (_: ActivityNotFoundException) { toast("Install a browser to open this link") }
    }

    /** Foldables: where the hinge is, for the page (`--taskeni-fold-*` and a `fold` event). */
    private fun watchFold() {
        lifecycleScope.launch {
            repeatOnLifecycle(Lifecycle.State.STARTED) {
                WindowInfoTracker.getOrCreate(this@MainActivity).windowLayoutInfo(this@MainActivity).collect { info ->
                    val fold = info.displayFeatures.filterIsInstance<FoldingFeature>().firstOrNull { it.isSeparating }
                    if (ready) shell.dispatch(foldEvent(fold))
                }
            }
        }
    }

    private fun foldEvent(fold: FoldingFeature?): JsonObject = buildJsonObject {
        put("type", "fold")
        if (fold == null) { put("separating", false); return@buildJsonObject }
        val d = resources.displayMetrics.density
        val loc = IntArray(2).also { shell.webView.getLocationInWindow(it) }
        put("separating", true)
        put("orientation", if (fold.orientation == FoldingFeature.Orientation.VERTICAL) "vertical" else "horizontal")
        put("left", ((fold.bounds.left - loc[0]) / d).roundToInt())
        put("top", ((fold.bounds.top - loc[1]) / d).roundToInt())
        put("width", (fold.bounds.width() / d).roundToInt())
        put("height", (fold.bounds.height() / d).roundToInt())
    }

    private fun toast(text: String) = Toast.makeText(this, text, Toast.LENGTH_SHORT).show()

    companion object {
        /** WebView has started in this process (startUpWebView is needed only once). */
        @Volatile private var webViewStarted = false
        private const val STATE_URL = "url"
        private const val SAFE_AREA_PROBE =
            "(function(){var d=document.createElement('div');d.style.cssText='position:fixed;top:0;left:0;width:1px;height:env(safe-area-inset-top,0px);visibility:hidden;pointer-events:none';" +
                "var p=document.body||document.documentElement;if(!p)return null;p.appendChild(d);var h=d.getBoundingClientRect().height;d.remove();return h;})()"
    }
}
