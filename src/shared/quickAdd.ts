// Deterministic natural-language parser for the "quick add" task title.
// Pure and dependency-free: every date is computed from ctx.today with
// UTC-safe math on 'YYYY-MM-DD' strings. Weekdays use 0 = Sun … 6 = Sat.

export type QuickAddContext = {
  today: string; // YYYY-MM-DD local
  members: { id: string; name: string; email?: string }[];
  labels: { id: string; name: string }[];
};

export type Token = {
  start: number;
  end: number;
  kind: "assignee" | "label" | "priority" | "date" | "time" | "repeat";
  value: string;
  display: string;
};

export type QuickAddResult = {
  title: string;
  assigneeIds: string[];
  labelIds: string[];
  priority: "none" | "low" | "medium" | "high" | "urgent";
  dueDate: string | null;
  dueTime: string | null; // HH:MM 24h
  repeat: null | { freq: "daily" | "weekdays" | "weekly" | "monthly"; weekdays?: number[]; monthDay?: number };
  tokens: Token[];
};

type Priority = QuickAddResult["priority"];
type Repeat = NonNullable<QuickAddResult["repeat"]>;

// ---------------------------------------------------------------------------
// Date math on YYYY-MM-DD strings

const DAY_MS = 86_400_000;
const pad = (n: number) => String(n).padStart(2, "0");

function toDays(iso: string): number {
  const [y, m, d] = iso.split("-").map(Number);
  return Date.UTC(y, m - 1, d) / DAY_MS;
}
function fromDays(n: number): string {
  const dt = new Date(n * DAY_MS);
  return `${dt.getUTCFullYear()}-${pad(dt.getUTCMonth() + 1)}-${pad(dt.getUTCDate())}`;
}
const addDays = (iso: string, n: number) => fromDays(toDays(iso) + n);
const weekdayOf = (iso: string) => new Date(toDays(iso) * DAY_MS).getUTCDay();
const daysInMonth = (y: number, m: number) => new Date(Date.UTC(y, m, 0)).getUTCDate();
const ymd = (y: number, m: number, d: number) => `${y}-${pad(m)}-${pad(d)}`;
const parts = (iso: string) => iso.split("-").map(Number) as [number, number, number];
const isValidYmd = (y: number, m: number, d: number) => m >= 1 && m <= 12 && d >= 1 && d <= daysInMonth(y, m);

function addMonths(iso: string, n: number, dayOverride?: number): string {
  const [y, m, d] = parts(iso);
  const total = y * 12 + (m - 1) + n;
  const ny = Math.floor(total / 12);
  const nm = (total % 12) + 1;
  return ymd(ny, nm, Math.min(dayOverride ?? d, daysInMonth(ny, nm)));
}

/** First date ≥ today (or > today when excludeToday) falling on weekday `wd`. */
function nextWeekday(today: string, wd: number, excludeToday: boolean): string {
  let diff = (wd - weekdayOf(today) + 7) % 7;
  if (diff === 0 && excludeToday) diff = 7;
  return addDays(today, diff);
}

/** Monday of the week after today's (weeks run Mon–Sun). */
function nextWeekMonday(today: string): string {
  const dow = weekdayOf(today);
  return addDays(today, ((1 - dow + 7) % 7) || 7);
}

/** First occurrence ≥ today of a monthly rule on `monthDay` (clamped to short months). */
function nextMonthDay(today: string, monthDay: number): string {
  const [y, m, d] = parts(today);
  const thisMonth = Math.min(monthDay, daysInMonth(y, m));
  if (thisMonth >= d) return ymd(y, m, thisMonth);
  return addMonths(ymd(y, m, 1), 1, monthDay);
}

/** A month/day without a year: this year, or next year if already past. */
function rollMonthDay(today: string, m: number, d: number, year?: number): string | null {
  if (year !== undefined) return isValidYmd(year, m, d) ? ymd(year, m, d) : null;
  const ty = parts(today)[0];
  if (isValidYmd(ty, m, d) && ymd(ty, m, d) >= today) return ymd(ty, m, d);
  return isValidYmd(ty + 1, m, d) ? ymd(ty + 1, m, d) : null;
}

// ---------------------------------------------------------------------------
// Vocabulary

