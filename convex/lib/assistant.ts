import { fmtLong, PRIORITIES } from "../../src/shared/core";

/*
 * Ask Taskeni: checking what the model proposes. The model only ever names things (task keys,
 * list, label, and people names); every change is resolved here against what the person can see
 * and edit, and anything that doesn't resolve — or isn't one of the allowed kinds — is dropped
 * with a reason. The allowed kinds never delete, archive, or touch permissions, settings,
 * boards, lists, or members.
 */

export const CHANGE_TYPES = ["move", "due", "assign", "unassign", "label", "unlabel", "priority", "complete", "reopen", "create", "comment"] as const;
export type ChangeType = (typeof CHANGE_TYPES)[number];

export type AssistantBoard = {
  id: string;
  name: string;
  lists: { id: string; name: string }[]; // in board order, not archived
  completionListId: string | null;
  labels: { id: string; name: string }[];
  memberIds: string[] | null; // private boards: who can see it; null = everyone in the workspace
};
export type AssistantTask = {
  id: string; key: string; title: string; boardId: string; listId: string;
  assigneeIds: string[]; labelIds: string[]; dueDate: string | null; priority: string; done: boolean;
};
export type AssistantData = { boards: AssistantBoard[]; tasks: AssistantTask[]; people: { id: string; name: string }[] };

export type RawChange = {
  type?: unknown; task?: unknown; list?: unknown; board?: unknown; date?: unknown;
  person?: unknown; label?: unknown; priority?: unknown; title?: unknown; body?: unknown;
};

export type Change = {
  type: ChangeType;
  line: string;
  taskId: string | null;
  boardId: string | null;
  listId: string | null;
  date: string | null;
  userId: string | null;
  labelId: string | null;
  priority: string | null;
  title: string | null;
  body: string | null;
};

const MAX_CHANGES = 30;
const s = (x: unknown) => (typeof x === "string" ? x.trim() : "");
const same = (a: string, b: string) => a.trim().toLowerCase() === b.trim().toLowerCase();
const quote = (t: string) => `‘${t.length > 60 ? t.slice(0, 59) + "…" : t}’`;
const PRIORITY_LABEL: Record<string, string> = Object.fromEntries(PRIORITIES.map((p) => [p.value, p.label]));

function validDate(x: string) {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(x)) return false;
  const d = new Date(x + "T00:00:00Z");
  return !Number.isNaN(d.getTime()) && d.toISOString().slice(0, 10) === x;
}

