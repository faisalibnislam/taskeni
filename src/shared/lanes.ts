/*
 * Swimlanes on the board view: "Group rows by" assignee, priority, label or a dropdown custom field.
 * Each lane (row) spans every column; a card sits in the cell of its column and lane.
 *
 * A task with several assignees or labels goes in the lane of its FIRST one (the first id in
 * assigneeIds / the first of its labelIds that the board still has), so it shows exactly once and
 * always in the same place. Dragging a card to another lane changes that field (laneChange).
 *
 * The choice is per person and per board: users.prefs.lanes[boardId] = { by, collapsed: [laneKey] }.
 */

export const LANE_NONE = "__none";
export type LaneBy = "none" | "assignee" | "priority" | "label" | `field:${string}`;
export type Lane = { key: string; name: string; tone?: string; userId?: string };

type LaneTask = { assigneeIds?: string[]; priority?: string; labelIds?: string[]; custom?: Record<string, unknown> | null };
type LaneBoard = { memberIds?: string[]; labels?: { id: string; name: string; tone?: string }[]; fields?: { id: string; name: string; type: string; options?: string[] }[] };
type Person = { id: string; name: string };

export const PRIORITY_LANES: Lane[] = [
  { key: "urgent", name: "Urgent" },
  { key: "high", name: "High" },
  { key: "medium", name: "Medium" },
  { key: "low", name: "Low" },
  { key: "none", name: "No priority" },
];

/** The dropdown fields a board can group by. */
export const selectFields = (board: LaneBoard) => (board.fields || []).filter((f) => f.type === "select");

/** A saved choice that still makes sense on this board (a deleted field falls back to none). */
export function cleanLaneBy(by: unknown, board: LaneBoard): LaneBy {
  if (by === "assignee" || by === "priority" || by === "label") return by;
  if (typeof by === "string" && by.startsWith("field:") && selectFields(board).some((f) => "field:" + f.id === by)) return by as LaneBy;
  return "none";
}

/** The menu choices: [value, label]. */
export function laneChoices(board: LaneBoard): [LaneBy, string][] {
  return [
    ["none", "No rows"],
    ["assignee", "Assignee"],
    ["priority", "Priority"],
    ...((board.labels || []).length ? [["label", "Label"] as [LaneBy, string]] : []),
    ...selectFields(board).map((f) => ["field:" + f.id, f.name] as [LaneBy, string]),
  ];
}

const fieldId = (by: string) => by.slice("field:".length);

/** The lane a task belongs to (deterministic: the first assignee / first board label). */
export function laneKeyOf(t: LaneTask, by: LaneBy, board: LaneBoard): string {
  if (by === "assignee") return (t.assigneeIds || [])[0] || LANE_NONE;
  if (by === "priority") return t.priority && t.priority !== "none" && PRIORITY_LANES.some((p) => p.key === t.priority) ? t.priority : "none";
  if (by === "label") {
    const ids = new Set((board.labels || []).map((l) => l.id));
    return (t.labelIds || []).find((id) => ids.has(id)) || LANE_NONE;
  }
  if (by.startsWith("field:")) {
    const v = (t.custom || {})[fieldId(by)];
    return typeof v === "string" && v ? v : LANE_NONE;
  }
  return LANE_NONE;
}

/**
 * The lanes, in order: every possible value (board members, the board's labels, the field's
 * options, the priorities), anything tasks use that isn't in that list, then the "No …" lane.
 */
export function lanesFor(by: LaneBy, board: LaneBoard, tasks: LaneTask[], people: Person[]): Lane[] {
  if (by === "priority") return PRIORITY_LANES.slice();
  const used = tasks.map((t) => laneKeyOf(t, by, board)).filter((k) => k !== LANE_NONE);
  const add = (lanes: Lane[], extra: (key: string) => Lane) => {
    const seen = new Set(lanes.map((l) => l.key));
    for (const k of used) if (!seen.has(k)) { seen.add(k); lanes.push(extra(k)); }
    return lanes;
  };
  if (by === "assignee") {
    const name = new Map(people.map((p) => [p.id, p.name]));
    const lanes = add((board.memberIds || []).filter((id) => name.has(id)).map((id) => ({ key: id, name: name.get(id)!, userId: id })), (k) => ({ key: k, name: name.get(k) || "Former member", userId: k }));
    return lanes.concat([{ key: LANE_NONE, name: "No assignee" }]);
  }
  if (by === "label") {
    return (board.labels || []).map((l): Lane => ({ key: l.id, name: l.name || "Label", tone: l.tone })).concat([{ key: LANE_NONE, name: "No label" }]);
  }
  if (by.startsWith("field:")) {
    const f = selectFields(board).find((x) => x.id === fieldId(by));
    const lanes = add((f?.options || []).map((o) => ({ key: o, name: o })), (k) => ({ key: k, name: k }));
    return lanes.concat([{ key: LANE_NONE, name: "No " + (f ? f.name : "value") }]);
  }
  return [];
}

/**
 * What changes when a card is dropped in another lane, so it lands there:
 * assignee: that person becomes the first assignee (replacing the old first one); "No assignee" clears them.
 * priority: the priority. label: the old lane's label is swapped for the new one, put first; "No label" clears labels.
 * dropdown field: its value ("No …" clears it). Returns null when nothing needs to change.
 */
export function laneChange(t: LaneTask, by: LaneBy, to: string, board: LaneBoard): Partial<LaneTask> | null {
  const from = laneKeyOf(t, by, board);
  if (from === to) return null;
  if (by === "assignee") {
    if (to === LANE_NONE) return { assigneeIds: [] };
    const rest = (t.assigneeIds || []).slice(1).filter((id) => id !== to);
    return { assigneeIds: [to, ...rest] };
  }
  if (by === "priority") return { priority: to };
  if (by === "label") {
    if (to === LANE_NONE) return { labelIds: [] };
    const rest = (t.labelIds || []).filter((id) => id !== from && id !== to);
    return { labelIds: [to, ...rest] };
  }
  if (by.startsWith("field:")) {
    const custom = { ...(t.custom || {}) };
    if (to === LANE_NONE) delete custom[fieldId(by)];
    else custom[fieldId(by)] = to;
    return { custom };
  }
  return null;
}

/** Groups tasks by lane key, keeping their order. */
export function groupByLane<T extends LaneTask>(tasks: T[], by: LaneBy, board: LaneBoard): Map<string, T[]> {
  const out = new Map<string, T[]>();
  for (const t of tasks) {
    const k = laneKeyOf(t, by, board);
    const arr = out.get(k);
    if (arr) arr.push(t);
    else out.set(k, [t]);
  }
  return out;
}