const WEEKDAYS: Record<string, number> = {
  sunday: 0, sun: 0,
  monday: 1, mon: 1,
  tuesday: 2, tue: 2, tues: 2,
  wednesday: 3, wed: 3,
  thursday: 4, thu: 4, thur: 4, thurs: 4,
  friday: 5, fri: 5,
  saturday: 6, sat: 6,
};
/** Abbreviations that are also ordinary English words. */
const AMBIGUOUS_WEEKDAYS = new Set(["sun", "sat"]);
const WEEKDAY_CONTEXT = new Set(["on", "by", "due", "next", "this", "every"]);

const MONTHS: Record<string, number> = {
  january: 1, jan: 1, february: 2, feb: 2, march: 3, mar: 3, april: 4, apr: 4,
  may: 5, june: 6, jun: 6, july: 7, jul: 7, august: 8, aug: 8,
  september: 9, sep: 9, sept: 9, october: 10, oct: 10, november: 11, nov: 11, december: 12, dec: 12,
};

const COUNT_WORDS: Record<string, number> = {
  a: 1, an: 1, one: 1, two: 2, three: 3, four: 4, five: 5, six: 6,
  seven: 7, eight: 8, nine: 9, ten: 10, eleven: 11, twelve: 12,
};

const PRIORITIES: Record<string, Priority> = {
  "!urgent": "urgent", "!high": "high", "!medium": "medium", "!med": "medium", "!low": "low",
  "!1": "urgent", "!2": "high", "!3": "medium", "!4": "low",
  p1: "urgent", p2: "high", p3: "medium", p4: "low",
};

const DAY_NUM = /^(\d{1,2})(?:st|nd|rd|th)?$/;
const YEAR = /^(20\d\d)$/;
const MERIDIEM = /^(am|pm|a\.m\.?|p\.m\.?)$/;
const WD_SHORT = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
const MONTH_SHORT = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
const cap = (s: string) => s.charAt(0).toUpperCase() + s.slice(1);
const ordinal = (n: number) => {
  const s = n % 100 >= 11 && n % 100 <= 13 ? "th" : (["th", "st", "nd", "rd"][n % 10] ?? "th");
  return `${n}${s}`;
};

// ---------------------------------------------------------------------------
// Tokenising

type Word = { core: string; lower: string; start: number; end: number; rawEnd: number; consumed: boolean };

