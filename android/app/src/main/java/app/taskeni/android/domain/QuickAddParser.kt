package app.taskeni.android.domain

import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.regex.MatchResult
import java.util.regex.Matcher
import java.util.regex.Pattern

// Kotlin port of apple/TaskeniKit/Sources/TaskeniKit/QuickAdd/QuickAddParser.swift (itself a port of
// src/shared/quickAdd.ts): the deterministic natural-language parser behind "quick add". Keep the
// three in step; QuickAddParserTest.kt holds the same cases as QuickAddParserTests.swift.
//
// Every date is computed from `context.today` ("YYYY-MM-DD", local) with integer day math, so the
// parser is pure. Weekdays use 0 = Sun … 6 = Sat. Token ranges are UTF-16 offsets (Kotlin String
// indices), the same offsets JavaScript and NSString report, so `input.substring(start, end)`
// reproduces them.
//
// When `context.members` / `context.labels` is null the parser runs in "loose" mode and passes
// `@name` / `#label` through as raw references (the API resolves names, first names, emails and
// label names itself). An empty list means "known, and nothing matches".

data class QuickAddMember(val id: String, val name: String, val email: String? = null)

data class QuickAddLabel(val id: String, val name: String)

data class QuickAddContext(
    /** "YYYY-MM-DD" in the workspace's (or device's) zone. */
    val today: String,
    val members: List<QuickAddMember>? = null,
    val labels: List<QuickAddLabel>? = null,
) {
    constructor(today: LocalDate, members: List<QuickAddMember>? = null, labels: List<QuickAddLabel>? = null) :
        this(today.toDay(), members, labels)
}

enum class QuickAddPriority(val raw: String) {
    NONE("none"), LOW("low"), MEDIUM("medium"), HIGH("high"), URGENT("urgent");

    /** "High", "Urgent", … */
    val label: String get() = raw.replaceFirstChar { it.uppercaseChar() }

    companion object {
        fun fromRaw(raw: String?): QuickAddPriority? = entries.firstOrNull { it.raw == raw }
    }
}

data class QuickAddRepeat(
    val freq: Freq,
    /** 0 = Sun … 6 = Sat, sorted, for [Freq.WEEKLY]. */
    val weekdays: List<Int>? = null,
    /** 1…31, for [Freq.MONTHLY]. */
    val monthDay: Int? = null,
) {
    enum class Freq(val raw: String) { DAILY("daily"), WEEKDAYS("weekdays"), WEEKLY("weekly"), MONTHLY("monthly") }
}

/** A recognised span of the input, for highlighting it in the field and showing it as a chip. */
data class QuickAddToken(
    /** UTF-16 offset of the first character. */
    val start: Int,
    /** UTF-16 offset just past the last character. */
    val end: Int,
    val kind: Kind,
    /** Machine value: member/label id, priority raw value, "YYYY-MM-DD", "HH:mm", or a repeat rule ("weekly:1,4"). */
    val value: String,
    /** Human text for the chip ("Lena Park", "Tomorrow", "3 PM", "Every Mon & Thu"). */
    val display: String,
) {
    /** A closed set: `when (token.kind)` is exhaustive. */
    enum class Kind(val raw: String) {
        ASSIGNEE("assignee"), LABEL("label"), PRIORITY("priority"), DATE("date"), TIME("time"), REPEAT("repeat")
    }
}

data class QuickAddResult(
    val title: String,
    val assigneeIds: List<String>,
    val labelIds: List<String>,
    val priority: QuickAddPriority,
    val dueDate: String?,
    val dueTime: String?,
    val repeat: QuickAddRepeat?,
    val tokens: List<QuickAddToken>,
)

object QuickAdd {
    /** Today's date as "YYYY-MM-DD" in [zone]. */
    fun today(zone: ZoneId = ZoneId.systemDefault(), now: Instant = Instant.now()): String = DayMath.today(zone, now)

    fun parse(input: String, context: QuickAddContext): QuickAddResult = QuickAddParser(input, context).run()
}

