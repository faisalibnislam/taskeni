import { describe, expect, it } from "vitest";
import { buildCalendar, escapeText, foldLine, utcStamp, type CalendarEvent } from "./ical";

const NOW = Date.UTC(2026, 9, 14, 12, 0, 0);
const ev = (over: Partial<CalendarEvent> = {}): CalendarEvent => ({
  uid: "task-1@taskeni",
  title: "Ship release",
  date: "2026-10-20",
  updatedAt: Date.UTC(2026, 9, 1, 8, 30, 15),
  ...over,
});
const octets = (s: string) => new TextEncoder().encode(s).length;
/** Unfold per RFC 5545 §3.1 and split into logical lines. */
const unfold = (ics: string) => ics.replace(/\r\n /g, "").split("\r\n").filter(Boolean);
const vevents = (ics: string) => unfold(ics).join("\n").split("BEGIN:VEVENT").slice(1);

describe("escaping and folding", () => {
  it("escapes backslash, semicolon, comma and newlines in TEXT", () => {
    expect(escapeText("a\\b;c,d\ne\r\nf")).toBe("a\\\\b\\;c\\,d\\ne\\nf");
    expect(escapeText("bell\u0007tab\t")).toBe("belltab\t");
  });

  it("does not fold a line of exactly 75 octets", () => {
    const line = "X".repeat(75);
    expect(foldLine(line)).toBe(line);
    expect(foldLine("X".repeat(76))).toBe("X".repeat(75) + "\r\n " + "X");
  });

  it("folds at 75 octets without splitting a 4-byte emoji", () => {
    // 73 ASCII + 🚀 (4 bytes) = 77 octets: the emoji would straddle the 75-octet boundary.
    const line = "A".repeat(73) + "🚀" + "B";
    const folded = foldLine(line);
    const physical = folded.split("\r\n");
    expect(physical[0]).toBe("A".repeat(73));
    expect(physical[1]).toBe(" 🚀B");
    for (const p of physical) expect(octets(p)).toBeLessThanOrEqual(75);
    expect(folded.replace(/\r\n /g, "")).toBe(line);
  });

  it("fits a 4-byte emoji ending exactly at octet 75", () => {
    const line = "A".repeat(71) + "🚀"; // 71 + 4 = 75
    expect(foldLine(line)).toBe(line);
  });

  it("keeps every physical line ≤ 75 octets for long multi-byte text", () => {
    const line = "DESCRIPTION:" + "Ünïcödé 日本語 🚀🎉 ".repeat(30);
    const physical = foldLine(line).split("\r\n");
    expect(physical.length).toBeGreaterThan(3);
    for (const p of physical) expect(octets(p)).toBeLessThanOrEqual(75);
    physical.slice(1).forEach((p) => expect(p.startsWith(" ")).toBe(true));
    expect(physical.map((p, i) => (i ? p.slice(1) : p)).join("")).toBe(line);
  });

  it("formats UTC stamps", () => {
    expect(utcStamp(Date.UTC(2026, 0, 2, 3, 4, 5))).toBe("20260102T030405Z");
  });
});