/** Resolves and checks the model's proposed changes. */
export function validateChanges(data: AssistantData, raw: RawChange[]): { changes: Change[]; dropped: string[] } {
  const changes: Change[] = [];
  const dropped: string[] = [];
  const boards = new Map(data.boards.map((b) => [b.id, b]));
  const tasks = data.tasks.filter((t) => boards.has(t.boardId));
  const seen = new Set<string>();

  const findTask = (ref: string) => {
    if (!ref) return null;
    const byKey = tasks.find((t) => same(t.key, ref));
    if (byKey) return byKey;
    const byTitle = tasks.filter((t) => same(t.title, ref));
    return byTitle.length === 1 ? byTitle[0] : null;
  };
  const findPerson = (ref: string, board: AssistantBoard) => {
    if (!ref) return null;
    const canSee = (id: string) => !board.memberIds || board.memberIds.includes(id);
    const exact = data.people.filter((p) => same(p.name, ref));
    const first = data.people.filter((p) => same(p.name.split(/\s+/)[0] || "", ref));
    const pick = exact.length === 1 ? exact[0] : exact.length === 0 && first.length === 1 ? first[0] : null;
    return pick && canSee(pick.id) ? pick : null;
  };
  const blank = { taskId: null, boardId: null, listId: null, date: null, userId: null, labelId: null, priority: null, title: null, body: null };
  const push = (c: Change) => {
    const sig = JSON.stringify({ ...c, line: undefined });
    if (seen.has(sig)) return;
    seen.add(sig);
    changes.push(c);
  };

  for (const r of raw.slice(0, MAX_CHANGES * 2)) {
    if (changes.length >= MAX_CHANGES) { dropped.push(`Only the first ${MAX_CHANGES} changes are shown.`); break; }
    const type = s(r?.type).toLowerCase();
    if (!(CHANGE_TYPES as readonly string[]).includes(type)) {
      dropped.push(`“${type || "unknown"}” isn’t something Ask Taskeni can do. It never deletes or archives anything and never changes permissions, settings, boards, lists, or members.`);
      continue;
    }
    const t = type as ChangeType;

    if (t === "create") {
      const title = s(r.title).slice(0, 300);
      const board = data.boards.find((b) => same(b.name, s(r.board))) ?? (data.boards.length === 1 ? data.boards[0] : undefined);
      if (!title) { dropped.push("A new task needs a title."); continue; }
      if (!board) { dropped.push(`Create ${quote(title)}: ${s(r.board) ? `no board ${quote(s(r.board))} that you can add to` : "say which board it goes on"}.`); continue; }
      const list = s(r.list) ? board.lists.find((l) => same(l.name, s(r.list))) : board.lists[0];
      if (!list) { dropped.push(`Create ${quote(title)}: no list ${quote(s(r.list))} on ${board.name}.`); continue; }
      const date = s(r.date);
      if (date && !validDate(date)) { dropped.push(`Create ${quote(title)}: ${date} isn’t a date.`); continue; }
      const who = s(r.person) ? findPerson(s(r.person), board) : null;
      if (s(r.person) && !who) { dropped.push(`Create ${quote(title)}: no one called ${quote(s(r.person))} can see ${board.name}.`); continue; }
      const extra = [date ? `due ${fmtLong(date)}` : "", who ? `assigned to ${who.name}` : ""].filter(Boolean).join(", ");
      push({ ...blank, type: t, boardId: board.id, listId: list.id, title, date: date || null, userId: who?.id ?? null, line: `Create ${quote(title)} in ${board.name} → ${list.name}${extra ? ", " + extra : ""}` });
      continue;
    }

    const ref = s(r.task);
    const task = findTask(ref);
    if (!task) { dropped.push(`${ref || "A change"}: not a task you can see.`); continue; }
    const board = boards.get(task.boardId)!;
    const name = `${task.key} ${quote(task.title)}`;
    const base = { ...blank, type: t, taskId: task.id };

    switch (t) {
      case "move": {
        const list = board.lists.find((l) => same(l.name, s(r.list)));
        if (!list) { dropped.push(`Move ${name}: no list ${quote(s(r.list))} on ${board.name}.`); break; }
        if (list.id === task.listId) { dropped.push(`${name} is already in ${list.name}.`); break; }
        push({ ...base, listId: list.id, line: `Move ${name} to ${list.name}` });
        break;
      }
      case "due": {
        const date = s(r.date);
        if (date && !validDate(date)) { dropped.push(`${name}: ${date} isn’t a date.`); break; }
        if ((date || null) === (task.dueDate || null)) { dropped.push(`${name} already has that due date.`); break; }
        push({ ...base, date: date || null, line: date ? `Set the due date of ${name} to ${fmtLong(date)}` : `Remove the due date from ${name}` });
        break;
      }
      case "assign":
      case "unassign": {
        const who = findPerson(s(r.person), board);
        if (!who) { dropped.push(`${name}: no one called ${quote(s(r.person))} can see ${board.name}.`); break; }
        const has = task.assigneeIds.includes(who.id);
        if (t === "assign" && has) { dropped.push(`${who.name} is already on ${name}.`); break; }
        if (t === "unassign" && !has) { dropped.push(`${who.name} isn’t assigned to ${name}.`); break; }
        push({ ...base, userId: who.id, line: t === "assign" ? `Assign ${who.name} to ${name}` : `Unassign ${who.name} from ${name}` });
        break;
      }
      case "label":
      case "unlabel": {
        const label = board.labels.find((l) => same(l.name, s(r.label)));
        if (!label) { dropped.push(`${name}: no label ${quote(s(r.label))} on ${board.name}.`); break; }
        const has = task.labelIds.includes(label.id);
        if (t === "label" && has) { dropped.push(`${name} already has the label ${label.name}.`); break; }
        if (t === "unlabel" && !has) { dropped.push(`${name} doesn’t have the label ${label.name}.`); break; }
        push({ ...base, labelId: label.id, line: t === "label" ? `Add the label ${quote(label.name)} to ${name}` : `Remove the label ${quote(label.name)} from ${name}` });
        break;
      }
      case "priority": {
        const p = s(r.priority).toLowerCase();
        if (!PRIORITY_LABEL[p]) { dropped.push(`${name}: ${quote(p)} isn’t a priority.`); break; }
        if (p === (task.priority || "none")) { dropped.push(`${name} already has that priority.`); break; }
        push({ ...base, priority: p, line: `Set the priority of ${name} to ${PRIORITY_LABEL[p]}` });
        break;
      }
      case "complete":
        if (task.done) { dropped.push(`${name} is already done.`); break; }
        push({ ...base, line: `Mark ${name} done` });
        break;
      case "reopen":
        if (!task.done) { dropped.push(`${name} is already open.`); break; }
        push({ ...base, line: `Reopen ${name}` });
        break;
      case "comment": {
        const body = s(r.body).slice(0, 4000);
        if (!body) { dropped.push(`${name}: the comment was empty.`); break; }
        push({ ...base, body, line: `Comment on ${name}: “${body.length > 80 ? body.slice(0, 79) + "…" : body}”` });
        break;
      }
    }
  }
  return { changes, dropped };
}
