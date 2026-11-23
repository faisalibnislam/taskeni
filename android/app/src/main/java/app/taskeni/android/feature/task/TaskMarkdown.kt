package app.taskeni.android.feature.task

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLinkStyles
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.withLink
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import app.taskeni.android.designsystem.LucideIcon
import app.taskeni.android.designsystem.TaskeniTheme

/**
 * The Markdown a task's description and comments use (iOS `MarkdownText`): **bold**, *italic*,
 * `code`, [links](https://…) and bare links inline; `- ` / `* ` bullets, `- [ ]` / `- [x]` boxes,
 * `#` headings and ``` code blocks per line. Everything else is plain text.
 */
@Immutable
sealed interface MdBlock {
    data class Text(val text: AnnotatedString) : MdBlock
    data class Heading(val text: AnnotatedString) : MdBlock
    data class Bullet(val text: AnnotatedString) : MdBlock
    data class Check(val done: Boolean, val text: AnnotatedString) : MdBlock
    data class Code(val text: String) : MdBlock
    data object Gap : MdBlock
}

@Immutable
data class MdStyles(val link: SpanStyle, val code: SpanStyle)

object Markdown {
    private val bullet = Regex("""^\s*[-*+]\s+(.*)$""")
    private val check = Regex("""^\s*[-*+]\s+\[([ xX])]\s+(.*)$""")
    private val heading = Regex("""^\s*#{1,6}\s+(.*)$""")
    private val ordered = Regex("""^\s*(\d+)[.)]\s+(.*)$""")

    fun blocks(source: String, styles: MdStyles): List<MdBlock> {
        val out = mutableListOf<MdBlock>()
        val para = StringBuilder()
        fun flush() {
            if (para.isNotEmpty()) { out += MdBlock.Text(inline(para.toString(), styles)); para.clear() }
        }
        val lines = source.replace("\r\n", "\n").split('\n')
        var i = 0
        while (i < lines.size) {
            val line = lines[i]
            if (line.trimStart().startsWith("```")) {
                flush()
                val code = StringBuilder()
                i++
                while (i < lines.size && !lines[i].trimStart().startsWith("```")) {
                    if (code.isNotEmpty()) code.append('\n')
                    code.append(lines[i]); i++
                }
                out += MdBlock.Code(code.toString())
                i++
                continue
            }
            val c = check.matchEntire(line)
            val b = bullet.matchEntire(line)
            val h = heading.matchEntire(line)
            val o = ordered.matchEntire(line)
            when {
                line.isBlank() -> { flush(); if (out.isNotEmpty() && out.last() != MdBlock.Gap) out += MdBlock.Gap }
                c != null -> { flush(); out += MdBlock.Check(c.groupValues[1].isNotBlank(), inline(c.groupValues[2], styles)) }
                b != null -> { flush(); out += MdBlock.Bullet(inline(b.groupValues[1], styles)) }
                h != null -> { flush(); out += MdBlock.Heading(inline(h.groupValues[1], styles)) }
                o != null -> { flush(); out += MdBlock.Text(inline("${o.groupValues[1]}. ${o.groupValues[2]}", styles)) }
                else -> { if (para.isNotEmpty()) para.append('\n'); para.append(line) }
            }
            i++
        }
        flush()
        while (out.lastOrNull() == MdBlock.Gap) out.removeAt(out.lastIndex)
        return out
    }

    private val urlStart = Regex("""https?://[^\s<>()]+[^\s<>().,;:!?'"]""")

