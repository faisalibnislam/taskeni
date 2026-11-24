package app.taskeni.android

import androidx.test.ext.junit.runners.AndroidJUnit4
import app.taskeni.android.domain.QuickAdd
import app.taskeni.android.domain.QuickAddContext
import app.taskeni.android.domain.QuickAddPriority
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Runs on a device or emulator: what the JVM unit tests can't see. Android's regex engine (ICU) rejects
 * some java.util.regex flags the desktop JVM accepts; the quick-add parser crashed on device because of
 * that while every JVM test passed.
 */
@RunWith(AndroidJUnit4::class)
class OnDeviceTest {
    @Test
    fun quickAddParsesOnAndroidRegex() {
        val r = QuickAdd.parse("Write brief fri 3pm !high", QuickAddContext(today = "2026-11-24"))
        assertEquals("Write brief", r.title)
        assertEquals("2026-11-27", r.dueDate)
        assertEquals("15:00", r.dueTime)
        assertEquals(QuickAddPriority.HIGH, r.priority)
    }

    @Test
    fun unicodeSpacesSplitWords() {
        // A no-break space between words still separates them, as on iOS (ICU \s).
        val r = QuickAdd.parse("Plan offsite tomorrow", QuickAddContext(today = "2026-11-24"))
        assertEquals("2026-11-25", r.dueDate)
    }
}
