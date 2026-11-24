package app.taskeni.shell

import android.annotation.SuppressLint
import android.content.Context
import android.content.MutableContextWrapper
import android.graphics.Bitmap
import android.net.Uri
import android.os.Message
import android.view.ViewGroup
import android.webkit.CookieManager
import android.webkit.RenderProcessGoneDetail
import android.webkit.ValueCallback
import android.webkit.WebChromeClient
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.webkit.JavaScriptReplyProxy
import androidx.webkit.ScriptHandler
import androidx.webkit.WebMessageCompat
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature
import kotlinx.serialization.json.JsonObject

/**
 * The one web view, kept across configuration changes (rotation, folding, resizing, dark mode): it
 * lives in a [MutableContextWrapper] that points at the current activity while one is shown and at
 * the application in between, so the page, its scroll and any half-typed text survive. The activity
 * is never told to skip recreation (no `configChanges`); it re-attaches this view instead.
 */
class ShellWebView private constructor(
    val webView: WebView,
    private val wrapper: MutableContextWrapper,
) {
    /** What the activity does with the page's requests. */
    interface Host {
        fun onLink(action: LinkAction)
        fun onBridge(message: BridgeMessage)
        fun onFileChooser(callback: ValueCallback<Array<Uri>>, params: WebChromeClient.FileChooserParams): Boolean
        fun onDownload(url: String, userAgent: String, contentDisposition: String?, mimeType: String?)
        fun onPageState(loading: Boolean, failed: Boolean)
        fun onHistoryChanged()
        fun onRendererGone()
    }

    var host: Host? = null
    private var startScript: ScriptHandler? = null
    private lateinit var config: ShellConfig

    /** Points the view at the activity now showing it (or the application between activities). */
    fun attach(context: Context) {
        (webView.parent as? ViewGroup)?.removeView(webView)
        wrapper.baseContext = context
    }

    fun detach(appContext: Context) {
        (webView.parent as? ViewGroup)?.removeView(webView)
        wrapper.baseContext = appContext
        host = null
    }

    /** (Re)installs `window.TaskeniNative` for the next document; the current one keeps what it had. */
    fun installStartScript(identity: Bridge.Identity, insets: SafeArea) {
        if (!WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT)) return
        startScript?.remove()
        startScript = WebViewCompat.addDocumentStartJavaScript(webView, Bridge.documentStartScript(identity, insets), setOf(config.appOrigin))
    }

    /** Sends a `taskeni-native` event; [handled] gets whether the web app acted on it. */
    fun dispatch(detail: JsonObject, handled: (Boolean) -> Unit = {}) {
        webView.evaluateJavascript(Bridge.eventScript(detail)) { result -> handled(result == "true") }
    }

    fun updateSafeArea(insets: SafeArea) = webView.evaluateJavascript(Bridge.safeAreaScript(insets), null)

    fun destroy() {
        startScript?.remove()
        (webView.parent as? ViewGroup)?.removeView(webView)
        webView.stopLoading()
        webView.destroy()
    }

    companion object {
        @Volatile private var instance: ShellWebView? = null

        /** The live view, or a new one (first launch, after the renderer died or the app was closed). */
        fun obtain(context: Context, config: ShellConfig, userAgentSuffix: String): Pair<ShellWebView, Boolean> {
            instance?.let { return it to false }
            val wrapper = MutableContextWrapper(context)
            val view = WebView(wrapper)
            val shell = ShellWebView(view, wrapper)
            shell.config = config
            shell.configure(userAgentSuffix)
            instance = shell
            return shell to true
        }

        val isLive: Boolean get() = instance != null

        fun release() {
            instance?.destroy()
            instance = null
        }
    }

    @SuppressLint("SetJavaScriptEnabled")
    private fun configure(userAgentSuffix: String) {
        WebView.setWebContentsDebuggingEnabled(BuildConfig.WEB_DEBUG)
        webView.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true // localStorage, IndexedDB: the web app's offline state and sign-in
            allowFileAccess = false
            allowContentAccess = false
            mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
            setSupportMultipleWindows(true) // target=_blank and window.open go through onCreateWindow
            javaScriptCanOpenWindowsAutomatically = true
            setSupportZoom(false)
            builtInZoomControls = false
            displayZoomControls = false
            safeBrowsingEnabled = true
            userAgentString = "$userAgentString $userAgentSuffix"
            cacheMode = WebSettings.LOAD_DEFAULT
        }
        CookieManager.getInstance().setAcceptCookie(true)
        CookieManager.getInstance().setAcceptThirdPartyCookies(webView, false)
        // MATCH_PARENT, never WRAP_CONTENT (AndroidView's default): with a wrap-content height WebView
        // sizes the page to its content, so `height: 100%` and `100dvh` become 0 and the app collapses.
        webView.layoutParams = ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT)
        webView.isVerticalScrollBarEnabled = false
        webView.overScrollMode = WebView.OVER_SCROLL_NEVER

        if (WebViewFeature.isFeatureSupported(WebViewFeature.WEB_MESSAGE_LISTENER)) {
            WebViewCompat.addWebMessageListener(webView, Bridge.LISTENER, setOf(config.appOrigin)) { _: WebView, message: WebMessageCompat, sourceOrigin: Uri, isMainFrame: Boolean, _: JavaScriptReplyProxy ->
                // Only the app's own top-level pages may talk to the shell.
                if (!isMainFrame || ShellConfig.origin(sourceOrigin) != config.appOrigin) return@addWebMessageListener
                val raw = message.data ?: return@addWebMessageListener
                Bridge.parse(raw)?.let { host?.onBridge(it) }
            }
        }

        webView.webViewClient = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
                if (!request.isForMainFrame) return false
                return when (val action = Links.classify(request.url, config)) {
                    LinkAction.Load -> false
                    else -> { host?.onLink(action); true }
                }
            }

            /** The current main-frame load failed (onPageFinished still follows the error). */
            private var mainFrameFailed = false

            override fun onPageStarted(view: WebView, url: String?, favicon: Bitmap?) {
                mainFrameFailed = false
                host?.onPageState(loading = true, failed = false)
            }

            override fun onPageFinished(view: WebView, url: String?) {
                host?.onPageState(loading = false, failed = mainFrameFailed)
            }

            override fun onReceivedError(view: WebView, request: WebResourceRequest, error: WebResourceError) {
                // A failed main-frame load of the app itself, with nothing cached by the service worker.
                if (request.isForMainFrame && config.isAppOrigin(request.url)) {
                    mainFrameFailed = true
                    host?.onPageState(loading = false, failed = true)
                }
            }

            override fun doUpdateVisitedHistory(view: WebView, url: String?, isReload: Boolean) {
                host?.onHistoryChanged()
            }

            override fun onRenderProcessGone(view: WebView, detail: RenderProcessGoneDetail): Boolean {
                // The renderer crashed or was killed for memory: drop this view and start again.
                if (instance?.webView === view) instance = null
                (view.parent as? ViewGroup)?.removeView(view)
                view.destroy()
                host?.onRendererGone()
                return true
            }
        }

        webView.webChromeClient = object : WebChromeClient() {
            override fun onShowFileChooser(view: WebView, callback: ValueCallback<Array<Uri>>, params: FileChooserParams): Boolean =
                host?.onFileChooser(callback, params) ?: false

            override fun onCreateWindow(view: WebView, isDialog: Boolean, isUserGesture: Boolean, resultMsg: Message): Boolean {
                // A popup: catch its first address, route it like any link, then throw the popup away.
                val popup = WebView(view.context)
                popup.webViewClient = object : WebViewClient() {
                    override fun shouldOverrideUrlLoading(v: WebView, request: WebResourceRequest): Boolean {
                        route(request.url); v.destroy(); return true
                    }
                    override fun onPageStarted(v: WebView, url: String?, favicon: Bitmap?) {
                        if (url != null && url != "about:blank") { route(Uri.parse(url)); v.stopLoading(); v.destroy() }
                    }
                }
                (resultMsg.obj as WebView.WebViewTransport).webView = popup
                resultMsg.sendToTarget()
                return true
            }
        }

        webView.setDownloadListener { url, userAgent, contentDisposition, mimeType, _ ->
            host?.onDownload(url, userAgent, contentDisposition, mimeType)
        }
    }

    private fun route(uri: Uri) {
        when (val action = Links.classify(uri, config)) {
            LinkAction.Load -> webView.loadUrl(uri.toString())
            else -> host?.onLink(action)
        }
    }
}