function splitWords(input: string): Word[] {
  const words: Word[] = [];
  for (const m of input.matchAll(/\S+/g)) {
    const raw = m[0];
    let s = 0;
    let e = raw.length;
    while (s < e - 1 && /[(\[]/.test(raw[s])) s++;
    while (e > s + 1 && /[,.;:!?)\]"'”’]/.test(raw[e - 1])) e--;
    const core = raw.slice(s, e);
    words.push({ core, lower: core.toLowerCase(), start: m.index! + s, end: m.index! + e, rawEnd: m.index! + raw.length, consumed: false });
  }
  return words;
}

type Match = { len: number };

// ---------------------------------------------------------------------------

export function parseQuickAdd(input: string, ctx: QuickAddContext): QuickAddResult {
  const today = ctx.today;
  const words = splitWords(input);
  const tokens: Token[] = [];
  const result: QuickAddResult = {
    title: "",
    assigneeIds: [],
    labelIds: [],
    priority: "none",
    dueDate: null,
    dueTime: null,
    repeat: null,
    tokens,
  };
  let timeIsSoft = false; // set by "tonight"; an explicit time may replace it
  let repeatImplicit = false; // "weekly"/"monthly" without an explicit day
  let repeatToken: Token | null = null;

  const lw = (j: number): string | null => (j < words.length && !words[j].consumed ? words[j].lower : null);
  const free = (i: number, len: number) => {
    for (let k = i; k < i + len; k++) if (k >= words.length || words[k].consumed) return false;
    return true;
  };
  const consume = (i: number, len: number, kind: Token["kind"], value: string, display: string): Token => {
    for (let k = i; k < i + len; k++) words[k].consumed = true;
    const tok: Token = { start: words[i].start, end: words[i + len - 1].end, kind, value, display };
    tokens.push(tok);
    return tok;
  };

  // --- labels written as #"Multi word" (span several words) ---------------
  for (const m of input.matchAll(/#["“]([^"”]+)["”]/g)) {
    const label = findLabel(m[1], ctx);
    if (!label) continue;
    const start = m.index!;
    const end = start + m[0].length;
    const covered = words.filter((w) => w.start < end && w.rawEnd > start);
    if (covered.some((w) => w.consumed)) continue;
    covered.forEach((w) => (w.consumed = true));
    tokens.push({ start, end, kind: "label", value: label.id, display: label.name });
    if (!result.labelIds.includes(label.id)) result.labelIds.push(label.id);
  }

  // --- matchers ------------------------------------------------------------
  const isAmbiguousWeekdayOk = (j: number) => {
    const prev = j > 0 ? words[j - 1].lower : "";
    return WEEKDAY_CONTEXT.has(prev) || j === words.length - 1;
  };

  function matchDate(j: number): (Match & { date: string; time?: string }) | null {
    const w0 = lw(j);
    if (w0 === null) return null;
    const w1 = lw(j + 1);
    const w2 = lw(j + 2);
    const w3 = lw(j + 3);

    if (w0 === "today") return { len: 1, date: today };
    if (w0 === "tonight") return { len: 1, date: today, time: "18:00" };
    if (w0 === "tomorrow" || w0 === "tmrw") return { len: 1, date: addDays(today, 1) };
    if (w0 === "eow") return { len: 1, date: nextWeekday(today, 5, false) };
    if (w0 === "eom") return { len: 1, date: endOfMonth(today) };

    if (w0 in WEEKDAYS) {
      if (AMBIGUOUS_WEEKDAYS.has(w0) && !isAmbiguousWeekdayOk(j)) return null;
      return { len: 1, date: nextWeekday(today, WEEKDAYS[w0], true) };
    }
    if (w0 === "next" && w1 !== null) {
      if (w1 in WEEKDAYS) return { len: 2, date: addDays(nextWeekMonday(today), (WEEKDAYS[w1] + 6) % 7) };
      if (w1 === "week") return { len: 2, date: nextWeekMonday(today) };
      if (w1 === "month") return { len: 2, date: addMonths(today, 1, 1) };
    }
    if (w0 === "this" && w1 !== null && w1 in WEEKDAYS) {
      return { len: 2, date: nextWeekday(today, WEEKDAYS[w1], false) };
    }
    if (w0 === "in" && w1 !== null && w2 !== null) {
      const n = /^\d{1,3}$/.test(w1) ? Number(w1) : COUNT_WORDS[w1];
      if (n !== undefined && n > 0) {
        const unit = w2.replace(/s$/, "");
        if (unit === "day") return { len: 3, date: addDays(today, n) };
        if (unit === "week") return { len: 3, date: addDays(today, 7 * n) };
        if (unit === "month") return { len: 3, date: addMonths(today, n) };
      }
    }
    if (w0 === "end" && w1 === "of") {
      const off = w2 === "the" ? 1 : 0;
      const unit = off ? w3 : w2;
      if (unit === "week") return { len: 3 + off, date: nextWeekday(today, 5, false) };
      if (unit === "month") return { len: 3 + off, date: endOfMonth(today) };
    }

    // month day [year]
    if (w0 in MONTHS && w1 !== null) {
      const dm = DAY_NUM.exec(w1);
      if (dm) {
        const year = w2 !== null && YEAR.test(w2) ? Number(w2) : undefined;
        const date = rollMonthDay(today, MONTHS[w0], Number(dm[1]), year);
        if (date) return { len: year !== undefined ? 3 : 2, date };
      }
    }
    // day [of] month [year]
    const dm0 = DAY_NUM.exec(w0);
    if (dm0 && w1 !== null) {
      const off = w1 === "of" && w2 !== null && w2 in MONTHS ? 1 : 0;
      const mw = off ? w2 : w1;
      if (mw !== null && mw in MONTHS) {
        const yw = lw(j + 2 + off);
        const year = yw !== null && YEAR.test(yw) ? Number(yw) : undefined;
        const date = rollMonthDay(today, MONTHS[mw], Number(dm0[1]), year);
        if (date) return { len: 2 + off + (year !== undefined ? 1 : 0), date };
      }
    }
    // M/D[/YYYY|/YY]
    const md = /^(\d{1,2})\/(\d{1,2})(?:\/(\d{2}|\d{4}))?$/.exec(w0);
    if (md) {
      const year = md[3] === undefined ? undefined : md[3].length === 2 ? 2000 + Number(md[3]) : Number(md[3]);
      const date = rollMonthDay(today, Number(md[1]), Number(md[2]), year);
      if (date) return { len: 1, date };
    }
    // ISO
    const iso = /^(\d{4})-(\d{2})-(\d{2})$/.exec(w0);
    if (iso && isValidYmd(Number(iso[1]), Number(iso[2]), Number(iso[3]))) return { len: 1, date: w0 };
    return null;
  }

  function matchTime(j: number): (Match & { time: string }) | null {
    const w0 = lw(j);
    if (w0 === null) return null;
    if (w0 === "noon") return { len: 1, time: "12:00" };
    if (w0 === "midnight") return { len: 1, time: "00:00" };
    const one = /^(\d{1,2})(?::(\d{2}))?(am|pm|a\.m\.?|p\.m\.?)$/.exec(w0);
    if (one) {
      const t = to24(Number(one[1]), one[2], one[3]);
      return t ? { len: 1, time: t } : null;
    }
    const h24 = /^(\d{1,2}):(\d{2})$/.exec(w0);
    const bare = /^(\d{1,2})(?::(\d{2}))?$/.exec(w0);
    const w1 = lw(j + 1);
    if (bare && w1 !== null && MERIDIEM.test(w1)) {
      const t = to24(Number(bare[1]), bare[2], w1);
      return t ? { len: 2, time: t } : null;
    }
    if (h24) {
      const h = Number(h24[1]);
      const m = Number(h24[2]);
      if (h <= 23 && m <= 59) return { len: 1, time: `${pad(h)}:${pad(m)}` };
    }
    return null;
  }

  function matchRepeat(j: number): (Match & { repeat: Repeat; implicit: boolean }) | null {
    const w0 = lw(j);
    if (w0 === null) return null;
    const w1 = lw(j + 1);
    if (w0 === "daily" || w0 === "everyday") return { len: 1, repeat: { freq: "daily" }, implicit: false };
    if (w0 === "weekdays") return { len: 1, repeat: { freq: "weekdays" }, implicit: false };
    if (w0 === "weekly") return { len: 1, repeat: { freq: "weekly", weekdays: [weekdayOf(today)] }, implicit: true };
    if (w0 === "monthly") return monthly(j + 1, 1);
    if (w0 !== "every" || w1 === null) return null;
    if (w1 === "day") return { len: 2, repeat: { freq: "daily" }, implicit: false };
    if (w1 === "weekday" || w1 === "weekdays") return { len: 2, repeat: { freq: "weekdays" }, implicit: false };
    if (w1 === "week") return { len: 2, repeat: { freq: "weekly", weekdays: [weekdayOf(today)] }, implicit: true };
    if (w1 === "month") return monthly(j + 2, 2);
    if (w1 in WEEKDAYS) {
      const days = [WEEKDAYS[w1]];
      let k = j + 2;
      for (;;) {
        // "mon and thu", "mon & thu", "mon, thu", "mon, and thu"
        const sep = lw(k);
        if (sep === "and" || sep === "&" || sep === "+") {
          const next = lw(k + 1);
          if (next !== null && next in WEEKDAYS) { days.push(WEEKDAYS[next]); k += 2; continue; }
          break;
        }
        const prevEndsComma = /,\s*$/.test(input.slice(words[k - 1].start, words[k - 1].rawEnd));
        if (prevEndsComma && sep !== null && sep in WEEKDAYS) { days.push(WEEKDAYS[sep]); k += 1; continue; }
        break;
      }
      const uniq = [...new Set(days)].sort((a, b) => a - b);
      return { len: k - j, repeat: { freq: "weekly", weekdays: uniq }, implicit: false };
    }
    return null;
  }

  function monthly(k: number, baseLen: number): Match & { repeat: Repeat; implicit: boolean } {
    // optional "on the 15th" / "on the 15" / "on 15th"
    if (lw(k) === "on") {
      const off = lw(k + 1) === "the" ? 1 : 0;
      const dw = lw(k + 1 + off);
      const dm = dw !== null ? DAY_NUM.exec(dw) : null;
      if (dm && Number(dm[1]) >= 1 && Number(dm[1]) <= 31) {
        return { len: baseLen + 2 + off, repeat: { freq: "monthly", monthDay: Number(dm[1]) }, implicit: false };
      }
    }
    return { len: baseLen, repeat: { freq: "monthly", monthDay: parts(today)[2] }, implicit: true };
  }

  /** Offsets to try for optional leading prefix words, longest first. */
  function prefixOffsets(i: number, second: Set<string>): number[] {
    const w0 = lw(i);
    if (w0 === "due") return second.has(lw(i + 1) ?? "") ? [2, 1, 0] : [1, 0];
    if (w0 !== null && second.has(w0)) return [1, 0];
    return [0];
  }
  const DATE_PREFIX = new Set(["on", "by"]);
  const TIME_PREFIX = new Set(["at", "by"]);

  // --- main scan -----------------------------------------------------------
  for (let i = 0; i < words.length; i++) {
    if (words[i].consumed) continue;
    const w = words[i].lower;

    if (!result.repeat) {
      const r = matchRepeat(i);
      if (r && free(i, r.len)) {
        result.repeat = r.repeat;
        repeatImplicit = r.implicit;
        repeatToken = consume(i, r.len, "repeat", "", "");
        i += r.len - 1;
        continue;
      }
    }

    if (!result.dueDate) {
      let hit = false;
      for (const off of prefixOffsets(i, DATE_PREFIX)) {
        const d = matchDate(i + off);
        if (!d || !free(i, off + d.len)) continue;
        result.dueDate = d.date;
        consume(i, off + d.len, "date", d.date, dateDisplay(d.date, today));
        if (d.time && !result.dueTime) {
          result.dueTime = d.time;
          timeIsSoft = true;
        }
        i += off + d.len - 1;
        hit = true;
        break;
      }
      if (hit) continue;
    }

    if (!result.dueTime || timeIsSoft) {
      let hit = false;
      for (const off of prefixOffsets(i, TIME_PREFIX)) {
        const t = matchTime(i + off);
        if (!t || !free(i, off + t.len)) continue;
        result.dueTime = t.time;
        timeIsSoft = false;
        consume(i, off + t.len, "time", t.time, timeDisplay(t.time));
        i += off + t.len - 1;
        hit = true;
        break;
      }
      if (hit) continue;
    }

    if (w in PRIORITIES && result.priority === "none") {
      const p = PRIORITIES[w];
      result.priority = p;
      consume(i, 1, "priority", p, cap(p));
      continue;
    }

    if (w.length > 1 && w.startsWith("@")) {
      const member = findMember(w.slice(1), ctx);
      if (member) {
        consume(i, 1, "assignee", member.id, member.name);
        if (!result.assigneeIds.includes(member.id)) result.assigneeIds.push(member.id);
        continue;
      }
    }

    if (w.length > 1 && w.startsWith("#")) {
      const label = findLabel(words[i].core.slice(1), ctx);
      if (label) {
        consume(i, 1, "label", label.id, label.name);
        if (!result.labelIds.includes(label.id)) result.labelIds.push(label.id);
        continue;
      }
    }
  }

  // --- repeat post-processing ---------------------------------------------
  if (result.repeat && repeatToken) {
    const r = result.repeat;
    if (repeatImplicit && result.dueDate) {
      // "weekly on friday" / "monthly starting oct 20": anchor on the explicit date.
      if (r.freq === "weekly") r.weekdays = [weekdayOf(result.dueDate)];
      if (r.freq === "monthly") r.monthDay = parts(result.dueDate)[2];
    }
    if (!result.dueDate) result.dueDate = firstOccurrence(r, today);
    repeatToken.value = repeatValue(r);
    repeatToken.display = repeatDisplay(r);
  }

  tokens.sort((a, b) => a.start - b.start);

  // --- title -----------------------------------------------------------------
  // Remove token ranges; only tidy punctuation at the seams a removal created.
  let title = "";
  let cursor = 0;
  for (const t of [...tokens, { start: input.length, end: input.length }]) {
    let seg = input.slice(cursor, t.start);
    if (cursor > 0) {
      // "Buy milk tomorrow." -> "Buy milk."; "Call Lena, at 3pm, re" -> "Call Lena, re"
      const lead = /^\s*([,.;:!?])(?=\s|$)/.exec(seg);
      if (lead) {
        title = title.replace(/\s+$/, "");
        if (/[,;:]$/.test(title) && /[,;:]/.test(lead[1])) seg = seg.slice(lead[0].length);
        else if (title === "") seg = seg.slice(lead[0].length);
      }
    }
    title += seg + " ";
    cursor = t.end;
  }
  title = title.replace(/\s+/g, " ").trim();
  if (tokens.length && tokens[tokens.length - 1].end >= input.trimEnd().length - 1) title = title.replace(/\s*[,;:]$/, "");
  result.title = title || input.trim();
  return result;
}

// ---------------------------------------------------------------------------
// Helpers

function endOfMonth(today: string): string {
  const [y, m] = parts(today);
  return ymd(y, m, daysInMonth(y, m));
}

function to24(h: number, mm: string | undefined, meridiem: string): string | null {
  const m = mm === undefined ? 0 : Number(mm);
  if (h < 1 || h > 12 || m > 59) return null;
  const pm = meridiem.startsWith("p");
  const hour = (h % 12) + (pm ? 12 : 0);
  return `${pad(hour)}:${pad(m)}`;
}

function firstOccurrence(r: Repeat, today: string): string {
  switch (r.freq) {
    case "daily":
      return today;
    case "weekdays": {
      const dow = weekdayOf(today);
      return dow === 6 ? addDays(today, 2) : dow === 0 ? addDays(today, 1) : today;
    }
    case "weekly": {
      const days = r.weekdays?.length ? r.weekdays : [weekdayOf(today)];
      return days.map((d) => nextWeekday(today, d, false)).sort()[0];
    }
    case "monthly":
      return nextMonthDay(today, r.monthDay ?? parts(today)[2]);
  }
}

function repeatValue(r: Repeat): string {
  if (r.freq === "weekly") return `weekly:${(r.weekdays ?? []).join(",")}`;
  if (r.freq === "monthly") return `monthly:${r.monthDay}`;
  return r.freq;
}

function repeatDisplay(r: Repeat): string {
  if (r.freq === "daily") return "Every day";
  if (r.freq === "weekdays") return "Every weekday";
  if (r.freq === "weekly") {
    const names = (r.weekdays ?? []).map((d) => WD_SHORT[d]);
    return `Every ${names.length > 1 ? names.slice(0, -1).join(", ") + " & " + names[names.length - 1] : names[0]}`;
  }
  return `Every month on the ${ordinal(r.monthDay ?? 1)}`;
}

function dateDisplay(date: string, today: string): string {
  if (date === today) return "Today";
  if (date === addDays(today, 1)) return "Tomorrow";
  const [y, m, d] = parts(date);
  const base = `${WD_SHORT[weekdayOf(date)]}, ${MONTH_SHORT[m - 1]} ${d}`;
  return y === parts(today)[0] ? base : `${base}, ${y}`;
}

function timeDisplay(time: string): string {
  const [h, m] = time.split(":").map(Number);
  const h12 = h % 12 === 0 ? 12 : h % 12;
  const suffix = h < 12 ? "AM" : "PM";
  return m === 0 ? `${h12} ${suffix}` : `${h12}:${pad(m)} ${suffix}`;
}

function findMember(query: string, ctx: QuickAddContext) {
  const q = query.toLowerCase();
  const keysOf = (m: QuickAddContext["members"][number]) => {
    const name = m.name.trim().toLowerCase();
    const keys = [name.split(/\s+/)[0], name.replace(/\s+/g, "")];
    if (m.email) keys.push(m.email.toLowerCase().split("@")[0]);
    return keys.filter(Boolean);
  };
  const exact = ctx.members.filter((m) => keysOf(m).includes(q));
  if (exact.length === 1) return exact[0];
  if (exact.length > 1) return null; // two people share the name: don't guess
  if (q.length < 2) return null;
  const prefix = ctx.members.filter((m) => keysOf(m).some((k) => k.startsWith(q)));
  return prefix.length === 1 ? prefix[0] : null;
}

function findLabel(query: string, ctx: QuickAddContext) {
  const norm = (s: string) => s.toLowerCase().replace(/[\s_-]+/g, " ").trim();
  const raw = query.toLowerCase().trim();
  const exact = ctx.labels.find((l) => l.name.toLowerCase().trim() === raw);
  if (exact) return exact;
  const q = norm(query);
  const loose = ctx.labels.filter((l) => norm(l.name) === q);
  return loose.length === 1 ? loose[0] : null;
}
