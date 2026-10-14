/**
 * iCalendar (RFC 5545) feed builder for task due dates.
 *
 * Output is a single VCALENDAR suitable for a subscription URL (Google Calendar, Apple
 * Calendar, Outlook). Tasks with only a due date become all-day events; tasks with a due
 * time become timed events, anchored to the workspace time zone when one is given.
 */

export type CalendarEvent = {
  uid: string;
  title: string;
  description?: string | null;
  url?: string | null;
  /** 'YYYY-MM-DD' */
  date: string;
  /** 'HH:MM' (24h). Omit for an all-day event. */
  time?: string | null;
  /** IANA zone, e.g. 'America/New_York'. Omit for floating local time. */
  timeZone?: string | null;
  /** Length of a timed event, default 30. */
  durationMinutes?: number | null;
  done?: boolean;
  /** ms since epoch */
  updatedAt: number;
};

export const ICAL_PRODID = "-//Taskeni//Tasks//EN";
const CRLF = "\r\n";
const MAX_OCTETS = 75;

/* ───────────────────────── value encoding ───────────────────────── */

/** Escape a TEXT value (RFC 5545 §3.3.11): backslash, semicolon, comma, newlines. */
export function escapeText(s: string): string {
  return s
    .replace(/\\/g, "\\\\")
    .replace(/;/g, "\\;")
    .replace(/,/g, "\\,")
    .replace(/\r\n|\r|\n/g, "\\n")
    // Other control characters are not allowed in TEXT (tab is).
    .replace(/[\u0000-\u0008\u000B-\u001F\u007F]/g, "");
}

const utf8Len = (cp: number) => (cp < 0x80 ? 1 : cp < 0x800 ? 2 : cp < 0x10000 ? 3 : 4);

/**
 * Fold a content line so no physical line exceeds 75 octets (RFC 5545 §3.1). Continuation
 * lines start with a single space, which counts toward their 75. Splits only between code
 * points, so a multi-byte UTF-8 sequence (emoji, accented letters) is never cut in half.
 */
export function foldLine(line: string): string {
  const parts: string[] = [];
  let cur = "";
  let octets = 0;
  let limit = MAX_OCTETS;
  for (const ch of line) {
    const n = utf8Len(ch.codePointAt(0)!);
    if (octets + n > limit) {
      parts.push(cur);
      cur = "";
      octets = 0;
      limit = MAX_OCTETS - 1; // room for the leading space
    }
    cur += ch;
    octets += n;
  }
  parts.push(cur);
  return parts.join(CRLF + " ");
}

const pad = (n: number, w = 2) => String(n).padStart(w, "0");

/** ms → "YYYYMMDDTHHMMSSZ" (UTC). */
export function utcStamp(ms: number): string {
  const d = new Date(ms);
  return `${d.getUTCFullYear()}${pad(d.getUTCMonth() + 1)}${pad(d.getUTCDate())}T${pad(d.getUTCHours())}${pad(d.getUTCMinutes())}${pad(d.getUTCSeconds())}Z`;
}

function parseISODate(s: string): { y: number; m: number; d: number } | null {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(s || "");
  if (!m) return null;
  const y = +m[1], mo = +m[2], d = +m[3];
  const check = new Date(Date.UTC(y, mo - 1, d));
  if (check.getUTCFullYear() !== y || check.getUTCMonth() !== mo - 1 || check.getUTCDate() !== d) return null;
  return { y, m: mo, d };
}

function parseHHMM(s: string | null | undefined): { h: number; min: number } | null {
  const m = /^(\d{1,2}):(\d{2})$/.exec(s || "");
  if (!m) return null;
  const h = +m[1], min = +m[2];
  return h <= 23 && min <= 59 ? { h, min } : null;
}

function validZone(tz: string | null | undefined): string | null {
  if (!tz) return null;
  try {
    new Intl.DateTimeFormat("en-US", { timeZone: tz });
    return tz;
  } catch {
    return null;
  }
}

