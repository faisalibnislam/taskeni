/*
 * The Taskeni export format (version 1): one JSON document with a workspace's (or one board's)
 * boards, lists, tasks, comments, recurring schedules, automations and request forms.
 *
 * Built by the server (convex/dataExport.ts) for "Export workspace / board (JSON)" and the nightly
 * Business backups, and by the demo from its local store. Read back by the importer
 * (src/app-view/importers/taskeni.js), which copies boards in as new boards.
 *
 * Rows use the app's ids (the client-made cids), so references between them (listId, parentId,
 * blockedBy, labelIds, custom field ids…) line up inside one file. Nothing secret is written:
 * no share, invite, inbound-email or form tokens, no webhook or integration secrets, no account
 * or 2FA data, and only the people who are members of the workspace (with their emails).
 */
import { computeFormulas, type FieldDef } from "./formula";

export const EXPORT_FORMAT = "taskeni-export";
export const EXPORT_VERSION = 1;

type Row = Record<string, unknown>;
export type ExportScope = "workspace" | "board" | "backup";
export type ExportPerson = { id: string; name: string; email?: string; role?: string };
export type ExportVotes = Record<string, { ids?: string[]; pub?: number }>;

export type ExportParts = {
  scope: ExportScope;
  exportedAt: number;
  workspace: Row;
  people: ExportPerson[];
  boards: Row[];
  lists: Row[];
  tasks: Row[];
  comments?: Row[];
  series?: Row[];
  automations?: Row[];
  forms?: Row[];
  /** Votes per task id (boards with votes on): member ids and the visitor count. Only counts are written. */
  votes?: ExportVotes;
  /** Where tasks also show ("Also show on…"): { id, taskId, boardId, listId, order, createdAt, task?: { key, title } }. */
  placements?: Row[];
};

export type TaskeniExport = {
  format: typeof EXPORT_FORMAT;
  version: number;
  exportedAt: string;
  scope: ExportScope;
  workspace: Row;
  people: ExportPerson[];
  boards: Row[];
  lists: Row[];
  tasks: Row[];
  comments: Row[];
  series: Row[];
  automations: Row[];
  forms: Row[];
  /**
   * Tasks shown on an exported board besides their home board. A row whose task is in the file is
   * a placement to copy; one whose task isn't (a board export, the task lives elsewhere) is a
   * reference only and carries the task's key and title.
   */
  placements: Row[];
  counts: ExportCounts;
  notes: string[];
};
export type ExportCounts = { boards: number; lists: number; tasks: number; comments: number; attachments: number };

const SYSTEM = ["_id", "_creationTime"];
const WORKSPACE_KEEP = ["id", "name", "icon", "timezone", "defaultVisibility", "plan"];
// Secrets and per-person or internal bookkeeping that never leave the server in an export.
const BOARD_DROP = [...SYSTEM, "inboundToken", "starred"];
const TASK_DROP = [...SYSTEM, "settledAt", "idleFiredFor", "overdueFiredFor", "remindedFor", "deletedAt", "deletedBy", "timer", "comments", "activity"];
const LIST_DROP = [...SYSTEM];
const SERIES_DROP = [...SYSTEM];
const COMMENT_KEEP = ["id", "taskId", "boardId", "authorId", "body", "createdAt", "editedAt", "reactions", "pin"];
const AUTOMATION_KEEP = ["id", "boardId", "name", "enabled", "trigger", "actions", "createdAt", "runs", "lastRunAt"];
const FORM_KEEP = ["boardId", "enabled", "title", "intro", "listId", "fieldIds"];
const PLACEMENT_KEEP = ["id", "taskId", "boardId", "listId", "order", "createdAt"];
// No storage ids: a file is named by its task and attachment id, and the server finds it again
// (convex/lib/uploads.ts) when the file is imported back into the same workspace.
const ATTACHMENT_KEEP = ["id", "name", "mime", "size", "uploaderId", "uploadedAt", "url"];

/** A copy of `x` without any `storageId` keys (board templates and schedules hold attachments as plain JSON). */
export function withoutStorageIds<T>(x: T): T {
  if (Array.isArray(x)) return x.map(withoutStorageIds) as T;
  if (x && typeof x === "object") {
    const out: Row = {};
    for (const [k, y] of Object.entries(x as Row)) if (k !== "storageId") out[k] = withoutStorageIds(y);
    return out as T;
  }
  return x;
}

function omit(o: Row, keys: string[]): Row {
  const out: Row = {};
  for (const k of Object.keys(o)) if (!keys.includes(k) && o[k] !== undefined) out[k] = o[k];
  return out;
}
function pick(o: Row, keys: string[]): Row {
  const out: Row = {};
  for (const k of keys) if (o[k] !== undefined) out[k] = o[k];
  return out;
}

const fieldsOf = (b: Row | undefined): FieldDef[] => (b && Array.isArray(b.fields) ? (b.fields as FieldDef[]) : []);

/** One task as written: every field the app keeps, files as metadata plus a download link. */
export function exportTask(t: Row, board: Row | undefined, votes?: ExportVotes): Row {
  const out = omit(t, TASK_DROP);
  out.attachments = (Array.isArray(t.attachments) ? (t.attachments as Row[]) : []).map((a) => {
    const x = pick(a, ATTACHMENT_KEEP);
    if (!("url" in x)) x.url = null;
    return x;
  });
  // Formula values are never stored; the export carries them worked out, for spreadsheets and scripts.
  const fields = fieldsOf(board);
  if (fields.some((f) => f.type === "formula")) out.formulas = computeFormulas(t.custom as Row | null, fields);
  if (board && board.votes) {
    const v = (votes || {})[t.id as string];
    out.votes = { team: v && Array.isArray(v.ids) ? v.ids.length : 0, visitors: v && typeof v.pub === "number" ? v.pub : 0 };
  }
  return out;
}