// MARK: - Vocabulary

private object Vocab {
    val weekdays: Map<String, Int> = mapOf(
        "sunday" to 0, "sun" to 0,
        "monday" to 1, "mon" to 1,
        "tuesday" to 2, "tue" to 2, "tues" to 2,
        "wednesday" to 3, "wed" to 3,
        "thursday" to 4, "thu" to 4, "thur" to 4, "thurs" to 4,
        "friday" to 5, "fri" to 5,
        "saturday" to 6, "sat" to 6,
    )

    /** Abbreviations that are also ordinary English words. */
    val ambiguousWeekdays = setOf("sun", "sat")
    val weekdayContext = setOf("on", "by", "due", "next", "this", "every")

    val months: Map<String, Int> = mapOf(
        "january" to 1, "jan" to 1, "february" to 2, "feb" to 2, "march" to 3, "mar" to 3, "april" to 4, "apr" to 4,
        "may" to 5, "june" to 6, "jun" to 6, "july" to 7, "jul" to 7, "august" to 8, "aug" to 8,
        "september" to 9, "sep" to 9, "sept" to 9, "october" to 10, "oct" to 10, "november" to 11, "nov" to 11,
        "december" to 12, "dec" to 12,
    )

    val countWords: Map<String, Int> = mapOf(
        "a" to 1, "an" to 1, "one" to 1, "two" to 2, "three" to 3, "four" to 4, "five" to 5, "six" to 6,
        "seven" to 7, "eight" to 8, "nine" to 9, "ten" to 10, "eleven" to 11, "twelve" to 12,
    )

    val priorities: Map<String, QuickAddPriority> = mapOf(
        "!urgent" to QuickAddPriority.URGENT, "!high" to QuickAddPriority.HIGH,
        "!medium" to QuickAddPriority.MEDIUM, "!med" to QuickAddPriority.MEDIUM, "!low" to QuickAddPriority.LOW,
        "!1" to QuickAddPriority.URGENT, "!2" to QuickAddPriority.HIGH, "!3" to QuickAddPriority.MEDIUM, "!4" to QuickAddPriority.LOW,
        "p1" to QuickAddPriority.URGENT, "p2" to QuickAddPriority.HIGH, "p3" to QuickAddPriority.MEDIUM, "p4" to QuickAddPriority.LOW,
    )

    val wdShort = listOf("Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat")
    val monthShort = listOf("Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec")
}

// MARK: - Regex helper (java.util.regex works in UTF-16, like NSRegularExpression and JavaScript)

/**
 * \s and \d must be Unicode-aware, like ICU (NSRegularExpression). Android's regex engine is ICU and
 * already is, and it REJECTS `UNICODE_CHARACTER_CLASS` (IllegalArgumentException); the desktop JVM (unit
 * tests) needs the flag to behave the same.
 */
internal val UnicodeRegexFlags: Int =
    if (System.getProperty("java.vm.name").orEmpty().contains("Dalvik", ignoreCase = true)) 0 else Pattern.UNICODE_CHARACTER_CLASS

private class Rx(pattern: String) {
    val re: Pattern = Pattern.compile(pattern, UnicodeRegexFlags)

    /** First match; capture groups (null when a group didn't take part). */
    fun exec(s: String): List<String?>? {
        val m = re.matcher(s)
        if (!m.find()) return null
        return (0..m.groupCount()).map { m.group(it) }
    }

    fun test(s: String): Boolean = re.matcher(s).find()

    fun matches(s: String): List<MatchResult> {
        val out = mutableListOf<MatchResult>()
        val m = re.matcher(s)
        while (m.find()) out += m.toMatchResult()
        return out
    }

    fun replace(s: String, with: String): String = re.matcher(s).replaceAll(Matcher.quoteReplacement(with))
}

