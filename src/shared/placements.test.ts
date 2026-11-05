import { describe, expect, test } from "vitest";
import { homeChip, MAX_PLACEMENTS, placementOn, placementProblem, placementsOfTask, PRIVATE_HOME } from "./placements";

const task = { id: "t1", boardId: "b_home", wsId: "ws" };
const board = { id: "b2", wsId: "ws", listOrder: ["l2"] };
const list = { id: "l2", boardId: "b2" };

describe("placementProblem", () => {
  test("a fresh board and column is fine", () => {
    expect(placementProblem(task, board, list, [])).toBeNull();
  });
  test("refuses the home board, other workspaces, archived boards and columns, and subtasks", () => {
    expect(placementProblem(task, { id: "b_home", wsId: "ws" }, { id: "l1", boardId: "b_home" }, [])).toMatch(/home board/);
    expect(placementProblem(task, { ...board, wsId: "other" }, list, [])).toMatch(/own workspace/);
    expect(placementProblem(task, { ...board, archived: true }, list, [])).toMatch(/archived/);
    expect(placementProblem(task, board, { ...list, archived: true }, [])).toMatch(/column is archived/);
    expect(placementProblem(task, board, { id: "lx", boardId: "b3" }, [])).toMatch(/column on that board/);
    expect(placementProblem({ ...task, parentId: "t0" }, board, list, [])).toMatch(/Subtasks/);
    expect(placementProblem({ ...task, deletedAt: 1 }, board, list, [])).toMatch(/no longer exists/);
    expect(placementProblem(task, null, list, [])).toMatch(/board no longer exists/);
  });
  test("one per board, and at most MAX_PLACEMENTS per task", () => {
    expect(placementProblem(task, board, list, [{ taskId: "t1", boardId: "b2", listId: "l9" }])).toMatch(/already shows/);
    const many = Array.from({ length: MAX_PLACEMENTS }, (_, i) => ({ taskId: "t1", boardId: "b" + (10 + i), listId: "l" }));
    expect(placementProblem(task, board, list, many)).toMatch(/up to 10/);
    // Other tasks' placements don't count.
    expect(placementProblem(task, board, list, many.map((p) => ({ ...p, taskId: "t9" })))).toBeNull();
  });
  test("reads server rows (cid) as well as app rows (id)", () => {
    expect(placementProblem({ cid: "t1", boardId: "b_home", wsId: "ws" }, { cid: "b2", wsId: "ws" }, { cid: "l2", boardId: "b2" }, [])).toBeNull();
  });
});

describe("lookups", () => {
  const rows = [
    { id: "p2", taskId: "t1", boardId: "b3", listId: "l3", createdAt: 20 },
    { id: "p1", taskId: "t1", boardId: "b2", listId: "l2", createdAt: 10 },
    { id: "p3", taskId: "t2", boardId: "b2", listId: "l2", createdAt: 5 },
  ];
  test("placementsOfTask: one task's, oldest first", () => {
    expect(placementsOfTask(rows, "t1").map((p) => p.id)).toEqual(["p1", "p2"]);
    expect(placementsOfTask(rows, "none")).toEqual([]);
  });
  test("placementOn: the one on a board", () => {
    expect(placementOn(rows, "t1", "b3")!.id).toBe("p2");
    expect(placementOn(rows, "t2", "b3")).toBeNull();
  });
});

describe("homeChip", () => {
  test("names a home board I can see, and never names one I can't", () => {
    expect(homeChip("Design")).toMatchObject({ text: "Design", icon: "columns-3" });
    const hidden = homeChip(null);
    expect(hidden.text).toBe(PRIVATE_HOME);
    expect(hidden.icon).toBe("lock");
  });
});