describe("buildCalendar", () => {
  it("emits the calendar header properties and CRLF everywhere", () => {
    const ics = buildCalendar({ name: "Taskeni, Launch", events: [ev()], now: NOW });
    expect(ics.startsWith("BEGIN:VCALENDAR\r\nPRODID:-//Taskeni//Tasks//EN\r\nVERSION:2.0\r\nCALSCALE:GREGORIAN\r\n")).toBe(true);
    expect(ics).toContain("\r\nX-WR-CALNAME:Taskeni\\, Launch\r\n");
    expect(ics).toContain("\r\nREFRESH-INTERVAL;VALUE=DURATION:PT1H\r\n");
    expect(ics).toContain("\r\nX-PUBLISHED-TTL:PT1H\r\n");
    expect(ics.endsWith("END:VCALENDAR\r\n")).toBe(true);
    expect(ics.replace(/\r\n/g, "")).not.toMatch(/[\r\n]/);
  });

  it("renders all-day events with VALUE=DATE and an exclusive next-day DTEND", () => {
    const [e] = vevents(buildCalendar({ name: "x", events: [ev({ date: "2026-12-31" })], now: NOW }));
    expect(e).toContain("DTSTART;VALUE=DATE:20261231");
    expect(e).toContain("DTEND;VALUE=DATE:20270101");
    expect(e).toContain("DTSTAMP:20261014T120000Z");
    expect(e).toContain("LAST-MODIFIED:20261001T083015Z");
    expect(e).toContain("STATUS:CONFIRMED");
  });

  it("renders timed events as floating local time with a 30 minute default", () => {
    const [e] = vevents(buildCalendar({ name: "x", events: [ev({ time: "09:15" })], now: NOW }));
    expect(e).toContain("\nDTSTART:20261020T091500\n");
    expect(e).toContain("\nDTEND:20261020T094500\n");
    expect(e).not.toContain("VALUE=DATE");
    expect(e).not.toMatch(/DTSTART:\d{8}T\d{6}Z/);
  });

  it("anchors timed events to a TZID without a VTIMEZONE, rolling over midnight", () => {
    const ics = buildCalendar({ name: "x", events: [ev({ time: "23:30", timeZone: "America/New_York", durationMinutes: 90 })], now: NOW });
    const [e] = vevents(ics);
    expect(e).toContain("DTSTART;TZID=America/New_York:20261020T233000");
    expect(e).toContain("DTEND;TZID=America/New_York:20261021T010000");
    expect(ics).not.toContain("VTIMEZONE");
  });

  it("falls back to floating time for an invalid zone and all-day for a bad time", () => {
    const [a, b] = vevents(buildCalendar({ name: "x", events: [ev({ time: "10:00", timeZone: "Mars/Olympus" }), ev({ uid: "t2", time: "25:99" })], now: NOW }));
    expect(a).toContain("\nDTSTART:20261020T100000\n");
    expect(b).toContain("DTSTART;VALUE=DATE:20261020");
  });

  it("prefixes done tasks with a check mark and keeps STATUS:CONFIRMED", () => {
    const [e] = vevents(buildCalendar({ name: "x", events: [ev({ done: true })], now: NOW }));
    expect(e).toContain("SUMMARY:✓ Ship release");
    expect(e).toContain("STATUS:CONFIRMED");
    expect(e).not.toContain("COMPLETED");
  });

  it("escapes summary and description and includes the URL", () => {
    const [e] = vevents(
      buildCalendar({ name: "x", events: [ev({ title: "Fix a;b,c\\d", description: "Line 1\nLine 2", url: "https://taskeni.app/t/LCH-1" })], now: NOW }),
    );
    expect(e).toContain("SUMMARY:Fix a\\;b\\,c\\\\d");
    expect(e).toContain("DESCRIPTION:Line 1\\nLine 2");
    expect(e).toContain("URL:https://taskeni.app/t/LCH-1");
  });

  it("folds long emoji-laden descriptions in the full document", () => {
    const ics = buildCalendar({ name: "x", events: [ev({ description: "🎉".repeat(60) + " done" })], now: NOW });
    for (const line of ics.split("\r\n")) expect(octets(line)).toBeLessThanOrEqual(75);
    expect(unfold(ics).find((l) => l.startsWith("DESCRIPTION:"))).toBe("DESCRIPTION:" + "🎉".repeat(60) + " done");
  });

  it("keeps UIDs unique, suffixing duplicates", () => {
    const ics = buildCalendar({ name: "x", events: [ev({ uid: "a" }), ev({ uid: "b" }), ev({ uid: "a" }), ev({ uid: "a" })], now: NOW });
    const uids = unfold(ics).filter((l) => l.startsWith("UID:"));
    expect(uids).toEqual(["UID:a", "UID:b", "UID:a-2", "UID:a-3"]);
    expect(new Set(uids).size).toBe(uids.length);
  });

  it("skips events with an invalid date and balances BEGIN/END", () => {
    const ics = buildCalendar({ name: "x", events: [ev({ uid: "ok" }), ev({ uid: "bad", date: "2026-02-30" }), ev({ uid: "worse", date: "soon" })], now: NOW });
    const lines = unfold(ics);
    expect(lines.filter((l) => l === "BEGIN:VEVENT")).toHaveLength(1);
    expect(lines.filter((l) => l === "END:VEVENT")).toHaveLength(1);
    expect(lines).toContain("UID:ok");
  });

  it("produces a valid empty calendar", () => {
    const ics = buildCalendar({ name: "Empty", events: [], now: NOW });
    expect(ics).not.toContain("VEVENT");
    expect(unfold(ics)[0]).toBe("BEGIN:VCALENDAR");
  });
});
