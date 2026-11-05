import { describe, expect, test } from "vitest";
import { isISODate, isSnoozed, nextMonday, parseSnoozeDate, snoozePicks, snoozeProblem } from "./snooze";

const TODAY = "2026-11-05"; // a Thursday

describe("snooze", () => {
  test("a task is hidden while its snooze date is after today", () => {
    expect(isSnoozed({ snoozedUntil: "2026-11-06" }, TODAY)).toBe(true);
    expect(isSnoozed({ snoozedUntil: TODAY }, TODAY)).toBe(false);
    expect(isSnoozed({ snoozedUntil: "2026-11-01" }, TODAY)).toBe(false);
    expect(isSnoozed({ snoozedUntil: null }, TODAY)).toBe(false);
    expect(isSnoozed({}, TODAY)).toBe(false);
  });

  test("quick picks: tomorrow, next Monday, next month", () => {
    expect(snoozePicks(TODAY)).toEqual([
      { label: "Tomorrow", date: "2026-11-06" },
      { label: "Next Monday", date: "2026-11-09" },
      { label: "Next month", date: "2026-12-05" },
    ]);
    expect(nextMonday("2026-11-09")).toBe("2026-11-16"); // on a Monday, the one after
    expect(snoozePicks("2027-01-31")[2].date).toBe("2027-02-28");
  });

  test("typed dates read like quick add, and must be after today", () => {
    expect(parseSnoozeDate("2026-12-03", TODAY)).toBe("2026-12-03");
    expect(parseSnoozeDate("tomorrow", TODAY)).toBe("2026-11-06");
    expect(parseSnoozeDate("next week", TODAY)).not.toBeNull();
    expect(parseSnoozeDate("yesterday", TODAY)).toBeNull();
    expect(parseSnoozeDate("2026-11-01", TODAY)).toBeNull();
    expect(parseSnoozeDate("banana", TODAY)).toBeNull();
    expect(parseSnoozeDate("", TODAY)).toBeNull();
  });

  test("the server accepts null or a real date up to two years out", () => {
    expect(snoozeProblem(null, TODAY)).toBeNull();
    expect(snoozeProblem("2026-12-01", TODAY)).toBeNull();
    expect(snoozeProblem("2026-02-30", TODAY)).toMatch(/Pick a date/);
    expect(snoozeProblem(12, TODAY)).toMatch(/Pick a date/);
    expect(snoozeProblem("2030-01-01", TODAY)).toMatch(/two years/);
    expect(isISODate("2026-11-05")).toBe(true);
  });
});
