import { describe, expect, test } from "vitest";
import { enumerateOccurrences, summarizeRule, dueStatus, dueLabel, addMonthsClamped, isClampedDate, canSeeBoardWith, labelNameProblem, nextLabelTone, LABEL_TONES, BOARD_TEMPLATES } from "./core";

describe("recurrence", () => {
  test("weekly on Monday and Wednesday", () => {
    const dates = enumerateOccurrences({ freq: "weekly", weekdays: [1, 3], startDate: "2026-10-12", end: { type: "after", count: 4 } });
    expect(dates).toEqual(["2026-10-12", "2026-10-14", "2026-10-19", "2026-10-21"]);
  });
  test("every other week skips the week in between", () => {
    const dates = enumerateOccurrences({ freq: "custom", unit: "week", interval: 2, weekdays: [1], startDate: "2026-10-12", end: { type: "after", count: 3 } });
    expect(dates).toEqual(["2026-10-12", "2026-10-26", "2026-11-09"]);
  });
  test("monthly on the 31st clamps to the last day of short months", () => {
    const dates = enumerateOccurrences({ freq: "monthly", monthDay: 31, startDate: "2026-01-31", end: { type: "after", count: 3 } });
    expect(dates).toEqual(["2026-01-31", "2026-02-28", "2026-03-31"]);
    expect(isClampedDate({ freq: "monthly", monthDay: 31, startDate: "2026-01-31" }, "2026-02-28")).toBe(true);
    expect(addMonthsClamped("2026-01-31", 1, 31)).toBe("2026-02-28");
  });
  test("weekdays skip the weekend and stop on the end date", () => {
    const dates = enumerateOccurrences({ freq: "weekdays", startDate: "2026-10-16", end: { type: "on", date: "2026-10-20" } });
    expect(dates).toEqual(["2026-10-16", "2026-10-19", "2026-10-20"]);
  });
  test("summaries read like the design", () => {
    expect(summarizeRule({ freq: "weekly", weekdays: [3], startDate: "2026-10-14" })).toBe("Weekly on Wed");
    expect(summarizeRule({ freq: "custom", unit: "week", interval: 2, weekdays: [1], startDate: "2026-10-12", end: { type: "after", count: 12 } })).toBe("Every 2 weeks on Mon, 12 times");
  });
});

describe("due dates", () => {
  test("status and label relative to today", () => {
    expect(dueStatus("2026-10-12", "2026-10-13")).toBe("overdue");
    expect(dueStatus("2026-10-13", "2026-10-13")).toBe("today");
    expect(dueStatus("2026-10-15", "2026-10-13")).toBe("soon");
    expect(dueStatus("2026-10-12", "2026-10-13", true)).toBe("done");
    expect(dueLabel("2026-10-14", "2026-10-13")).toBe("Tomorrow");
    expect(dueLabel("2026-10-20", "2026-10-13")).toBe("Oct 20");
  });
});

describe("board access", () => {
  const board = { wsId: "ws", visibility: "private", memberIds: ["u1"] };
  test("private boards need membership; guests need it everywhere", () => {
    expect(canSeeBoardWith(board, "member", "u1")).toBe(true);
    expect(canSeeBoardWith(board, "admin", "u2")).toBe(false);
    expect(canSeeBoardWith({ ...board, visibility: "workspace" }, "member", "u2")).toBe(true);
    expect(canSeeBoardWith({ ...board, visibility: "workspace" }, "guest", "u2")).toBe(false);
    expect(canSeeBoardWith({ ...board, visibility: "workspace" }, null, "u2")).toBe(false);
  });
});

describe("labels", () => {
  const labels = [{ id: "a", name: "Bug", tone: "blue" }, { id: "b", name: "Client A", tone: "lavender" }];
  test("task field names are reserved, trimmed and case-insensitive", () => {
    expect(labelNameProblem(" Due Date ", labels)).toBe("“Due Date” is already a task field");
    for (const n of ["priority", "DUE", "start", "Start date", "assignee", "Assignees", "list", "Status", "done"]) expect(labelNameProblem(n, labels)).toMatch(/is already a task field/);
    expect(labelNameProblem("Due soon", labels)).toBe("");
  });
  test("a name the board already has clashes, except with the label being renamed", () => {
    expect(labelNameProblem("bug", labels)).toBe("This board has that label");
    expect(labelNameProblem("BUG", labels, "a")).toBe("");
    expect(labelNameProblem("", labels)).toBe("");
  });
  test("new labels take the first colour the board isn't using", () => {
    expect(nextLabelTone([])).toBe("blue");
    expect(nextLabelTone(labels)).toBe("teal");
    expect(nextLabelTone(LABEL_TONES.map((tone) => ({ tone })))).toBe(LABEL_TONES[0]);
  });
  test("the blank board starts with Follow-up only", () => {
    expect(BOARD_TEMPLATES.find((b) => b.id === "blank")?.labels).toEqual([["Follow-up", "gray"]]);
  });
});
