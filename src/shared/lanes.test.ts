import { describe, expect, test } from "vitest";
import { cleanLaneBy, groupByLane, LANE_NONE, laneChange, laneChoices, laneKeyOf, lanesFor } from "./lanes";

const board = {
  memberIds: ["u1", "u2"],
  labels: [{ id: "lb_a", name: "Bug", tone: "danger" }, { id: "lb_b", name: "UX", tone: "blue" }],
  fields: [{ id: "f_size", name: "Size", type: "select", options: ["S", "M", "L"] }, { id: "f_n", name: "Hours", type: "number" }],
};
const people = [{ id: "u1", name: "Dana" }, { id: "u2", name: "Priya" }, { id: "u3", name: "Gus" }];

describe("lanes", () => {
  test("choices include dropdown fields only, and stale choices fall back to none", () => {
    expect(laneChoices(board).map((c) => c[0])).toEqual(["none", "assignee", "priority", "label", "field:f_size"]);
    expect(cleanLaneBy("field:f_size", board)).toBe("field:f_size");
    expect(cleanLaneBy("field:f_n", board)).toBe("none");
    expect(cleanLaneBy("field:gone", board)).toBe("none");
    expect(cleanLaneBy(undefined, board)).toBe("none");
  });

  test("a task with several assignees or labels goes in its first one's lane", () => {
    expect(laneKeyOf({ assigneeIds: ["u2", "u1"] }, "assignee", board)).toBe("u2");
    expect(laneKeyOf({ assigneeIds: [] }, "assignee", board)).toBe(LANE_NONE);
    expect(laneKeyOf({ labelIds: ["gone", "lb_b", "lb_a"] }, "label", board)).toBe("lb_b");
    expect(laneKeyOf({ labelIds: [] }, "label", board)).toBe(LANE_NONE);
    expect(laneKeyOf({ priority: "high" }, "priority", board)).toBe("high");
    expect(laneKeyOf({}, "priority", board)).toBe("none");
    expect(laneKeyOf({ custom: { f_size: "M" } }, "field:f_size", board)).toBe("M");
    expect(laneKeyOf({ custom: { f_size: "" } }, "field:f_size", board)).toBe(LANE_NONE);
  });

  test("lanes list every value, then anything else in use, then the empty lane", () => {
    const tasks = [{ assigneeIds: ["u3"] }, { custom: { f_size: "XL" } }];
    expect(lanesFor("assignee", board, tasks, people).map((l) => l.name)).toEqual(["Dana", "Priya", "Gus", "No assignee"]);
    expect(lanesFor("label", board, tasks, people).map((l) => l.name)).toEqual(["Bug", "UX", "No label"]);
    expect(lanesFor("priority", board, tasks, people).map((l) => l.key)).toEqual(["urgent", "high", "medium", "low", "none"]);
    expect(lanesFor("field:f_size", board, tasks, people).map((l) => l.name)).toEqual(["S", "M", "L", "XL", "No Size"]);
  });

  test("dropping in another lane changes that field so the card lands there", () => {
    expect(laneChange({ assigneeIds: ["u1", "u2"] }, "assignee", "u3", board)).toEqual({ assigneeIds: ["u3", "u2"] });
    expect(laneChange({ assigneeIds: ["u1", "u2"] }, "assignee", "u2", board)).toEqual({ assigneeIds: ["u2"] });
    expect(laneChange({ assigneeIds: ["u1"] }, "assignee", LANE_NONE, board)).toEqual({ assigneeIds: [] });
    expect(laneChange({ assigneeIds: ["u1"] }, "assignee", "u1", board)).toBeNull();
    expect(laneChange({ priority: "low" }, "priority", "urgent", board)).toEqual({ priority: "urgent" });
    expect(laneChange({ labelIds: ["lb_a", "x"] }, "label", "lb_b", board)).toEqual({ labelIds: ["lb_b", "x"] });
    expect(laneChange({ labelIds: ["lb_a"] }, "label", LANE_NONE, board)).toEqual({ labelIds: [] });
    expect(laneChange({ custom: { f_size: "S", f_n: 2 } }, "field:f_size", "L", board)).toEqual({ custom: { f_size: "L", f_n: 2 } });
    expect(laneChange({ custom: { f_size: "S" } }, "field:f_size", LANE_NONE, board)).toEqual({ custom: {} });
    // Each change puts the card in the lane it was dropped on.
    const t = { assigneeIds: ["u1", "u2"], labelIds: ["lb_a"] };
    expect(laneKeyOf({ ...t, ...laneChange(t, "label", "lb_b", board) }, "label", board)).toBe("lb_b");
  });

  test("groupByLane keeps order", () => {
    const tasks = [{ id: 1, priority: "high" }, { id: 2 }, { id: 3, priority: "high" }];
    const g = groupByLane(tasks, "priority", board);
    expect(g.get("high")!.map((t) => t.id)).toEqual([1, 3]);
    expect(g.get("none")!.map((t) => t.id)).toEqual([2]);
  });
});
