package app.taskeni.android.benchmark

import android.content.Intent
import androidx.benchmark.macro.MacrobenchmarkScope
import androidx.test.uiautomator.By
import androidx.test.uiautomator.Direction
import androidx.test.uiautomator.Until

const val PACKAGE = "app.taskeni.android"

/** Starts Taskeni on its sample data (no account, no network) and waits for Home. */
fun MacrobenchmarkScope.startDemo(section: String? = null) {
    startActivityAndWait(
        Intent().apply {
            setClassName(PACKAGE, "$PACKAGE.MainActivity")
            putExtra("demo", true)
            if (section != null) putExtra("section", section)
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK
        },
    )
    device.wait(Until.hasObject(By.text("Inbox")), 10_000)
}

/** Opens each tab and scrolls it: the journeys people take most. */
fun MacrobenchmarkScope.tourTabs() {
    for (tab in listOf("My tasks", "Inbox", "Boards", "Home")) {
        device.findObject(By.text(tab))?.click()
        device.waitForIdle()
        device.findObject(By.scrollable(true))?.let { list ->
            list.setGestureMargin(device.displayWidth / 5)
            list.fling(Direction.DOWN)
            device.waitForIdle()
            list.fling(Direction.UP)
        }
    }
}

/** Opens a task from My tasks and comes back. */
fun MacrobenchmarkScope.openTask() {
    device.findObject(By.text("My tasks"))?.click()
    device.wait(Until.hasObject(By.text("Write the launch brief")), 5_000)
    device.findObject(By.text("Write the launch brief"))?.click()
    device.wait(Until.hasObject(By.text("Checklist")), 5_000)
    device.pressBack()
    device.waitForIdle()
}