private object Patterns {
    val dayNum = Rx("""^(\d{1,2})(?:st|nd|rd|th)?$""")
    val year = Rx("""^(20\d\d)$""")
    val meridiem = Rx("""^(am|pm|a\.m\.?|p\.m\.?)$""")
    val words = Rx("""\S+""")
    val quotedLabel = Rx("#[\"“]([^\"”]+)[\"”]")
    val digits3 = Rx("""^\d{1,3}$""")
    val slashDate = Rx("""^(\d{1,2})/(\d{1,2})(?:/(\d{2}|\d{4}))?$""")
    val isoDate = Rx("""^(\d{4})-(\d{2})-(\d{2})$""")
    val timeOne = Rx("""^(\d{1,2})(?::(\d{2}))?(am|pm|a\.m\.?|p\.m\.?)$""")
    val time24 = Rx("""^(\d{1,2}):(\d{2})$""")
    val timeBare = Rx("""^(\d{1,2})(?::(\d{2}))?$""")
    val endsComma = Rx(""",\s*$""")
    val lead = Rx("""^\s*([,.;:!?])(?=\s|$)""")
    val trailingSpace = Rx("""\s+$""")
    val endsSep = Rx("""[,;:]$""")
    val isSep = Rx("""[,;:]""")
    val trailingSepWithSpace = Rx("""\s*[,;:]$""")
    val manySpaces = Rx("""\s+""")
    val labelNorm = Rx("""[\s_-]+""")
    val looseRef = Rx("""^[\p{L}\p{N}][\p{L}\p{N}._'-]*$""")
    val allDigits = Rx("""^\d+$""")
}

// MARK: - Parser

private class Word(
    val core: String,
    val lower: String,
    val start: Int,
    val end: Int,
    val rawEnd: Int,
    var consumed: Boolean = false,
)

private data class DateMatch(val len: Int, val date: String, val time: String? = null)
private data class TimeMatch(val len: Int, val time: String)
private data class RepeatMatch(val len: Int, val rule: QuickAddRepeat, val implicit: Boolean)
private data class Ref(val id: String, val name: String)

/** One parse; not reusable. */
private class QuickAddParser(private val input: String, private val ctx: QuickAddContext) {
    private val today = ctx.today
    private val words: List<Word> = splitWords(input)
    private val tokens = mutableListOf<QuickAddToken>()

    private val assigneeIds = mutableListOf<String>()
    private val labelIds = mutableListOf<String>()
    private var priority = QuickAddPriority.NONE
    private var dueDate: String? = null
    private var dueTime: String? = null
    private var repeat: QuickAddRepeat? = null

    private var timeIsSoft = false
    private var repeatImplicit = false
    private var repeatTokenIndex: Int? = null

    private fun lw(j: Int): String? = if (j >= 0 && j < words.size && !words[j].consumed) words[j].lower else null

    private fun free(i: Int, len: Int): Boolean {
        for (k in i until i + len) if (k >= words.size || words[k].consumed) return false
        return true
    }

    private fun consume(i: Int, len: Int, kind: QuickAddToken.Kind, value: String, display: String): Int {
        for (k in i until i + len) words[k].consumed = true
        tokens += QuickAddToken(words[i].start, words[i + len - 1].end, kind, value, display)
        return tokens.size - 1
    }

    private fun isAmbiguousWeekdayOk(j: Int): Boolean {
        val prev = if (j > 0) words[j - 1].lower else ""
        return prev in Vocab.weekdayContext || j == words.size - 1
    }

    // MARK: matchers