export function exportCounts(x: { boards: unknown[]; lists: unknown[]; tasks: Row[]; comments: unknown[] }): ExportCounts {
  return {
    boards: x.boards.length,
    lists: x.lists.length,
    tasks: x.tasks.length,
    comments: x.comments.length,
    attachments: x.tasks.reduce((n, t) => n + (Array.isArray(t.attachments) ? t.attachments.length : 0), 0),
  };
}

/** Builds the export document from rows in the app's shape (id = cid). Pure. */
export function buildExport(p: ExportParts): TaskeniExport {
  const boardIds = new Set(p.boards.map((b) => b.id as string));
  const boardById = new Map(p.boards.map((b) => [b.id as string, b]));
  const inBoards = (r: Row) => boardIds.has(r.boardId as string);
  const tasks = p.tasks.filter((t) => inBoards(t) && !t.deletedAt).map((t) => exportTask(t, boardById.get(t.boardId as string), p.votes));
  const taskIds = new Set(tasks.map((t) => t.id as string));
  const boards = p.boards.map((b) => withoutStorageIds(omit(b, BOARD_DROP)));
  const lists = p.lists.filter(inBoards).map((l) => omit(l, LIST_DROP));
  const comments = (p.comments || []).filter((c) => taskIds.has(c.taskId as string)).map((c) => pick(c, COMMENT_KEEP));
  const doc: TaskeniExport = {
    format: EXPORT_FORMAT,
    version: EXPORT_VERSION,
    exportedAt: new Date(p.exportedAt).toISOString(),
    scope: p.scope,
    workspace: pick(p.workspace, WORKSPACE_KEEP),
    people: p.people.map((x) => pick(x as unknown as Row, ["id", "name", "email", "role"]) as ExportPerson),
    boards,
    lists,
    tasks,
    comments,
    series: (p.series || []).filter(inBoards).map((s) => withoutStorageIds(omit(s, SERIES_DROP))),
    automations: (p.automations || []).filter(inBoards).map((a) => pick(a, AUTOMATION_KEEP)),
    forms: (p.forms || []).filter(inBoards).map((f) => pick(f, FORM_KEEP)),
    placements: (p.placements || []).filter(inBoards).map((r) => {
      const x = pick(r, PLACEMENT_KEEP);
      if (!taskIds.has(r.taskId as string)) {
        const ref = (r.task && typeof r.task === "object" ? r.task : {}) as Row;
        x.task = pick(ref, ["key", "title"]);
      }
      return x;
    }),
    counts: exportCounts({ boards, lists, tasks, comments }),
    notes: [
      "Ids are Taskeni's own and stay the same between exports. Import gives boards new ids.",
      "Attachments are listed with a download link (url) that works while the file is still in Taskeni.",
      "Formula values (formulas) and vote counts (votes) are worked out at export time.",
      "placements lists tasks that also show on another board; a row with a task key and title points at a task that isn't in this file.",
    ],
  };
  return doc;
}

/**
 * An export cut down to some of its boards, by the same rules as exporting those boards: their
 * lists, tasks, comments (of those tasks), schedules, rules, forms and placements stay, everything
 * of the other boards goes. A placement whose task lived on a removed board becomes a reference
 * (key and title), as in a board export. Used for nightly backups (convex/dataExport.ts), which
 * hold every board: each person gets only the boards they can see. Storage ids never stay. Pure.
 */
export function filterExport(doc: TaskeniExport, keep: Set<string>): TaskeniExport {
  const inBoards = (r: Row) => keep.has(r.boardId as string);
  const rows = (x: unknown) => (Array.isArray(x) ? (x as Row[]) : []);
  const allTasks = new Map(rows(doc.tasks).map((t) => [t.id as string, t]));
  const boards = rows(doc.boards).filter((b) => keep.has(b.id as string)).map(withoutStorageIds);
  const lists = rows(doc.lists).filter(inBoards);
  const tasks = rows(doc.tasks).filter(inBoards).map(withoutStorageIds);
  const taskIds = new Set(tasks.map((t) => t.id as string));
  const comments = rows(doc.comments).filter((c) => taskIds.has(c.taskId as string));
  return {
    ...doc,
    boards,
    lists,
    tasks,
    comments,
    series: rows(doc.series).filter(inBoards).map(withoutStorageIds),
    automations: rows(doc.automations).filter(inBoards),
    forms: rows(doc.forms).filter(inBoards),
    placements: rows(doc.placements).filter(inBoards).map((r) => {
      const x = pick(r, PLACEMENT_KEEP);
      if (taskIds.has(r.taskId as string)) return x;
      const ref = (r.task && typeof r.task === "object" ? r.task : allTasks.get(r.taskId as string) || {}) as Row;
      x.task = pick(ref, ["key", "title"]);
      return x;
    }),
    counts: exportCounts({ boards, lists, tasks, comments }),
  };
}

/** True for a document in the Taskeni export format (any version). */
export function isTaskeniExport(json: unknown): json is TaskeniExport {
  return !!json && typeof json === "object" && (json as Row).format === EXPORT_FORMAT && typeof (json as Row).version === "number";
}

/** "Website refresh 2026-11-05.json", safe on every file system. */
export function exportFileName(name: string, isoDate: string) {
  return ((name || "taskeni").replace(/[\\/:*?"<>|]+/g, "-").trim() || "taskeni") + " " + isoDate + ".json";
}
