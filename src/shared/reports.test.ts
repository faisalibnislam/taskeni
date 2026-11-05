import { describe, expect, test } from "vitest";
import { columnCsvRows, computeReport, quantile, reportCsvRows, reportWeeks, timeInColumns, type ReportTask } from "./reports";

const at = (iso: string) => Date.parse(iso + "Z");
const NOW = at("2026-10-15T12:00:00");

describe("reports math", () => {
  test("quantiles interpolate between the closest ranks", () => {
    const xs = [7, 1, 2, 3, 4, 5, 6, 8, 9, 10];
    expect(quantile(xs, 0.5)).toBe(5.5);
    expect(quantile(xs, 0.85)).toBeCloseTo(8.65);
    expect(quantile([3], 0.85)).toBe(3);
    expect(quantile([], 0.5)).toBeNull();
  });

  test("weeks are 7-day buckets ending today in the workspace's time zone", () => {
    expect(reportWeeks(NOW, "UTC", 4)).toEqual([
      { start: "2026-09-18", end: "2026-09-24" },
      { start: "2026-09-25", end: "2026-10-01" },
      { start: "2026-10-02", end: "2026-10-08" },
      { start: "2026-10-09", end: "2026-10-15" },
    ]);
    // 23:30 UTC on the 15th is already the 16th in Singapore.
    expect(reportWeeks(at("2026-10-15T23:30:00"), "Asia/Singapore", 4).at(-1)!.end).toBe("2026-10-16");
  });

  const base = { done: false, completedAt: null, dueDate: null } as const;
  const fixture: ReportTask[] = [
    // Completed: cycle time from startedAt, else the start date, else createdAt.
    { ...base, createdAt: at("2026-10-01T09:00:00"), startedAt: at("2026-10-10T00:00:00"), done: true, completedAt: at("2026-10-12T00:00:00") }, // 2 days
    { ...base, createdAt: at("2026-10-05T09:00:00"), startDate: "2026-10-06", done: true, completedAt: at("2026-10-13T00:00:00") }, // 7 days
    { ...base, createdAt: at("2026-10-11T00:00:00"), done: true, completedAt: at("2026-10-15T00:00:00") }, // 4 days
    { ...base, createdAt: at("2026-09-01T00:00:00"), startedAt: at("2026-09-20T00:00:00"), done: true, completedAt: at("2026-09-22T00:00:00") }, // week 1
    { ...base, createdAt: at("2026-09-01T00:00:00"), done: true, completedAt: at("2026-10-12T00:00:00"), deletedAt: at("2026-10-13T00:00:00") }, // deleted
    // Overdue trend.
    { ...base, createdAt: at("2026-09-01T00:00:00"), dueDate: "2026-09-20" }, // open, overdue every week
    { ...base, createdAt: at("2026-09-01T00:00:00"), dueDate: "2026-09-30", done: true, completedAt: at("2026-10-05T10:00:00") }, // overdue at the end of week 2 only
    { ...base, createdAt: at("2026-10-10T00:00:00"), dueDate: "2026-10-01" }, // created already late: week 4 only
    { ...base, createdAt: at("2026-09-01T00:00:00"), dueDate: "2026-09-01", deletedAt: at("2026-10-01T00:00:00") }, // deleted
    { ...base, createdAt: at("2026-09-01T00:00:00"), dueDate: "2026-09-10", archived: true, archivedAt: at("2026-10-03T00:00:00") }, // archived in week 3
  ];

  test("cycle time, throughput, and the overdue trend on a small fixture", () => {
    const r = computeReport(fixture, { now: NOW, tz: "UTC", weeks: 4 });
    expect(r.throughput).toEqual([1, 0, 1, 3]); // the late task finished on Oct 5 counts too
    expect(r.cycle[3]).toEqual({ median: 4, p85: 6.1, count: 3 });
    expect(r.cycle[0]).toEqual({ median: 2, p85: 2, count: 1 });
    expect(r.cycle[1]).toEqual({ median: null, p85: null, count: 0 });
    expect(r.overdue).toEqual([2, 3, 1, 2]);
  });

  test("CSV rows per chart", () => {
    const r = computeReport(fixture, { now: NOW, tz: "UTC", weeks: 4 });
    expect(reportCsvRows(r, "cycle")[4]).toEqual(["2026-10-09", "2026-10-15", 3, 4, 6.1]);
    expect(reportCsvRows(r, "throughput")[0]).toEqual(["Week start", "Week end", "Tasks completed"]);
    expect(reportCsvRows(r, "overdue").slice(1).map((x) => x[2])).toEqual([2, 3, 1, 2]);
  });

  test("time in each column: average days per list for tasks completed in the period", () => {
    const D = 86400e3;
    const lists = new Map([
      ["todo", { name: "To do", rank: 0 }], ["doing", { name: "Doing", rank: 1 }], ["review", { name: "Review", rank: 2 }],
      ["review2", { name: "review ", rank: 2 }], ["done", { name: "Done", rank: 3 }],
    ]);
    const done = (listTime: Record<string, number>, extra: Partial<ReportTask> = {}): ReportTask => ({
      createdAt: at("2026-09-01T00:00:00"), done: true, completedAt: at("2026-10-12T00:00:00"), listTime, ...extra,
    });
    const rows = timeInColumns([
      done({ todo: 1 * D, doing: 2 * D, review: 1 * D }, { listId: "done", listEnteredAt: at("2026-10-12T00:00:00") }),
      // Completed in Review without moving: the final stay counts until completion.
      done({ doing: 4 * D }, { listId: "review", listEnteredAt: at("2026-10-09T00:00:00") }),
      // Two lists named Review on different boards are one row; the task counts once.
      done({ review2: 1 * D, review: 1 * D }),
      done({ doing: 100 * D }, { completedAt: at("2026-08-01T00:00:00") }), // outside the period
      done({ doing: 100 * D }, { deletedAt: at("2026-10-13T00:00:00") }), // deleted
      { createdAt: at("2026-09-01T00:00:00"), done: false, listTime: { doing: 50 * D } }, // still open
      done({ gone: 5 * D }), // a list that no longer exists
    ], lists, { now: NOW, tz: "UTC", weeks: 4 });
    expect(rows).toEqual([
      { name: "To do", avgDays: 1, tasks: 1 },
      { name: "Doing", avgDays: 3, tasks: 2 },
      { name: "Review", avgDays: 2, tasks: 3 },
    ]);
    expect(columnCsvRows(rows)[2]).toEqual(["Doing", 3, 2]);
  });
});
