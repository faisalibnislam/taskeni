package app.taskeni.shell

import android.app.Application
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.ProcessLifecycleOwner
import androidx.webkit.ProcessGlobalConfig
import androidx.webkit.WebViewFeature
import app.taskeni.shell.push.Push
import app.taskeni.shell.widget.WidgetData
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

class ShellApp : Application() {
    val config: ShellConfig by lazy { ShellConfig(BuildConfig.APP_URL) }

    /** Work that reads the Keystore-sealed token or the network stays off the main thread. */
    private val io = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    override fun onCreate() {
        super.onCreate()
        // Let WebView do less of its first start on the main thread (before any WebView is created).
        if (WebViewFeature.isStartupFeatureSupported(this, WebViewFeature.STARTUP_FEATURE_SET_UI_THREAD_STARTUP_MODE_V2)) {
            runCatching {
                ProcessGlobalConfig.apply(ProcessGlobalConfig().setUiThreadStartupModeV2(this, ProcessGlobalConfig.UI_THREAD_STARTUP_MODE_ASYNC_SHORT_TASKS))
            }
        }
        ShellNotifications.createChannels(this)
        // The APK from taskeni.app/download checks for a newer one (Play installs update themselves).
        UpdateCheck.checkSoon(this)
        Push.init(this)
        val store = DeviceStore(this)
        io.launch {
            if (store.link != null) {
                WidgetData.schedulePeriodic(this@ShellApp)
                Push.register(this@ShellApp, store)
            }
        }
        // The unread count shows on the launcher icon only while the app is in the background.
        ProcessLifecycleOwner.get().lifecycle.addObserver(object : DefaultLifecycleObserver {
            override fun onStart(owner: LifecycleOwner) = ShellNotifications.clearUnread(this@ShellApp)
            override fun onStop(owner: LifecycleOwner) {
                io.launch { if (store.link != null) ShellNotifications.showUnread(this@ShellApp, store.badge) }
            }
        })
    }
}
