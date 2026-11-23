package app.taskeni.android.feature.task

import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class MarkdownTest {
    private val styles = MdStyles(SpanStyle(), SpanStyle())

    @Test fun blocks() {
        val b = Markdown.blocks("# Plan\nOne line\nsame paragraph\n\n- first\n* second\n- [ ] open\n- [x] closed\n```\ncode here\n```", styles)
        assertEquals(MdBlock.Heading::class, b[0]::class)
        assertEquals("One line\nsame paragraph", (b[1] as MdBlock.Text).text.text)
        assertEquals(MdBlock.Gap, b[2])
        assertEquals("first", (b[3] as MdBlock.Bullet).text.text)
        assertEquals("second", (b[4] as MdBlock.Bullet).text.text)
        assertEquals(false, (b[5] as MdBlock.Check).done)
        assertEquals(true, (b[6] as MdBlock.Check).done)
        assertEquals("code here", (b[7] as MdBlock.Code).text)
    }

    @Test fun inlineSpans() {
        val s = Markdown.inline("**Due before** the *kickoff* on `Thu`, see [doc](https://taskeni.app/d) or https://x.io/a.", styles)
        assertEquals("Due before the kickoff on Thu, see doc or https://x.io/a.", s.text)
        assertTrue(s.spanStyles.any { it.item.fontWeight == FontWeight.SemiBold && s.text.substring(it.start, it.end) == "Due before" })
        assertTrue(s.spanStyles.any { it.item.fontStyle == FontStyle.Italic && s.text.substring(it.start, it.end) == "kickoff" })
        val links = s.getLinkAnnotations(0, s.length).map { (it.item as LinkAnnotation.Url).url }
        assertEquals(listOf("https://taskeni.app/d", "https://x.io/a"), links)
    }

    @Test fun plainTextStaysPlain() {
        val s = Markdown.inline("snake_case_name and 2 * 3 * 4", styles)
        assertEquals("snake_case_name and 2 * 3 * 4", s.text)
    }
}