    /** Inline spans: **bold**, __bold__, *italic*, _italic_, `code`, [text](url), bare URLs. */
    fun inline(s: String, styles: MdStyles): AnnotatedString = buildAnnotatedString {
        var i = 0
        while (i < s.length) {
            val ch = s[i]
            when {
                ch == '\\' && i + 1 < s.length -> { append(s[i + 1]); i += 2 }
                ch == '`' -> {
                    val end = s.indexOf('`', i + 1)
                    if (end > i + 1) { withStyle(styles.code) { append(s.substring(i + 1, end)) }; i = end + 1 } else { append(ch); i++ }
                }
                (ch == '*' || ch == '_') && s.startsWith("$ch$ch", i) -> {
                    val end = s.indexOf("$ch$ch", i + 2)
                    if (end > i + 2) {
                        withStyle(SpanStyle(fontWeight = FontWeight.SemiBold)) { append(inline(s.substring(i + 2, end), styles)) }
                        i = end + 2
                    } else { append(ch); i++ }
                }
                (ch == '*' || ch == '_') && i + 1 < s.length && !s[i + 1].isWhitespace() && (ch == '*' || i == 0 || !s[i - 1].isLetterOrDigit()) -> {
                    val end = s.indexOf(ch, i + 1)
                    if (end > i + 1 && !s[end - 1].isWhitespace()) {
                        withStyle(SpanStyle(fontStyle = FontStyle.Italic)) { append(inline(s.substring(i + 1, end), styles)) }
                        i = end + 1
                    } else { append(ch); i++ }
                }
                ch == '~' && s.startsWith("~~", i) -> {
                    val end = s.indexOf("~~", i + 2)
                    if (end > i + 2) { withStyle(SpanStyle(textDecoration = TextDecoration.LineThrough)) { append(s.substring(i + 2, end)) }; i = end + 2 } else { append(ch); i++ }
                }
                ch == '[' -> {
                    val close = s.indexOf("](", i)
                    val paren = if (close > i) s.indexOf(')', close + 2) else -1
                    val url = if (paren > close && close > i) s.substring(close + 2, paren) else null
                    if (url != null && (url.startsWith("http://") || url.startsWith("https://") || url.startsWith("mailto:"))) {
                        withLink(LinkAnnotation.Url(url, TextLinkStyles(styles.link))) { append(s.substring(i + 1, close)) }
                        i = paren + 1
                    } else { append(ch); i++ }
                }
                ch == 'h' && (s.startsWith("http://", i) || s.startsWith("https://", i)) && (i == 0 || !s[i - 1].isLetterOrDigit()) -> {
                    val m = urlStart.matchAt(s, i)
                    if (m != null) {
                        withLink(LinkAnnotation.Url(m.value, TextLinkStyles(styles.link))) { append(m.value) }
                        i += m.value.length
                    } else { append(ch); i++ }
                }
                else -> { append(ch); i++ }
            }
        }
    }
}

/** The colours links and code take in Markdown, from the theme. */
@Composable
fun rememberMdStyles(): MdStyles {
    val colors = TaskeniTheme.colors
    return remember(colors) {
        MdStyles(
            link = SpanStyle(color = colors.info, textDecoration = TextDecoration.Underline),
            code = SpanStyle(fontFamily = FontFamily.Monospace, background = colors.sunken, color = colors.ink),
        )
    }
}

/** Renders [source] as blocks. Parsing is remembered per source, so it runs once per change. */
@Composable
fun MarkdownText(source: String, modifier: Modifier = Modifier) {
    val styles = rememberMdStyles()
    val blocks = remember(source, styles) { Markdown.blocks(source, styles) }
    val colors = TaskeniTheme.colors
    val body = MaterialTheme.typography.bodyLarge.copy(color = colors.ink)
    Column(modifier, verticalArrangement = Arrangement.spacedBy(4.dp)) {
        for (b in blocks) when (b) {
            is MdBlock.Text -> Text(b.text, style = body)
            is MdBlock.Heading -> Text(b.text, style = MaterialTheme.typography.titleMedium.copy(color = colors.ink, fontWeight = FontWeight.SemiBold))
            is MdBlock.Bullet -> Row {
                Text("•", style = body, color = colors.secondary)
                Spacer(Modifier.width(10.dp))
                Text(b.text, style = body, modifier = Modifier.weight(1f))
            }
            is MdBlock.Check -> Row(verticalAlignment = Alignment.Top) {
                LucideIcon(if (b.done) "square-check" else "square", if (b.done) "Done" else "Not done", Modifier.padding(top = 2.dp),
                    tint = if (b.done) colors.success else colors.tertiary, size = 18.dp)
                Spacer(Modifier.width(8.dp))
                Text(b.text, style = body.copy(color = if (b.done) colors.secondary else colors.ink,
                    textDecoration = if (b.done) TextDecoration.LineThrough else null), modifier = Modifier.weight(1f))
            }
            is MdBlock.Code -> Text(
                b.text,
                style = MaterialTheme.typography.bodyMedium.copy(fontFamily = FontFamily.Monospace, color = colors.ink),
                modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(colors.sunken).padding(12.dp),
            )
            MdBlock.Gap -> Spacer(Modifier.width(1.dp).padding(top = 4.dp))
        }
    }
}