    private fun matchDate(j: Int): DateMatch? {
        val w0 = lw(j) ?: return null
        val w1 = lw(j + 1)
        val w2 = lw(j + 2)
        val w3 = lw(j + 3)

        when (w0) {
            "today" -> return DateMatch(1, today)
            "tonight" -> return DateMatch(1, today, "18:00")
            "tomorrow", "tmrw" -> return DateMatch(1, DayMath.addDays(today, 1))
            "eow" -> return DateMatch(1, DayMath.nextWeekday(today, 5, excludeToday = false))
            "eom" -> return DateMatch(1, DayMath.endOfMonth(today))
        }

        Vocab.weekdays[w0]?.let { wd ->
            if (w0 in Vocab.ambiguousWeekdays && !isAmbiguousWeekdayOk(j)) return null
            return DateMatch(1, DayMath.nextWeekday(today, wd, excludeToday = true))
        }
        if (w0 == "next" && w1 != null) {
            Vocab.weekdays[w1]?.let { wd -> return DateMatch(2, DayMath.addDays(DayMath.nextWeekMonday(today), (wd + 6) % 7)) }
            if (w1 == "week") return DateMatch(2, DayMath.nextWeekMonday(today))
            if (w1 == "month") return DateMatch(2, DayMath.addMonths(today, 1, dayOverride = 1))
        }
        if (w0 == "this" && w1 != null) {
            Vocab.weekdays[w1]?.let { wd -> return DateMatch(2, DayMath.nextWeekday(today, wd, excludeToday = false)) }
        }
        if (w0 == "in" && w1 != null && w2 != null) {
            val n = if (Patterns.digits3.test(w1)) w1.toAsciiIntOrNull() else Vocab.countWords[w1]
            if (n != null && n > 0) {
                val unit = if (w2.endsWith("s")) w2.dropLast(1) else w2
                if (unit == "day") return DateMatch(3, DayMath.addDays(today, n))
                if (unit == "week") return DateMatch(3, DayMath.addDays(today, 7 * n))
                if (unit == "month") return DateMatch(3, DayMath.addMonths(today, n))
            }
        }
        if (w0 == "end" && w1 == "of") {
            val off = if (w2 == "the") 1 else 0
            val unit = if (off == 1) w3 else w2
            if (unit == "week") return DateMatch(3 + off, DayMath.nextWeekday(today, 5, excludeToday = false))
            if (unit == "month") return DateMatch(3 + off, DayMath.endOfMonth(today))
        }

        // month day [year]
        val month0 = Vocab.months[w0]
        if (month0 != null && w1 != null) {
            val day = Patterns.dayNum.exec(w1)?.get(1)?.toAsciiIntOrNull()
            if (day != null) {
                val year = w2?.let { if (Patterns.year.test(it)) it.toAsciiIntOrNull() else null }
                DayMath.rollMonthDay(today, month0, day, year)?.let { date ->
                    return DateMatch(if (year != null) 3 else 2, date)
                }
            }
        }
        // day [of] month [year]
        val day0 = Patterns.dayNum.exec(w0)?.get(1)?.toAsciiIntOrNull()
        if (day0 != null && w1 != null) {
            val off = if (w1 == "of" && w2 != null && Vocab.months[w2] != null) 1 else 0
            val mw = if (off == 1) w2 else w1
            val month = mw?.let { Vocab.months[it] }
            if (month != null) {
                val yw = lw(j + 2 + off)
                val year = yw?.let { if (Patterns.year.test(it)) it.toAsciiIntOrNull() else null }
                DayMath.rollMonthDay(today, month, day0, year)?.let { date ->
                    return DateMatch(2 + off + (if (year != null) 1 else 0), date)
                }
            }
        }
        // M/D[/YYYY|/YY]
        Patterns.slashDate.exec(w0)?.let { md ->
            val m = md[1]?.toAsciiIntOrNull()
            val d = md[2]?.toAsciiIntOrNull()
            if (m != null && d != null) {
                val y = md[3]
                val year = if (y == null) null else if (y.length == 2) 2000 + (y.toAsciiIntOrNull() ?: 0) else y.toAsciiIntOrNull()
                DayMath.rollMonthDay(today, m, d, year)?.let { return DateMatch(1, it) }
            }
        }
        // ISO
        Patterns.isoDate.exec(w0)?.let { iso ->
            val y = iso[1]?.toAsciiIntOrNull()
            val m = iso[2]?.toAsciiIntOrNull()
            val d = iso[3]?.toAsciiIntOrNull()
            if (y != null && m != null && d != null && DayMath.isValidYmd(y, m, d)) return DateMatch(1, w0)
        }
        return null
    }

