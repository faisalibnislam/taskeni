import { describe, expect, test } from "vitest";
import { cleanStaleDays, DAY, daysInList, enteredListAt, isIdle, isUntouched, leaveList, staleChip } from "./stale";

const NOW = Date.parse("2026-11-05T12:00:00Z");

describe("stale-work signals", () => {
  test("entry time falls back to updatedAt, then createdAt", () => {
    expect(enteredListAt({ listEnteredAt: 5, updatedAt: 4, createdAt: 3 })).toBe(5);
    expect(enteredListAt({ updatedAt: 4, createdAt: 3 })).toBe(4);
    expect(enteredListAt({ createdAt: 3 })).toBe(3);
    expect(daysInList({ listEnteredAt: NOW - 9.5 * DAY }, NOW)).toBe(9);
  });

  test("leaving a list adds the stay to listTime and starts a new one", () => {
    const t = { listId: "l1", listEnteredAt: NOW - 2 * DAY, listTime: { l1: DAY, l0: 3 * DAY } };
    expect(leaveList(t, NOW)).toEqual({ listEnteredAt: NOW, listTime: { l1: 3 * DAY, l0: 3 * DAY } });
    // An unknown start (rows from before listEnteredAt) records nothing.
    expect(leaveList({ listId: "l1", updatedAt: NOW - DAY }, NOW)).toEqual({ listEnteredAt: NOW, listTime: {} });
    // A task without a list (just created) has nothing to record.
    expect(leaveList({ listId: "", listEnteredAt: NOW - DAY }, NOW).listTime).toEqual({});
  });

  test("the threshold is whole days from 1 to 365, or off", () => {
    expect(cleanStaleDays(5)).toBe(5);
    expect(cleanStaleDays("3")).toBe(3);
    expect(cleanStaleDays(2.6)).toBe(3);
    expect(cleanStaleDays(0)).toBeNull();
    expect(cleanStaleDays(-4)).toBeNull();
    expect(cleanStaleDays("x")).toBeNull();
    expect(cleanStaleDays(null)).toBeNull();
    expect(cleanStaleDays(9999)).toBe(365);
  });

  test("the chip shows once a task has sat longer than its list's threshold", () => {
    const review = { name: "Review", staleDays: 5 };
    expect(staleChip({ listEnteredAt: NOW - 9 * DAY }, review, NOW)).toBe("9d in Review");
    expect(staleChip({ listEnteredAt: NOW - 4 * DAY }, review, NOW)).toBeNull();
    expect(staleChip({ listEnteredAt: NOW - 9 * DAY, done: true }, review, NOW)).toBeNull();
    expect(staleChip({ listEnteredAt: NOW - 9 * DAY }, { name: "Review", staleDays: null }, NOW)).toBeNull();
    expect(isIdle({ listEnteredAt: NOW - 9 * DAY }, 5, NOW)).toBe(true);
  });

  test("cards fade after max(threshold, 7) untouched days, never when done", () => {
    expect(isUntouched({ updatedAt: NOW - 6 * DAY }, 2, NOW)).toBe(false);
    expect(isUntouched({ updatedAt: NOW - 8 * DAY }, 2, NOW)).toBe(true);
    expect(isUntouched({ updatedAt: NOW - 8 * DAY }, 10, NOW)).toBe(false);
    expect(isUntouched({ updatedAt: NOW - 30 * DAY, done: true }, 2, NOW)).toBe(false);
    expect(isUntouched({ updatedAt: NOW - 30 * DAY }, null, NOW)).toBe(false);
  });
});
