package app.taskeni.android.feature.settings

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import androidx.activity.compose.LocalActivity
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import app.taskeni.android.designsystem.TaskeniConfirmDialog
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat

/** What "Turn on notifications" does next. */
internal enum class NotifyStep {
    /** Android's notification settings: before Android 13 (no runtime permission), or granted but switched off there. */
    OpenSettings,
    /** Explain first: the person said no once already. */
    Rationale,
    /** Ask Android for POST_NOTIFICATIONS. */
    Request,
}

/** The runtime-permission flow's decision, checked fresh each time (never cached). */
internal fun notifyStep(sdk: Int, granted: Boolean, showRationale: Boolean): NotifyStep = when {
    sdk < Build.VERSION_CODES.TIRAMISU || granted -> NotifyStep.OpenSettings
    showRationale -> NotifyStep.Rationale
    else -> NotifyStep.Request
}

/**
 * After a refusal, whether Android would no longer ask ("Don't allow" twice, or "don't ask again"):
 * then the only way is the app's notification settings.
 */
internal fun deniedForGood(showRationaleNow: Boolean): Boolean = !showRationaleNow

/**
 * "Turn on notifications" in Settings › Notifications: asks for POST_NOTIFICATIONS in context, explains
 * first when the person has said no before, and sends them to Android's settings when Android won't
 * ask again (or notifications are off there). Returns the action for the row.
 */
@Composable
internal fun rememberTurnOnNotifications(): () -> Unit {
    val context = LocalContext.current
    val activity = LocalActivity.current
    var explaining by rememberSaveable { mutableStateOf(false) }
    val permission = Manifest.permission.POST_NOTIFICATIONS
    fun showRationale() = activity != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
        ActivityCompat.shouldShowRequestPermissionRationale(activity, permission)

    val launcher = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        // Granted: the Notifications row updates when the app resumes. Refused for good: settings.
        if (!granted && deniedForGood(showRationale())) openNotificationSettings(context)
    }

    if (explaining) {
        NotificationRationaleDialog(onContinue = { explaining = false; launcher.launch(permission) }, onDismiss = { explaining = false })
    }

    return remember(context, activity, launcher) {
        {
            val granted = ContextCompat.checkSelfPermission(context, permission) == PackageManager.PERMISSION_GRANTED
            when (notifyStep(Build.VERSION.SDK_INT, granted, showRationale())) {
                NotifyStep.OpenSettings -> openNotificationSettings(context)
                NotifyStep.Rationale -> explaining = true
                NotifyStep.Request -> launcher.launch(permission)
            }
        }
    }
}

/** Why Taskeni asks for notifications, shown before asking again after a refusal. */
@Composable
internal fun NotificationRationaleDialog(onContinue: () -> Unit, onDismiss: () -> Unit) {
    TaskeniConfirmDialog(
        title = "Turn on notifications?",
        message = "Taskeni tells you when you're assigned a task, mentioned or reminded. You choose which below, and can turn them off any time.",
        confirm = "Continue",
        dismiss = "Not now",
        icon = "bell",
        onConfirm = onContinue,
        onDismiss = onDismiss,
    )
}