    private fun matchTime(j: Int): TimeMatch? {
        val w0 = lw(j) ?: return null
        if (w0 == "noon") return TimeMatch(1, "12:00")
        if (w0 == "midnight") return TimeMatch(1, "00:00")
        Patterns.timeOne.exec(w0)?.let { one ->
            val t = to24(one[1]?.toAsciiIntOrNull() ?: -1, one[2], one[3] ?: "") ?: return null
            return TimeMatch(1, t)
        }
        val h24 = Patterns.time24.exec(w0)
        val bare = Patterns.timeBare.exec(w0)
        val w1 = lw(j + 1)
        if (bare != null && w1 != null && Patterns.meridiem.test(w1)) {
            val t = to24(bare[1]?.toAsciiIntOrNull() ?: -1, bare[2], w1) ?: return null
            return TimeMatch(2, t)
        }
        if (h24 != null) {
            val h = h24[1]?.toAsciiIntOrNull()
            val m = h24[2]?.toAsciiIntOrNull()
            if (h != null && m != null && h <= 23 && m <= 59) return TimeMatch(1, "${DayMath.pad(h)}:${DayMath.pad(m)}")
        }
        return null
    }

    private fun matchRepeat(j: Int): RepeatMatch? {
        val w0 = lw(j) ?: return null
        val w1 = lw(j + 1)
        val todayWd = DayMath.weekdayOf(today)
        if (w0 == "daily" || w0 == "everyday") return RepeatMatch(1, QuickAddRepeat(QuickAddRepeat.Freq.DAILY), false)
        if (w0 == "weekdays") return RepeatMatch(1, QuickAddRepeat(QuickAddRepeat.Freq.WEEKDAYS), false)
        if (w0 == "weekly") return RepeatMatch(1, QuickAddRepeat(QuickAddRepeat.Freq.WEEKLY, weekdays = listOf(todayWd)), true)
        if (w0 == "monthly") return monthly(j + 1, baseLen = 1)
        if (w0 != "every" || w1 == null) return null
        if (w1 == "day") return RepeatMatch(2, QuickAddRepeat(QuickAddRepeat.Freq.DAILY), false)
        if (w1 == "weekday" || w1 == "weekdays") return RepeatMatch(2, QuickAddRepeat(QuickAddRepeat.Freq.WEEKDAYS), false)
        if (w1 == "week") return RepeatMatch(2, QuickAddRepeat(QuickAddRepeat.Freq.WEEKLY, weekdays = listOf(todayWd)), true)
        if (w1 == "month") return monthly(j + 2, baseLen = 2)
        val first = Vocab.weekdays[w1] ?: return null
        val days = mutableListOf(first)
        var k = j + 2
        while (true) {
            // "mon and thu", "mon & thu", "mon, thu", "mon, and thu"
            val sep = lw(k)
            if (sep == "and" || sep == "&" || sep == "+") {
                val wd = lw(k + 1)?.let { Vocab.weekdays[it] } ?: break
                days += wd
                k += 2
                continue
            }
            val prev = words[k - 1]
            val prevEndsComma = Patterns.endsComma.test(input.substring(prev.start, prev.rawEnd))
            val wd = sep?.let { Vocab.weekdays[it] }
            if (prevEndsComma && wd != null) {
                days += wd
                k += 1
                continue
            }
            break
        }
        return RepeatMatch(k - j, QuickAddRepeat(QuickAddRepeat.Freq.WEEKLY, weekdays = days.distinct().sorted()), false)
    }

    private fun monthly(k: Int, baseLen: Int): RepeatMatch {
        // optional "on the 15th" / "on the 15" / "on 15th"
        if (lw(k) == "on") {
            val off = if (lw(k + 1) == "the") 1 else 0
            val n = lw(k + 1 + off)?.let { Patterns.dayNum.exec(it)?.get(1)?.toAsciiIntOrNull() }
            if (n != null && n in 1..31) {
                return RepeatMatch(baseLen + 2 + off, QuickAddRepeat(QuickAddRepeat.Freq.MONTHLY, monthDay = n), false)
            }
        }
        return RepeatMatch(baseLen, QuickAddRepeat(QuickAddRepeat.Freq.MONTHLY, monthDay = DayMath.parts(today).third), true)
    }