/** Wall-clock arithmetic on a naive local date-time (no zone math needed for DTEND). */
function localStamp(y: number, mo: number, d: number, h: number, min: number, addMinutes = 0): string {
  const t = new Date(Date.UTC(y, mo - 1, d, h, min) + addMinutes * 60_000);
  return `${t.getUTCFullYear()}${pad(t.getUTCMonth() + 1)}${pad(t.getUTCDate())}T${pad(t.getUTCHours())}${pad(t.getUTCMinutes())}00`;
}

function dateStamp(y: number, mo: number, d: number, addDays = 0): string {
  const t = new Date(Date.UTC(y, mo - 1, d + addDays));
  return `${t.getUTCFullYear()}${pad(t.getUTCMonth() + 1)}${pad(t.getUTCDate())}`;
}

/* ───────────────────────── calendar ───────────────────────── */

function eventLines(ev: CalendarEvent, uid: string, dtstamp: string): string[] | null {
  const date = parseISODate(ev.date);
  if (!date) return null;
  const out: string[] = ["BEGIN:VEVENT", `UID:${uid}`, `DTSTAMP:${dtstamp}`];
  const time = parseHHMM(ev.time);
  if (!time) {
    out.push(`DTSTART;VALUE=DATE:${dateStamp(date.y, date.m, date.d)}`);
    out.push(`DTEND;VALUE=DATE:${dateStamp(date.y, date.m, date.d, 1)}`);
    out.push("TRANSP:TRANSPARENT"); // an all-day due date shouldn't block the whole day
  } else {
    const dur = ev.durationMinutes != null && ev.durationMinutes > 0 ? Math.round(ev.durationMinutes) : 30;
    const start = localStamp(date.y, date.m, date.d, time.h, time.min);
    const end = localStamp(date.y, date.m, date.d, time.h, time.min, dur);
    const tz = validZone(ev.timeZone);
    if (tz) {
      // No VTIMEZONE component: Google Calendar, Apple Calendar and Outlook all resolve IANA
      // TZIDs (e.g. "America/New_York") from their own tz database, and a hand-built
      // VTIMEZONE with stale DST rules is worse than none.
      out.push(`DTSTART;TZID=${tz}:${start}`, `DTEND;TZID=${tz}:${end}`);
    } else {
      // Floating time: shown at the same wall-clock time in every zone.
      out.push(`DTSTART:${start}`, `DTEND:${end}`);
    }
  }
  out.push(`SUMMARY:${escapeText((ev.done ? "✓ " : "") + (ev.title || "Untitled task"))}`);
  if (ev.description) out.push(`DESCRIPTION:${escapeText(ev.description)}`);
  if (ev.url) out.push(`URL:${ev.url.replace(/[\r\n]/g, "")}`);
  out.push("STATUS:CONFIRMED");
  out.push(`LAST-MODIFIED:${utcStamp(ev.updatedAt)}`);
  out.push("END:VEVENT");
  return out;
}

/**
 * Build a VCALENDAR document. Events with an invalid date are skipped; duplicate UIDs get a
 * numeric suffix so every VEVENT in the feed stays unique (RFC 5545 §3.8.4.7).
 */
export function buildCalendar({ name, events, now }: { name: string; events: CalendarEvent[]; now: number }): string {
  const lines: string[] = [
    "BEGIN:VCALENDAR",
    `PRODID:${ICAL_PRODID}`,
    "VERSION:2.0",
    "CALSCALE:GREGORIAN",
    "METHOD:PUBLISH",
    `X-WR-CALNAME:${escapeText(name)}`,
    "REFRESH-INTERVAL;VALUE=DURATION:PT1H",
    "X-PUBLISHED-TTL:PT1H",
  ];
  const dtstamp = utcStamp(now);
  const seen = new Set<string>();
  for (const ev of events) {
    const base = String(ev.uid || "").replace(/[\r\n]/g, "") || "task";
    let uid = base;
    for (let n = 2; seen.has(uid); n++) uid = `${base}-${n}`;
    const ls = eventLines(ev, uid, dtstamp);
    if (!ls) continue;
    seen.add(uid);
    lines.push(...ls);
  }
  lines.push("END:VCALENDAR");
  return lines.map(foldLine).join(CRLF) + CRLF;
}
