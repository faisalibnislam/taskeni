package app.taskeni.shell

import android.app.Application
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.ProcessLifecycleOwner
import app.taskeni.shell.push.Push
import app.taskeni.shell.widget.WidgetData

class ShellApp : Application() {
    val config: ShellConfig by lazy { ShellConfig(BuildConfig.APP_URL) }

    override fun onCreate() {
        super.onCreate()
        ShellNotifications.createChannels(this)
        Push.init(this)
        val store = DeviceStore(this)
        if (store.link != null) {
            WidgetData.schedulePeriodic(this)
            Push.register(this, store)
        }
        // The unread count shows on the launcher icon only while the app is in the background.
        ProcessLifecycleOwner.get().lifecycle.addObserver(object : DefaultLifecycleObserver {
            override fun onStart(owner: LifecycleOwner) = ShellNotifications.clearUnread(this@ShellApp)
            override fun onStop(owner: LifecycleOwner) {
                if (store.link != null) ShellNotifications.showUnread(this@ShellApp, store.badge)
            }
        })
    }
}