    /** Offsets to try for optional leading prefix words, longest first. */
    private fun prefixOffsets(i: Int, second: Set<String>): List<Int> {
        val w0 = lw(i)
        if (w0 == "due") return if ((lw(i + 1) ?: "") in second) listOf(2, 1, 0) else listOf(1, 0)
        if (w0 != null && w0 in second) return listOf(1, 0)
        return listOf(0)
    }

    // MARK: people and labels

    private fun findMember(query: String): Ref? {
        val q = query.lowercase()
        val members = ctx.members
            // Loose mode: pass the reference through for the server to resolve.
            ?: return if (Patterns.looseRef.test(query)) Ref(q, "@$query") else null

        fun keys(m: QuickAddMember): List<String> {
            val name = m.name.trim().lowercase()
            val k = mutableListOf(name.takeWhile { !it.isWhitespace() }, name.filter { !it.isWhitespace() })
            m.email?.let { k += it.lowercase().substringBefore('@') }
            return k.filter { it.isNotEmpty() }
        }
        val exact = members.filter { q in keys(it) }
        if (exact.size == 1) return Ref(exact[0].id, exact[0].name)
        if (exact.size > 1) return null // two people share the name: don't guess
        if (q.length < 2) return null
        val prefix = members.filter { m -> keys(m).any { it.startsWith(q) } }
        return if (prefix.size == 1) Ref(prefix[0].id, prefix[0].name) else null
    }

    private fun findLabel(query: String): Ref? {
        val labels = ctx.labels
        if (labels == null) {
            val trimmed = query.trim()
            if (trimmed.isEmpty() || Patterns.allDigits.test(trimmed)) return null // "Fix #42" is an issue number
            return Ref(trimmed, trimmed)
        }
        fun norm(s: String): String = Patterns.labelNorm.replace(s.lowercase(), " ").trim()
        val raw = query.lowercase().trim()
        labels.firstOrNull { it.name.lowercase().trim() == raw }?.let { return Ref(it.id, it.name) }
        val q = norm(query)
        val loose = labels.filter { norm(it.name) == q }
        return if (loose.size == 1) Ref(loose[0].id, loose[0].name) else null
    }

    // MARK: main

    fun run(): QuickAddResult {
        // labels written as #"Multi word" (span several words)
        for (m in Patterns.quotedLabel.matches(input)) {
            val label = findLabel(m.group(1)) ?: continue
            val start = m.start()
            val end = m.end()
            val covered = words.indices.filter { words[it].start < end && words[it].rawEnd > start }
            if (covered.any { words[it].consumed }) continue
            for (k in covered) words[k].consumed = true
            tokens += QuickAddToken(start, end, QuickAddToken.Kind.LABEL, label.id, label.name)
            if (label.id !in labelIds) labelIds += label.id
        }

        var i = 0
        while (i < words.size) i += step(i)

        // repeat post-processing
        val rule = repeat
        val ti = repeatTokenIndex
        if (rule != null && ti != null) {
            var r: QuickAddRepeat = rule
            val due = dueDate
            if (repeatImplicit && due != null) {
                // "weekly on friday" / "monthly starting oct 20": anchor on the explicit date.
                if (r.freq == QuickAddRepeat.Freq.WEEKLY) r = r.copy(weekdays = listOf(DayMath.weekdayOf(due)))
                if (r.freq == QuickAddRepeat.Freq.MONTHLY) r = r.copy(monthDay = DayMath.parts(due).third)
            }
            if (dueDate == null) dueDate = firstOccurrence(r, today)
            tokens[ti] = tokens[ti].copy(value = repeatValue(r), display = repeatDisplay(r))
            repeat = r
        }

        val sorted = tokens.sortedBy { it.start }
        return QuickAddResult(
            title = buildTitle(sorted),
            assigneeIds = assigneeIds.toList(),
            labelIds = labelIds.toList(),
            priority = priority,
            dueDate = dueDate,
            dueTime = dueTime,
            repeat = repeat,
            tokens = sorted,
        )
    }

