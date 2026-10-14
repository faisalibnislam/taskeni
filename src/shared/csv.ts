/**
 * CSV import/export for tasks.
 *
 * - `toCsv` / `parseCsv` are a generic RFC 4180 writer/reader.
 * - `tasksToCsv` flattens tasks (plus their board, list, assignees, labels and custom fields)
 *   into a spreadsheet-friendly table.
 * - `csvToTaskDrafts` maps an arbitrary spreadsheet export onto task drafts for one board,
 *   collecting human-readable warnings instead of throwing.
 */
import { MON, PRIORITIES } from "./core";

/* ───────────────────────── generic CSV ───────────────────────── */

export type CsvCell = string | number | boolean | null | undefined;

const BOM = "﻿";
const FORMULA_START = /^[=+\-@\t\r]/;
const PLAIN_NEGATIVE = /^-\d+(\.\d+)?$/;
const NEEDS_QUOTES = /[",\r\n]|^ | $/;

function cellText(v: CsvCell): string {
  if (v === null || v === undefined) return "";
  if (typeof v === "number") return Number.isFinite(v) ? String(v) : "";
  if (typeof v === "boolean") return v ? "true" : "false";
  return String(v);
}

/** Encode one field: neutralise formula injection, then quote if needed. */
export function csvField(v: CsvCell): string {
  let s = cellText(v);
  // Spreadsheets execute cells starting with these characters as formulas (CSV injection).
  // A leading apostrophe makes Excel/Sheets/Numbers treat the cell as text. Plain negative
  // numbers stay numbers.
  if (FORMULA_START.test(s) && !PLAIN_NEGATIVE.test(s)) s = "'" + s;
  if (NEEDS_QUOTES.test(s)) s = '"' + s.replace(/"/g, '""') + '"';
  return s;
}

/** Serialise rows as RFC 4180 CSV (CRLF line ends, UTF-8 BOM so Excel detects the encoding). */
export function toCsv(rows: CsvCell[][]): string {
  return BOM + rows.map((r) => r.map(csvField).join(",") + "\r\n").join("");
}

/**
 * Parse CSV text into rows of strings. Accepts a leading BOM, CRLF / LF / CR line ends,
 * quoted fields containing commas, newlines and doubled quotes, and an optional trailing
 * newline. Lenient about stray quotes inside unquoted fields (kept literally).
 */
export function parseCsv(text: string): string[][] {
  const src = text.charCodeAt(0) === 0xfeff ? text.slice(1) : text;
  const rows: string[][] = [];
  let row: string[] = [];
  let field = "";
  let inQuotes = false;
  let quoted = false; // the current field was opened with a quote
  const endField = () => {
    row.push(field);
    field = "";
    quoted = false;
  };
  const endRow = () => {
    endField();
    rows.push(row);
    row = [];
  };
  for (let i = 0; i < src.length; i++) {
    const c = src[i];
    if (inQuotes) {
      if (c === '"') {
        if (src[i + 1] === '"') {
          field += '"';
          i++;
        } else inQuotes = false;
      } else field += c;
      continue;
    }
    if (c === '"' && field === "" && !quoted) {
      inQuotes = true;
      quoted = true;
    } else if (c === ",") endField();
    else if (c === "\r") {
      if (src[i + 1] === "\n") i++;
      endRow();
    } else if (c === "\n") endRow();
    else field += c;
  }
  if (field !== "" || quoted || row.length > 0) endRow();
  return rows;
}

/* ───────────────────────── shared helpers ───────────────────────── */

type Coll<T> = T[] | Record<string, T> | null | undefined;
const asArray = <T>(c: Coll<T>): T[] => (!c ? [] : Array.isArray(c) ? c : Object.values(c));
function indexById<T extends { id: string }>(c: Coll<T>): Record<string, T> {
  const out: Record<string, T> = {};
  for (const x of asArray(c)) if (x && x.id) out[x.id] = x;
  return out;
}

export type CsvUser = { id: string; name?: string; email?: string };
export type CsvLabel = { id: string; name: string; tone?: string };
export type CsvField = { id: string; name: string; type: string; options?: string[] };
export type CsvBoard = { id: string; name?: string; labels?: CsvLabel[]; fields?: CsvField[]; listOrder?: string[] };
export type CsvList = { id: string; name: string; boardId?: string };
export type CsvTask = {
  id: string;
  key?: string;
  boardId: string;
  listId: string;
  title: string;
  description?: string | null;
  assigneeIds?: string[];
  priority?: string | null;
  labelIds?: string[];
  startDate?: string | null;
  dueDate?: string | null;
  dueTime?: string | null;
  done?: boolean;
  estimate?: number | null;
  timeLogs?: { minutes?: number | null }[];
  custom?: Record<string, unknown>;
};

/** Minutes → "h:mm" (e.g. 90 → "1:30"). */
export function fmtHM(minutes: number | null | undefined): string {
  if (minutes == null || !Number.isFinite(minutes)) return "";
  const m = Math.max(0, Math.round(minutes));
  return `${Math.floor(m / 60)}:${String(m % 60).padStart(2, "0")}`;
}

const priorityLabel = (p?: string | null): string => {
  if (!p || p === "none") return "";
  return PRIORITIES.find((x) => x.value === p)?.label ?? p;
};

/* ───────────────────────── export ───────────────────────── */

export const TASK_CSV_COLUMNS = [
  "Key", "Title", "Board", "List", "Status", "Assignees", "Assignee emails", "Labels", "Priority",
  "Start date", "Due date", "Due time", "Estimate (h:mm)", "Tracked (h:mm)", "Description",
];

type FieldColumn = { header: string; type: string; ids: string[] };

/**
 * Build field columns. Fields that share a name and type across boards (e.g. every board has
 * a "Size" dropdown) share one column; same-named fields of different types are disambiguated
 * with the board name.
 */
function fieldColumns(boardsUsed: CsvBoard[], explicit?: CsvField[]): FieldColumn[] {
  const entries: { f: CsvField; board?: CsvBoard }[] = explicit
    ? explicit.map((f) => ({ f }))
    : boardsUsed.flatMap((b) => (b.fields || []).map((f) => ({ f, board: b })));
  const cols: FieldColumn[] = [];
  const byKey = new Map<string, FieldColumn>();
  for (const { f, board } of entries) {
    const key = f.name.trim().toLowerCase() + "\u0000" + f.type;
    const hit = byKey.get(key);
    if (hit) {
      if (!hit.ids.includes(f.id)) hit.ids.push(f.id);
      continue;
    }
    const clash = cols.some((c) => c.header.toLowerCase() === f.name.trim().toLowerCase());
    const col = { header: clash && board?.name ? `${f.name} (${board.name})` : f.name, type: f.type, ids: [f.id] };
    cols.push(col);
    byKey.set(key, col);
  }
  return cols;
}

function fieldValue(col: FieldColumn, task: CsvTask, boardFieldIds: Set<string> | null): string {
  const custom = task.custom || {};
  const id = col.ids.find((x) => custom[x] !== undefined && custom[x] !== null && custom[x] !== "");
  if (col.type === "checkbox") {
    const applies = boardFieldIds === null || col.ids.some((x) => boardFieldIds.has(x));
    if (!applies) return "";
    return id && custom[id] ? "Yes" : "No";
  }
  if (!id) return "";
  const v = custom[id];
  if (Array.isArray(v)) return v.map((x) => String(x)).join("; ");
  if (typeof v === "object") return JSON.stringify(v);
  return String(v);
}

export function tasksToCsv({
  tasks,
  boards,
  lists,
  users,
  fields,
}: {
  tasks: Coll<CsvTask>;
  boards: Coll<CsvBoard>;
  lists: Coll<CsvList>;
  users: Coll<CsvUser>;
  fields?: CsvField[];
}): string {
  const taskArr = asArray(tasks);
  const B = indexById(boards);
  const L = indexById(lists);
  const U = indexById(users);
  const boardsUsed: CsvBoard[] = [];
  for (const t of taskArr) {
    const b = B[t.boardId];
    if (b && !boardsUsed.includes(b)) boardsUsed.push(b);
  }
  const cols = fieldColumns(boardsUsed, fields);
  const rows: CsvCell[][] = [[...TASK_CSV_COLUMNS, ...cols.map((c) => c.header)]];
  for (const t of taskArr) {
    const b = B[t.boardId];
    const people = (t.assigneeIds || []).map((id) => U[id]).filter(Boolean);
    const labels = (t.labelIds || [])
      .map((id) => (b?.labels || []).find((l) => l.id === id)?.name)
      .filter((x): x is string => !!x);
    const tracked = (t.timeLogs || []).reduce((s, l) => s + (Number(l?.minutes) || 0), 0);
    const boardFieldIds = fields ? null : new Set((b?.fields || []).map((f) => f.id));
    rows.push([
      t.key ?? "",
      t.title ?? "",
      b?.name ?? "",
      L[t.listId]?.name ?? "",
      t.done ? "Done" : "Open",
      people.map((u) => u.name || u.email || "").filter(Boolean).join("; "),
      people.map((u) => u.email || "").filter(Boolean).join("; "),
      labels.join("; "),
      priorityLabel(t.priority),
      t.startDate ?? "",
      t.dueDate ?? "",
      t.dueDate ? t.dueTime ?? "" : "",
      t.estimate ? fmtHM(t.estimate) : "",
      tracked > 0 ? fmtHM(tracked) : "",
      t.description ?? "",
      ...cols.map((c) => fieldValue(c, t, boardFieldIds)),
    ]);
  }
  return toCsv(rows);
}

/* ───────────────────────── import ───────────────────────── */

export type TaskDraft = {
  title: string;
  listId: string;
  assigneeIds: string[];
  labelIds: string[];
  priority: string;
  startDate: string | null;
  dueDate: string | null;
  dueTime: string | null;
  description: string;
};

const pad2 = (n: number) => String(n).padStart(2, "0");
const daysIn = (y: number, m: number) => new Date(Date.UTC(y, m, 0)).getUTCDate(); // m is 1-based

function isoOf(y: number, m: number, d: number): string | null {
  if (!(y >= 1000 && y <= 9999 && m >= 1 && m <= 12 && d >= 1 && d <= daysIn(y, m))) return null;
  return `${y}-${pad2(m)}-${pad2(d)}`;
}

function monthIndex(name: string): number {
  const n = name.toLowerCase().replace(/\.$/, "");
  if (n.length < 3) return -1;
  const i = MON.findIndex((m) => m.toLowerCase() === n.slice(0, 3));
  if (i < 0) return -1;
  const long = ["january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december"][i];
  return long.startsWith(n) || n === "sept" ? i + 1 : -1;
}

/** Parse "14:30", "2:30 pm", "2pm", "14:30:00" → "HH:MM". */
export function parseTimeCell(raw: string): string | null {
  const m = raw.trim().match(/^(\d{1,2})(?::(\d{2}))?(?::\d{2})?\s*([ap])\.?\s*m?\.?$/i) || raw.trim().match(/^(\d{1,2}):(\d{2})(?::\d{2})?$/);
  if (!m) return null;
  let h = Number(m[1]);
  const min = m[2] ? Number(m[2]) : 0;
  const ap = m[3]?.toLowerCase();
  if (ap) {
    if (h < 1 || h > 12) return null;
    h = (h % 12) + (ap === "p" ? 12 : 0);
  }
  if (h > 23 || min > 59) return null;
  return `${pad2(h)}:${pad2(min)}`;
}

/**
 * Parse a date cell. Accepts YYYY-MM-DD, M/D/YYYY (US order), "D Mon YYYY" and "Mon D, YYYY"
 * (month names abbreviated or in full), optionally followed by a time ("2026-10-14 14:30",
 * "2026-10-14T09:00"). Returns null for anything else or impossible dates (Feb 30).
 */
export function parseDateCell(raw: string): { date: string; time: string | null } | null {
  let s = raw.trim();
  if (!s) return null;
  let time: string | null = null;
  const tm = s.match(/^(.*?\d{4}(?:-\d{1,2}-\d{1,2})?)(?:[T ]|,\s*)(\d{1,2}(?::\d{2}){0,2}\s*(?:[ap]\.?m?\.?)?)$/i);
  if (tm) {
    const t = parseTimeCell(tm[2]);
    if (t) {
      time = t;
      s = tm[1].trim();
    }
  }
  let m: RegExpMatchArray | null;
  let date: string | null = null;
  if ((m = s.match(/^(\d{4})-(\d{1,2})-(\d{1,2})$/))) date = isoOf(+m[1], +m[2], +m[3]);
  else if ((m = s.match(/^(\d{1,2})\/(\d{1,2})\/(\d{4})$/))) date = isoOf(+m[3], +m[1], +m[2]);
  else if ((m = s.match(/^(\d{1,2})(?:st|nd|rd|th)?\s+([A-Za-z]+\.?),?\s+(\d{4})$/))) {
    const mo = monthIndex(m[2]);
    date = mo > 0 ? isoOf(+m[3], mo, +m[1]) : null;
  } else if ((m = s.match(/^([A-Za-z]+\.?)\s+(\d{1,2})(?:st|nd|rd|th)?,?\s+(\d{4})$/))) {
    const mo = monthIndex(m[1]);
    date = mo > 0 ? isoOf(+m[3], mo, +m[2]) : null;
  }
  return date ? { date, time } : null;
}

type Col = "title" | "list" | "status" | "due" | "dueTime" | "start" | "assignees" | "assigneeEmails" | "labels" | "priority" | "description";
const HEADER_ALIASES: Record<Col, string[]> = {
  title: ["title", "name", "task", "task name", "summary"],
  list: ["list", "column", "list name"],
  status: ["status", "state", "stage"],
  due: ["due", "due date", "deadline", "due on"],
  dueTime: ["due time", "time"],
  start: ["start", "start date", "starts"],
  assignees: ["assignee", "assignees", "owner", "owners", "assigned to"],
  assigneeEmails: ["assignee emails", "assignee email", "email", "emails"],
  labels: ["label", "labels", "tags", "tag"],
  priority: ["priority"],
  description: ["description", "notes", "note", "details"],
};
// Columns our own export writes that import intentionally ignores (no warning).
const KNOWN_IGNORED = new Set(["key", "board", "estimate (h:mm)", "tracked (h:mm)", "estimate", "tracked"]);

const normHeader = (h: string) => h.replace(/^﻿/, "").trim().toLowerCase().replace(/\s+/g, " ");
// Undo the formula-injection guard `toCsv` adds, so exports round-trip.
const unguard = (s: string) => (/^'[=+\-@\t\r]/.test(s) ? s.slice(1) : s);
const splitMulti = (s: string) => s.split(/[;,\n]/).map((x) => x.trim()).filter(Boolean);

export function csvToTaskDrafts(
  text: string,
  { board, lists, users }: { board: CsvBoard; lists: Coll<CsvList>; users: Coll<CsvUser> },
): { drafts: TaskDraft[]; warnings: string[] } {
  const warnings: string[] = [];
  const drafts: TaskDraft[] = [];
  const rows = parseCsv(text);
  const isBlank = (r: string[]) => r.every((c) => c.trim() === "");
  const headerIdx = rows.findIndex((r) => !isBlank(r));
  if (headerIdx < 0) {
    warnings.push("The file is empty.");
    return { drafts, warnings };
  }

  // Map headers → columns (first matching header wins).
  const header = rows[headerIdx].map(normHeader);
  const at: Partial<Record<Col, number>> = {};
  const ignored: string[] = [];
  header.forEach((h, i) => {
    const col = (Object.keys(HEADER_ALIASES) as Col[]).find((k) => HEADER_ALIASES[k].includes(h));
    if (col && at[col] === undefined) at[col] = i;
    else if (!col && h && !KNOWN_IGNORED.has(h)) ignored.push(rows[headerIdx][i].trim());
  });
  if (at.title === undefined) {
    warnings.push('No title column found. Add a column named "Title", "Name" or "Task".');
    return { drafts, warnings };
  }
  // Our export has both List (the column) and Status (Open/Done); prefer List when present and
  // ignore Status silently (drafts have no done flag).
  const listCol = at.list ?? at.status;
  if (ignored.length) warnings.push(`Ignored column${ignored.length > 1 ? "s" : ""}: ${ignored.join(", ")}.`);

  // Board lists in board order.
  const allLists = asArray(lists).filter((l) => !l.boardId || l.boardId === board.id);
  const order = board.listOrder || [];
  const boardLists = order.length
    ? [...order.map((id) => allLists.find((l) => l.id === id)).filter((l): l is CsvList => !!l), ...allLists.filter((l) => !order.includes(l.id))]
    : allLists;
  if (!boardLists.length) {
    warnings.push("This board has no lists to import into.");
    return { drafts, warnings };
  }
  const firstList = boardLists[0];
  const userArr = asArray(users);
  const labels = board.labels || [];

  for (let r = headerIdx + 1; r < rows.length; r++) {
    const row = rows[r];
    if (isBlank(row)) continue;
    const line = r + 1;
    const cell = (c: Col | number | undefined) => {
      const i = typeof c === "number" ? c : c === undefined ? undefined : at[c];
      return i === undefined ? "" : unguard((row[i] ?? "").trim());
    };
    const title = cell("title");
    if (!title) {
      warnings.push(`Row ${line}: no title, skipped.`);
      continue;
    }

    // List
    let listId = firstList.id;
    const listName = cell(listCol);
    if (listName) {
      const hit = boardLists.find((l) => l.name.trim().toLowerCase() === listName.toLowerCase());
      if (hit) listId = hit.id;
      else warnings.push(`Row ${line}: list "${listName}" not found, added to "${firstList.name}".`);
    }

    // Assignees: emails column first, then names; each token matched by email, then name.
    const tokens = splitMulti(cell("assigneeEmails") || cell("assignees"));
    const assigneeIds: string[] = [];
    for (const tok of tokens) {
      const low = tok.toLowerCase();
      const u = userArr.find((x) => (x.email || "").toLowerCase() === low) || userArr.find((x) => (x.name || "").trim().toLowerCase() === low);
      if (!u) warnings.push(`Row ${line}: assignee "${tok}" not found, skipped.`);
      else if (!assigneeIds.includes(u.id)) assigneeIds.push(u.id);
    }

    // Labels: matched by name; unknown ones are reported, not created.
    const labelIds: string[] = [];
    for (const name of splitMulti(cell("labels"))) {
      const l = labels.find((x) => x.name.trim().toLowerCase() === name.toLowerCase());
      if (!l) warnings.push(`Row ${line}: label "${name}" doesn't exist on this board, skipped.`);
      else if (!labelIds.includes(l.id)) labelIds.push(l.id);
    }

    // Priority
    let priority = "none";
    const pr = cell("priority").toLowerCase();
    if (pr) {
      const p = PRIORITIES.find((x) => x.value === pr || x.label.toLowerCase() === pr);
      if (p) priority = p.value;
      else warnings.push(`Row ${line}: priority "${cell("priority")}" not recognised, set to None.`);
    }

    // Dates
    const dateOf = (col: Col, what: string) => {
      const raw = cell(col);
      if (!raw) return null;
      const d = parseDateCell(raw);
      if (!d) warnings.push(`Row ${line}: ${what} "${raw}" isn't a date we understand (use YYYY-MM-DD), skipped.`);
      return d;
    };
    const start = dateOf("start", "start date");
    const due = dateOf("due", "due date");
    let dueTime: string | null = due?.time ?? null;
    const rawTime = cell("dueTime");
    if (rawTime) {
      const t = parseTimeCell(rawTime);
      if (!t) warnings.push(`Row ${line}: due time "${rawTime}" not recognised, skipped.`);
      else if (!due) warnings.push(`Row ${line}: due time ignored because there is no due date.`);
      else dueTime = t;
    }
    let startDate = start?.date ?? null;
    if (startDate && due && startDate > due.date) {
      warnings.push(`Row ${line}: start date is after the due date, start date dropped.`);
      startDate = null;
    }

    drafts.push({
      title,
      listId,
      assigneeIds,
      labelIds,
      priority,
      startDate,
      dueDate: due?.date ?? null,
      dueTime: due ? dueTime : null,
      description: cell("description"),
    });
  }
  return { drafts, warnings };
}
