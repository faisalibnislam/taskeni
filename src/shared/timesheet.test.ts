import { describe, expect, test } from "vitest";
import { cleanTimeLogs, computeTimesheet, hours, loggedBetween, timesheetCsvRows, timesheetEntryCsvRows, weekStart } from "./timesheet";

const at = (iso: string, h = 12) => Date.parse(iso + "T" + String(h).padStart(2, "0") + ":00:00Z");

describe("weeks", () => {
  test("start on the Monday on or before the date", () => {
    expect(weekStart("2026-11-05")).toBe("2026-11-02"); // Thursday
    expect(weekStart("2026-11-02")).toBe("2026-11-02"); // Monday
    expect(weekStart("2026-11-08")).toBe("2026-11-02"); // Sunday
  });
});

describe("cleanTimeLogs", () => {
  test("keeps the fields it finds, rounds minutes, keeps billable only when true", () => {
    expect(cleanTimeLogs([{ id: "a", userId: "u", minutes: 30.4, at: 1, note: "kept" }, { id: "b", minutes: -5, billable: "yes" }, null, "x", [1], { id: "c", minutes: 15, billable: true }])).toEqual([
      { id: "a", userId: "u", minutes: 30, at: 1, note: "kept" },
      { id: "b", minutes: 0 },
      { id: "c", minutes: 15, billable: true },
    ]);
    expect(cleanTimeLogs(undefined)).toEqual([]);
    expect(cleanTimeLogs([{ id: "d", minutes: 10, billable: false }])).toEqual([{ id: "d", minutes: 10 }]);
  });
});

describe("computeTimesheet", () => {
  const tasks = [
    { id: "t1", key: "TSK-1", title: "Design", boardId: "b", estimate: 240, timeLogs: [
      { id: "l1", userId: "ana", minutes: 90, at: at("2026-11-02"), billable: true },
      { id: "l2", userId: "ben", minutes: 30, at: at("2026-11-04") },
      { id: "l0", userId: "ana", minutes: 60, at: at("2026-10-30") }, // the week before: counts toward logged only
    ] },
    { id: "t2", key: "TSK-2", title: "Build", boardId: "b", estimate: null, timeLogs: [{ id: "l3", userId: "ana", minutes: 45, at: at("2026-11-08", 22) }] },
    { id: "t3", key: "TSK-3", title: "Nothing this week", boardId: "b", timeLogs: [] },
  ];

  test("people × days with row and column totals and billable", () => {
    const s = computeTimesheet(tasks, { start: "2026-11-02", tz: "UTC", people: ["cy"] });
    expect(s.days).toEqual(["2026-11-02", "2026-11-03", "2026-11-04", "2026-11-05", "2026-11-06", "2026-11-07", "2026-11-08"]);
    expect(s.people.map((p) => [p.userId, p.minutes, p.total, p.billable])).toEqual([
      ["ana", [90, 0, 0, 0, 0, 0, 45], 135, 90],
      ["ben", [0, 0, 30, 0, 0, 0, 0], 30, 0],
      ["cy", [0, 0, 0, 0, 0, 0, 0], 0, 0],
    ]);
    expect(s.dayTotals).toEqual([90, 0, 30, 0, 0, 0, 45]);
    expect([s.total, s.billable]).toEqual([165, 90]);
    expect(s.entries.map((e) => e.id)).toEqual(["l1", "l2", "l3"]);
  });

  test("estimate against actual per task, busiest first", () => {
    const s = computeTimesheet(tasks, { start: "2026-11-02", tz: "UTC" });
    expect(s.tasks).toEqual([
      { id: "t1", key: "TSK-1", title: "Design", boardId: "b", estimate: 240, logged: 180, week: 120, billable: 90 },
      { id: "t2", key: "TSK-2", title: "Build", boardId: "b", estimate: null, logged: 45, week: 45, billable: 0 },
    ]);
  });

  test("days follow the workspace's time zone", () => {
    // Sunday 22:00 UTC is Monday morning in Tokyo, so it falls in the next week there.
    const s = computeTimesheet(tasks, { start: "2026-11-02", tz: "Asia/Tokyo" });
    expect(s.total).toBe(120);
    const next = computeTimesheet(tasks, { start: "2026-11-09", tz: "Asia/Tokyo" });
    expect(next.people.map((p) => [p.userId, p.minutes[0]])).toEqual([["ana", 45]]);
  });

  test("CSV rows in hours", () => {
    const s = computeTimesheet(tasks, { start: "2026-11-02", tz: "UTC" });
    const rows = timesheetCsvRows(s, (id) => id.toUpperCase());
    expect(rows[0]).toEqual(["Person", ...s.days, "Total hours", "Billable hours"]);
    expect(rows[1]).toEqual(["ANA", 1.5, 0, 0, 0, 0, 0, 0.8, 2.3, 1.5]);
    expect(rows[rows.length - 1]).toEqual(["Total", 1.5, 0, 0.5, 0, 0, 0, 0.8, 2.8, 1.5]);
    const detail = timesheetEntryCsvRows(s, (id) => id, (id) => tasks.find((t) => t.id === id));
    expect(detail[1]).toEqual(["2026-11-02", "ana", "TSK-1", "Design", 1.5, "Yes"]);
    expect(hours(20)).toBe(0.3);
  });
});

describe("loggedBetween", () => {
  test("sums a window", () => {
    const t = [{ timeLogs: [{ minutes: 60, at: 10, billable: true }, { minutes: 30, at: 20 }, { minutes: 15, at: 30 }] }];
    expect(loggedBetween(t, 10, 30)).toEqual({ total: 90, billable: 60 });
  });
});