    /** Looks at word [i]; returns how many words to advance (at least 1). */
    private fun step(i: Int): Int {
        if (words[i].consumed) return 1
        val w = words[i].lower

        if (repeat == null) {
            val r = matchRepeat(i)
            if (r != null && free(i, r.len)) {
                repeat = r.rule
                repeatImplicit = r.implicit
                repeatTokenIndex = consume(i, r.len, QuickAddToken.Kind.REPEAT, "", "")
                return r.len
            }
        }

        if (dueDate == null) {
            for (off in prefixOffsets(i, DATE_PREFIX)) {
                val d = matchDate(i + off) ?: continue
                if (!free(i, off + d.len)) continue
                dueDate = d.date
                consume(i, off + d.len, QuickAddToken.Kind.DATE, d.date, dateDisplay(d.date, today))
                if (d.time != null && dueTime == null) {
                    dueTime = d.time
                    timeIsSoft = true
                }
                return off + d.len
            }
        }

        if (dueTime == null || timeIsSoft) {
            for (off in prefixOffsets(i, TIME_PREFIX)) {
                val t = matchTime(i + off) ?: continue
                if (!free(i, off + t.len)) continue
                dueTime = t.time
                timeIsSoft = false
                consume(i, off + t.len, QuickAddToken.Kind.TIME, t.time, timeDisplay(t.time))
                return off + t.len
            }
        }

        val p = Vocab.priorities[w]
        if (p != null && priority == QuickAddPriority.NONE) {
            priority = p
            consume(i, 1, QuickAddToken.Kind.PRIORITY, p.raw, p.label)
            return 1
        }

        if (w.length > 1 && w.startsWith("@")) {
            val member = findMember(words[i].core.substring(1))
            if (member != null) {
                consume(i, 1, QuickAddToken.Kind.ASSIGNEE, member.id, member.name)
                if (member.id !in assigneeIds) assigneeIds += member.id
                return 1
            }
        }

        if (w.length > 1 && w.startsWith("#")) {
            val label = findLabel(words[i].core.substring(1))
            if (label != null) {
                consume(i, 1, QuickAddToken.Kind.LABEL, label.id, label.name)
                if (label.id !in labelIds) labelIds += label.id
                return 1
            }
        }
        return 1
    }

    /** Title: remove token ranges; only tidy punctuation at the seams a removal created. */
    private fun buildTitle(sorted: List<QuickAddToken>): String {
        var title = ""
        var cursor = 0
        for ((segEnd, nextCursor) in sorted.map { it.start to it.end } + (input.length to input.length)) {
            var seg = input.substring(cursor, maxOf(cursor, segEnd))
            if (cursor > 0) {
                val lead = Patterns.lead.exec(seg)
                val whole = lead?.get(0)
                val punct = lead?.get(1)
                if (whole != null && punct != null) {
                    title = Patterns.trailingSpace.replace(title, "")
                    if (Patterns.endsSep.test(title) && Patterns.isSep.test(punct)) {
                        seg = seg.substring(whole.length)
                    } else if (title.isEmpty()) {
                        seg = seg.substring(whole.length)
                    }
                }
            }
            title += "$seg "
            cursor = nextCursor
        }
        title = Patterns.manySpaces.replace(title, " ").trim()
        val trimmedEndLength = Patterns.trailingSpace.replace(input, "").length
        val last = sorted.lastOrNull()
        if (last != null && last.end >= trimmedEndLength - 1) {
            title = Patterns.trailingSepWithSpace.replace(title, "")
        }
        return title.ifEmpty { input.trim() }
    }

