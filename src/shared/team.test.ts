import { describe, expect, test } from "vitest";
import { bandOf, bandReason, boardStatus, byUrgency, loadOf, rankPeople, type TeamTask } from "./team";

// Thursday 29 October 2026, noon UTC.
const NOW = Date.parse("2026-10-29T12:00:00Z");
const DAY = 86400e3;
const iso = (daysAgo: number) => new Date(NOW - daysAgo * DAY).toISOString().slice(0, 10);

/** A task for `who`, due `due` days ago; `finished` days ago (null = still open). */
const task = (who: string, due: number | null, finished: number | null, extra: Partial<TeamTask> = {}): TeamTask => ({
  assigneeIds: [who], dueDate: due === null ? null : iso(due), done: finished !== null,
  completedAt: finished === null ? null : NOW - finished * DAY, ...extra,
});
const rank = (tasks: TeamTask[], days = 30, tz = "UTC") => rankPeople(tasks, ["ana", "ben"], { now: NOW, tz, days });
const ana = (tasks: TeamTask[], days?: number, tz?: string) => rank(tasks, days, tz).find((r) => r.userId === "ana")!;

describe("track record", () => {
  test("doing great: 90% or more on time and nothing overdue", () => {
    const tasks = Array.from({ length: 10 }, (_, i) => task("ana", i + 2, i + 3));
    const r = ana(tasks);
    expect([r.due, r.onTime, r.late, r.overdueNow, r.band]).toEqual([10, 10, 0, 0, "great"]);
  });

  test("one overdue task keeps a perfect record from Doing great", () => {
    const tasks = Array.from({ length: 10 }, (_, i) => task("ana", i + 2, i + 3)).concat([task("ana", 40, null)]);
    expect(ana(tasks).band).toBe("track");
  });

  test("needs support: under 60% on time, or 3 or more overdue now", () => {
    const late = Array.from({ length: 5 }, (_, i) => task("ana", i + 5, i + 1)); // all finished after the due date
    expect(ana(late)).toMatchObject({ due: 5, onTime: 0, late: 5, band: "support" });
    const good = Array.from({ length: 8 }, (_, i) => task("ana", i + 2, i + 3));
    const piled = good.concat([task("ana", 60, null), task("ana", 70, null), task("ana", 80, null)]);
    expect(ana(piled)).toMatchObject({ onTime: 8, overdueNow: 3, band: "support" });
  });

  test("finished late counts against on time but isn't a missed deadline", () => {
    const r = ana([task("ana", 10, 5), task("ana", 3, null)]);
    expect([r.late, r.missed, r.overdueNow]).toEqual([1, 1, 1]);
  });

  test("fewer than 5 due is not enough to judge; undated work doesn't count", () => {
    const tasks = [task("ana", 2, 3), task("ana", 4, 5), task("ana", 6, 7), task("ana", 8, 9)]
      .concat(Array.from({ length: 6 }, () => task("ana", null, 1)));
    expect(ana(tasks)).toMatchObject({ due: 4, done: 10, band: "new" });
  });

  test("only work due in the period up to yesterday counts", () => {
    const tasks = [task("ana", 0, null), task("ana", -3, null), task("ana", 31, 40), task("ana", 29, 30)];
    expect(ana(tasks).due).toBe(1);
    expect(ana(tasks, 90).due).toBe(2);
  });

  test("on time is judged on the workspace's calendar day", () => {
    // Due 28 October; finished 28 October at 23:30 in Los Angeles (06:30 UTC on the 29th).
    const t: TeamTask = { assigneeIds: ["ana"], dueDate: "2026-10-28", done: true, completedAt: Date.parse("2026-10-29T06:30:00Z") };
    expect(ana([t], 30, "America/Los_Angeles").onTime).toBe(1);
    expect(ana([t], 30, "UTC").late).toBe(1);
  });

  test("time logged against estimates, only on finished work with both", () => {
    const tasks = [
      task("ana", 3, 4, { estimate: 60, timeLogs: [{ userId: "ana", minutes: 90, at: NOW }, { userId: "ben", minutes: 30, at: NOW }] }),
      task("ana", 3, 4, { estimate: 120 }), // no time logged: left out
      task("ana", 3, null, { estimate: 60, timeLogs: [{ userId: "ana", minutes: 60, at: NOW }] }), // still open: left out
    ];
    expect(ana(tasks)).toMatchObject({ estimated: 60, logged: 90 });
  });

  test("archived and deleted tasks are ignored; shared tasks count for everyone on them", () => {
    const tasks = [task("ana", 3, null, { archived: true }), task("ana", 3, null, { deletedAt: NOW }), { ...task("ana", 3, null), assigneeIds: ["ana", "ben"] }];
    const [a, b] = rank(tasks);
    expect([a.overdueNow, b.overdueNow]).toEqual([1, 1]);
  });

  test("the reason line and the urgency order", () => {
    expect(bandReason({ band: "track", due: 10, onTime: 8, overdueNow: 1 })).toBe("80% on time · 1 overdue now");
    expect(bandReason({ band: "new", due: 0, onTime: 0, overdueNow: 0 })).toBe("Nothing due yet");
    const rs = [bandOf(10, 0.95, 0), bandOf(2, 1, 0), bandOf(10, 0.3, 0), bandOf(10, 0.8, 1)]
      .map((band, i) => ({ userId: String(i), band, overdueNow: 0, rate: 0.5 }) as never);
    expect((rs as { band: string }[]).sort(byUrgency as never).map((r) => r.band)).toEqual(["support", "track", "great", "new"]);
  });
});

describe("board health and load", () => {
  test("at risk, needs attention, on track", () => {
    expect(boardStatus({ open: 5, overdue: 2, doneRecent: 4, unassigned: 0 })).toBe("risk");
    expect(boardStatus({ open: 20, overdue: 3, doneRecent: 0, unassigned: 0 })).toBe("risk");
    expect(boardStatus({ open: 20, overdue: 3, doneRecent: 6, unassigned: 0 })).toBe("attention");
    expect(boardStatus({ open: 6, overdue: 0, doneRecent: 0, unassigned: 0 })).toBe("attention");
    expect(boardStatus({ open: 6, overdue: 0, doneRecent: 3, unassigned: 1 })).toBe("good");
  });
  test("high load and room", () => {
    expect(loadOf(12, 6)).toBe("high");
    expect(loadOf(8, 6)).toBe(null);
    expect(loadOf(2, 6)).toBe("room");
  });
});
