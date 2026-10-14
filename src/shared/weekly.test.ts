import { describe, expect, test } from "vitest";
import { weekStart, weeklyReview, workload } from "./weekly";

const day = (iso: string) => new Date(iso + "T12:00:00").getTime();
const T = (id: string, extra: Record<string, unknown> = {}) => ({ id, key: id.toUpperCase(), title: id, boardId: "b1", listId: "l2", assigneeIds: ["u1"], ...extra });

describe("weeks", () => {
  test("weeks start on Monday", () => {
    expect(weekStart("2026-10-16")).toBe("2026-10-12"); // Friday
    expect(weekStart("2026-10-12")).toBe("2026-10-12"); // Monday
    expect(weekStart("2026-10-18")).toBe("2026-10-12"); // Sunday
  });
});

describe("friday review", () => {
  const today = "2026-10-16";
  const tasks = [
    T("done", { done: true, completedAt: day("2026-10-14") }),
    T("olddone", { done: true, completedAt: day("2026-10-02") }),
    T("slip", { dueDate: "2026-10-13" }),
    T("duetoday", { dueDate: "2026-10-16" }),
    T("next", { dueDate: "2026-10-21", boardId: "b2", assigneeIds: ["u2"] }),
    T("moved", { activity: [{ userId: "u1", text: "moved this from Ideas to Doing", at: day("2026-10-13") }] }),
    T("archived", { archived: true, dueDate: "2026-10-13" }),
  ];
  const r = weeklyReview(tasks, { today, firstListIds: new Set(["l1"]) });

  test("buckets the week", () => {
    expect(r.from).toBe("2026-10-12");
    expect(r.done.map((t) => t.id)).toEqual(["done"]);
    expect(r.slipped.map((t) => t.id)).toEqual(["slip"]);
    expect(r.next.map((t) => t.id)).toEqual(["next"]);
    expect(r.started.map((t) => t.id)).toEqual(["moved"]);
  });

  test("per board and per person totals add up", () => {
    const b1 = r.byBoard.find((b) => b.boardId === "b1")!;
    expect(b1.done.length + b1.slipped.length).toBe(2);
    expect(r.byPerson.find((p) => p.userId === "u2")!.next.map((t) => t.id)).toEqual(["next"]);
  });
});

describe("workload", () => {
  const today = "2026-10-14";
  const tasks = [
    T("a", { dueDate: "2026-10-13", estimate: 60 }),
    T("b", { dueDate: "2026-10-15", estimate: 30 }),
    T("c", { dueDate: "2026-10-20", estimate: 90, assigneeIds: ["u1", "u2"] }),
    T("d", { dueDate: "2027-01-10" }),
    T("e"),
    T("f", { done: true, dueDate: "2026-10-15" }),
  ];
  const w = workload(tasks, ["u1", "u2"], { today, weeks: 4 });

  test("open tasks land in overdue, the right week, later, or no date", () => {
    const u1 = w.rows[0];
    expect(w.weeks).toEqual(["2026-10-12", "2026-10-19", "2026-10-26", "2026-11-02"]);
    expect(u1.overdue.tasks.map((t) => t.id)).toEqual(["a"]);
    expect(u1.weeks[0].tasks.map((t) => t.id)).toEqual(["b"]);
    expect(u1.weeks[1].tasks.map((t) => t.id)).toEqual(["c"]);
    expect(u1.later.tasks.map((t) => t.id)).toEqual(["d"]);
    expect(u1.noDate.tasks.map((t) => t.id)).toEqual(["e"]);
    expect(u1.weeks[1].minutes).toBe(90);
  });

  test("totals match each person's open assigned tasks", () => {
    expect(w.rows[0].open).toBe(5);
    expect(w.rows[1].open).toBe(1);
  });
});