    companion object {
        private val DATE_PREFIX = setOf("on", "by")
        private val TIME_PREFIX = setOf("at", "by")

        private val LEADING = setOf('(', '[')
        private val TRAILING = ",.;:!?)]\"'”’".toSet()

        private fun splitWords(input: String): List<Word> {
            val out = mutableListOf<Word>()
            val m = Patterns.words.re.matcher(input)
            while (m.find()) {
                val loc = m.start()
                val length = m.end() - m.start()
                var s = 0
                var e = length
                while (s < e - 1 && input[loc + s] in LEADING) s += 1
                while (e > s + 1 && input[loc + e - 1] in TRAILING) e -= 1
                val core = input.substring(loc + s, loc + e)
                out += Word(core, core.lowercase(), loc + s, loc + e, loc + length)
            }
            return out
        }

        fun to24(h: Int, mm: String?, meridiem: String): String? {
            val m = mm?.toAsciiIntOrNull() ?: 0
            if (h < 1 || h > 12 || m > 59) return null
            val hour = (h % 12) + (if (meridiem.startsWith("p")) 12 else 0)
            return "${DayMath.pad(hour)}:${DayMath.pad(m)}"
        }

        fun firstOccurrence(r: QuickAddRepeat, today: String): String = when (r.freq) {
            QuickAddRepeat.Freq.DAILY -> today
            QuickAddRepeat.Freq.WEEKDAYS -> when (DayMath.weekdayOf(today)) {
                6 -> DayMath.addDays(today, 2)
                0 -> DayMath.addDays(today, 1)
                else -> today
            }
            QuickAddRepeat.Freq.WEEKLY -> {
                val days = r.weekdays?.takeIf { it.isNotEmpty() } ?: listOf(DayMath.weekdayOf(today))
                days.map { DayMath.nextWeekday(today, it, excludeToday = false) }.sorted()[0]
            }
            QuickAddRepeat.Freq.MONTHLY -> DayMath.nextMonthDay(today, r.monthDay ?: DayMath.parts(today).third)
        }

        fun repeatValue(r: QuickAddRepeat): String = when (r.freq) {
            QuickAddRepeat.Freq.WEEKLY -> "weekly:" + (r.weekdays ?: emptyList()).joinToString(",")
            QuickAddRepeat.Freq.MONTHLY -> "monthly:${r.monthDay ?: 1}"
            else -> r.freq.raw
        }

        fun ordinal(n: Int): String {
            val suffixes = listOf("th", "st", "nd", "rd")
            val s = if (n % 100 in 11..13) "th" else if (n % 10 < 4) suffixes[n % 10] else "th"
            return "$n$s"
        }

        fun repeatDisplay(r: QuickAddRepeat): String = when (r.freq) {
            QuickAddRepeat.Freq.DAILY -> "Every day"
            QuickAddRepeat.Freq.WEEKDAYS -> "Every weekday"
            QuickAddRepeat.Freq.WEEKLY -> {
                val names = (r.weekdays ?: emptyList()).map { Vocab.wdShort[it] }
                if (names.size > 1) "Every " + names.dropLast(1).joinToString(", ") + " & " + names.last()
                else "Every " + (names.firstOrNull() ?: "")
            }
            QuickAddRepeat.Freq.MONTHLY -> "Every month on the ${ordinal(r.monthDay ?: 1)}"
        }

        fun dateDisplay(date: String, today: String): String {
            if (date == today) return "Today"
            if (date == DayMath.addDays(today, 1)) return "Tomorrow"
            val (y, m, d) = DayMath.parts(date)
            if (m !in 1..12) return date
            val base = "${Vocab.wdShort[DayMath.weekdayOf(date)]}, ${Vocab.monthShort[m - 1]} $d"
            return if (y == DayMath.parts(today).first) base else "$base, $y"
        }

        fun timeDisplay(time: String): String {
            val p = time.split(":").map { it.toAsciiIntOrNull() ?: 0 }
            val h = p.firstOrNull() ?: return time
            val m = p.getOrElse(1) { 0 }
            val h12 = if (h % 12 == 0) 12 else h % 12
            val suffix = if (h < 12) "AM" else "PM"
            return if (m == 0) "$h12 $suffix" else "$h12:${DayMath.pad(m)} $suffix"
        }
    }
}
