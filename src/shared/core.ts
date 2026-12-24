/* Taskeni core — dates, recurrence math, labels, file kinds, board templates, and access rules.
   Pure functions shared by the browser app and the Convex backend. No DOM, no storage. */

/* ───────────────────────── ids ───────────────────────── */
let _n = 0;
export const uid = (p = "x"): string =>
  p + "_" + Date.now().toString(36) + "_" + (_n++).toString(36) + Math.random().toString(36).slice(2, 6);

/* ───────────────────────── dates (local, 'YYYY-MM-DD') ───────────────────────── */
const pad = (n: number) => String(n).padStart(2, "0");
export const toISO = (d: Date): string => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
export const fromISO = (s: string): Date => {
  const [y, m, d] = String(s).split("-").map(Number);
  return new Date(y, m - 1, d);
};
export const todayISO = (): string => toISO(new Date());
/** Today's date in an IANA time zone, e.g. for a workspace scheduled on the server. */
export function todayInZone(timeZone: string | undefined, at: number = Date.now()): string {
  try {
    const parts = new Intl.DateTimeFormat("en-CA", { timeZone: timeZone || "UTC", year: "numeric", month: "2-digit", day: "2-digit" }).formatToParts(new Date(at));
    const get = (t: string) => parts.find((p) => p.type === t)?.value ?? "";
    return `${get("year")}-${get("month")}-${get("day")}`;
  } catch {
    return toISO(new Date(at));
  }
}
export const addDays = (s: string, n: number): string => {
  const d = fromISO(s);
  d.setDate(d.getDate() + n);
  return toISO(d);
};
export const lastDayOfMonth = (y: number, m: number): number => new Date(y, m + 1, 0).getDate();
export function addMonthsClamped(s: string, n: number, preferDay?: number): string {
  const d = fromISO(s);
  const day = preferDay || d.getDate();
  const y = d.getFullYear();
  const m = d.getMonth() + n;
  const ny = y + Math.floor(m / 12);
  const nm = ((m % 12) + 12) % 12;
  return `${ny}-${pad(nm + 1)}-${pad(Math.min(day, lastDayOfMonth(ny, nm)))}`;
}
export const MON = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
export const MON_LONG = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"];
export const DOW = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
export const DOW_LONG = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"];
export const fmtShort = (s?: string | null): string => {
  if (!s) return "";
  const d = fromISO(s);
  return `${MON[d.getMonth()]} ${d.getDate()}`;
};
export const fmtLong = (s?: string | null): string => {
  if (!s) return "";
  const d = fromISO(s);
  return `${MON[d.getMonth()]} ${d.getDate()}, ${d.getFullYear()}`;
};
export const fmtWeekdayLong = (s?: string | null): string => {
  if (!s) return "";
  const d = fromISO(s);
  return `${DOW[d.getDay()]}, ${MON[d.getMonth()]} ${d.getDate()}`;
};
export function fmtTime(hhmm?: string | null): string {
  if (!hhmm) return "";
  const [h, m] = hhmm.split(":").map(Number);
  const ap = h >= 12 ? "PM" : "AM";
  const h12 = h % 12 === 0 ? 12 : h % 12;
  return `${h12}:${pad(m)} ${ap}`;
}
/** Relative label for board chips: Today / Tomorrow / Yesterday / Sep 18 */
export function dueLabel(iso: string | null | undefined, today: string): string {
  if (!iso) return "";
  if (iso === today) return "Today";
  if (iso === addDays(today, 1)) return "Tomorrow";
  if (iso === addDays(today, -1)) return "Yesterday";
  return fmtShort(iso);
}
export function dueStatus(iso: string | null | undefined, today: string, done?: boolean): string {
  if (!iso) return "later";
  if (done) return "done";
  if (iso < today) return "overdue";
  if (iso === today) return "today";
  if (iso <= addDays(today, 3)) return "soon";
  return "later";
}
export function relTime(at: number, nowMs?: number): string {
  const now = nowMs || Date.now();
  const s = Math.max(1, Math.round((now - at) / 1000));
  if (s < 60) return "just now";
  const m = Math.round(s / 60);
  if (m < 60) return m === 1 ? "1 minute ago" : `${m} minutes ago`;
  const h = Math.round(m / 60);
  if (h < 24) return h === 1 ? "1 hour ago" : `${h} hours ago`;
  const d = Math.round(h / 24);
  if (d < 7) return d === 1 ? "yesterday" : `${d} days ago`;
  return fmtLong(toISO(new Date(at)));
}
/** `weekStart`: 0 for weeks that start on Sunday, 1 for Monday (Settings → Preferences). */
export const monthGrid = (year: number, month: number, weekStart: 0 | 1 = 0): string[] => {
  const first = new Date(year, month, 1);
  const startISO = addDays(toISO(first), -((first.getDay() - weekStart + 7) % 7));
  return Array.from({ length: 42 }, (_, i) => addDays(startISO, i));
};
export const weekGrid = (anchorISO: string, weekStart: 0 | 1 = 0): string[] => {
  const start = addDays(anchorISO, -((fromISO(anchorISO).getDay() - weekStart + 7) % 7));
  return Array.from({ length: 7 }, (_, i) => addDays(start, i));
};

/* ───────────────────────── recurrence ───────────────────────── */
export type RecurrenceRule = {
  freq: "daily" | "weekdays" | "weekly" | "monthly" | "custom";
  interval?: number;
  unit?: "day" | "week" | "month";
  weekdays?: number[];
  monthDay?: number;
  startDate: string;
  time?: string;
  end?: { type: "never" | "on" | "after"; date?: string; count?: number };
};
export type Series = {
  rule: RecurrenceRule;
  skipped?: string[];
};

export const LOOKAHEAD_DAYS = 7; // how far ahead the scheduler materializes occurrences

export function enumerateOccurrences(rule: RecurrenceRule | null | undefined, { until, max = 600 }: { until?: string; max?: number } = {}): string[] {
  const res: string[] = [];
  if (!rule || !rule.startDate) return res;
  const end = rule.end || { type: "never" };
  const stopOn = (iso: string) => end.type === "on" && !!end.date && iso > end.date;
  const countHit = () => end.type === "after" && res.length >= (end.count || 1);
  const freq = rule.freq;
  const weeklyish = freq === "weekly" || (freq === "custom" && rule.unit === "week");
  if (weeklyish) {
    const interval = Math.max(1, rule.interval || 1);
    const days = rule.weekdays && rule.weekdays.length ? [...rule.weekdays].sort((a, b) => a - b) : [fromISO(rule.startDate).getDay()];
    let weekStart = addDays(rule.startDate, -fromISO(rule.startDate).getDay());
    for (let guard = 0; guard < 520; guard++) {
      for (const wd of days) {
        const iso = addDays(weekStart, wd);
        if (iso < rule.startDate) continue;
        if (stopOn(iso)) return res;
        res.push(iso);
        if (countHit() || res.length >= max) return res;
      }
      if (until && weekStart > until) return res;
      weekStart = addDays(weekStart, 7 * interval);
    }
    return res;
  }
  let cur = rule.startDate;
  for (let guard = 0; guard < 1400; guard++) {
    let ok = true;
    if (freq === "weekdays") {
      const wd = fromISO(cur).getDay();
      ok = wd >= 1 && wd <= 5;
    }
    if (ok) {
      if (stopOn(cur)) return res;
      res.push(cur);
      if (countHit() || res.length >= max) return res;
    }
    if (until && cur > until) return res;
    if (freq === "monthly") cur = addMonthsClamped(cur, Math.max(1, rule.interval || 1), rule.monthDay);
    else if (freq === "custom" && rule.unit === "month") cur = addMonthsClamped(cur, Math.max(1, rule.interval || 1), rule.monthDay);
    else if (freq === "custom" && rule.unit === "day") cur = addDays(cur, Math.max(1, rule.interval || 1));
    else cur = addDays(cur, 1);
  }
  return res;
}

/** True when a monthly rule's preferred day doesn't exist in that date's month. */
export function isClampedDate(rule: RecurrenceRule | null | undefined, iso: string): boolean {
  if (!rule) return false;
  const monthly = rule.freq === "monthly" || (rule.freq === "custom" && rule.unit === "month");
  if (!monthly || !rule.monthDay) return false;
  const d = fromISO(iso);
  return rule.monthDay > lastDayOfMonth(d.getFullYear(), d.getMonth());
}

export function summarizeRule(rule: RecurrenceRule | null | undefined): string {
  if (!rule) return "Does not repeat";
  const i = Math.max(1, rule.interval || 1);
  let base: string;
  if (rule.freq === "daily") base = "Daily";
  else if (rule.freq === "weekdays") base = "Every weekday";
  else if (rule.freq === "weekly") {
    const days = (rule.weekdays && rule.weekdays.length ? rule.weekdays : [fromISO(rule.startDate).getDay()])
      .slice()
      .sort((a, b) => a - b)
      .map((d) => DOW[d])
      .join(", ");
    base = `Weekly on ${days}`;
  } else if (rule.freq === "monthly") base = `Monthly on day ${rule.monthDay || fromISO(rule.startDate).getDate()}`;
  else if (rule.freq === "custom") {
    const unit = rule.unit === "month" ? "month" : rule.unit === "week" ? "week" : "day";
    base = i === 1 ? `Every ${unit}` : `Every ${i} ${unit}s`;
    if (rule.unit === "week" && rule.weekdays && rule.weekdays.length)
      base += ` on ${rule.weekdays.slice().sort((a, b) => a - b).map((d) => DOW[d]).join(", ")}`;
  } else base = "Custom";
  const end = rule.end || { type: "never" };
  if (end.type === "on" && end.date) base += `, until ${fmtLong(end.date)}`;
  if (end.type === "after" && end.count) base += `, ${end.count} times`;
  return base;
}

export function shortCadence(rule: RecurrenceRule | null | undefined): string {
  if (!rule) return "";
  if (rule.freq === "daily") return "Daily";
  if (rule.freq === "weekdays") return "Weekdays";
  if (rule.freq === "weekly") return "Weekly";
  if (rule.freq === "monthly") return "Monthly";
  const i = Math.max(1, rule.interval || 1);
  return `Every ${i} ${rule.unit || "day"}${i > 1 ? "s" : ""}`;
}

export function nextOccurrence(series: Series, afterISO: string): string | null {
  const all = enumerateOccurrences(series.rule, { max: 400 });
  const skipped = series.skipped || [];
  return all.find((d) => d > afterISO && !skipped.includes(d)) || null;
}
export function upcomingOccurrences(series: Series, fromDate: string, n = 5): string[] {
  const all = enumerateOccurrences(series.rule, { max: 400 });
  const skipped = series.skipped || [];
  return all.filter((d) => d >= fromDate && !skipped.includes(d)).slice(0, n);
}

/* ───────────────────────── labels / priorities ───────────────────────── */
export const PRIORITIES = [
  { value: "none", label: "None" },
  { value: "low", label: "Low" },
  { value: "medium", label: "Medium" },
  { value: "high", label: "High" },
  { value: "urgent", label: "Urgent" },
];
export const LABEL_TONES = ["blue", "teal", "lavender", "amber", "orange", "danger", "gray"];

/** The first label colour the board isn't using yet (LABEL_TONES order); round again once all are used. */
export function nextLabelTone(labels: { tone?: string }[]): string {
  const used = new Set(labels.map((l) => l.tone));
  return LABEL_TONES.find((t) => !used.has(t)) ?? LABEL_TONES[labels.length % LABEL_TONES.length];
}

/** Names a label can't take, because they read as a task field (compared trimmed, case-insensitive). */
export const RESERVED_LABEL_NAMES = ["priority", "due", "due date", "start", "start date", "assignee", "assignees", "list", "status", "done"];

/**
 * What's wrong with a label name on a board, or "" when it's fine (an empty name is "" too; callers
 * treat empty as "nothing to save"). `selfId` is the label being renamed, so it doesn't clash with itself.
 * Same rule on the web, the native apps and the server (convex/lib/service.ts).
 */
export function labelNameProblem(name: string, labels: { id: string; name: string }[], selfId?: string): string {
  const n = String(name || "").trim();
  if (!n) return "";
  const key = n.toLowerCase();
  if (RESERVED_LABEL_NAMES.includes(key)) return `“${n}” is already a task field`;
  if (labels.some((l) => l.id !== selfId && String(l.name || "").trim().toLowerCase() === key)) return "This board has that label";
  return "";
}

/* ───────────────────────── file kinds ───────────────────────── */
export function fileKind(name: string, mime?: string): string {
  const ext = (name.split(".").pop() || "").toLowerCase();
  const m = mime || "";
  if (m.startsWith("image/") || ["png", "jpg", "jpeg", "gif", "webp", "svg", "avif"].includes(ext)) return "image";
  if (ext === "pdf" || m === "application/pdf") return "pdf";
  if (m.startsWith("video/") || ["mp4", "webm", "ogg", "mov"].includes(ext)) return "video";
  if (["txt", "md", "csv", "json", "js", "jsx", "ts", "tsx", "css", "html", "log", "yml", "yaml", "py", "rb", "go", "sh"].includes(ext) || m.startsWith("text/")) return "text";
  if (["fig", "sketch", "xd"].includes(ext)) return "design";
  if (["doc", "docx", "xls", "xlsx", "ppt", "pptx"].includes(ext)) return "office";
  return "other";
}
export const TILE_KIND: Record<string, string> = { image: "image", pdf: "pdf", video: "doc", text: "doc", design: "figma", office: "sheet", other: "link" };
export function fmtBytes(b?: number | null): string {
  if (b == null) return "";
  if (b < 1024) return b + " B";
  if (b < 1024 * 1024) return (b / 1024).toFixed(b < 10240 ? 1 : 0) + " KB";
  return (b / 1048576).toFixed(1) + " MB";
}
export const previewable = (k: string): boolean => ["image", "pdf", "video", "text"].includes(k);

/* ───────────────────────── access ───────────────────────── */
export type Role = "owner" | "admin" | "member" | "guest";
export type BoardAccessShape = { wsId: string; visibility: string; memberIds: string[] };
/** Workspace boards are open to every member; private boards (and every board, for guests) need explicit membership. */
export function canSeeBoardWith(board: BoardAccessShape, role: Role | null | undefined, userId: string): boolean {
  if (!role) return false;
  if (role === "guest") return board.memberIds.includes(userId);
  if (board.visibility === "workspace") return true;
  return board.memberIds.includes(userId);
}

/* ───────────────────────── board icons ───────────────────────── */
/** The icons a board can have (all from the design system's Lucide set): [name, label]. */
export const BOARD_ICONS: [string, string][] = [
  ["columns-3", "Columns"], ["layout-grid", "Grid"], ["list", "List"], ["table-2", "Table"], ["calendar", "Calendar"],
  ["calendar-days", "Schedule"], ["clock", "Clock"], ["repeat", "Recurring"], ["star", "Star"], ["flag", "Flag"],
  ["folder", "Folder"], ["inbox", "Inbox"], ["tag", "Tag"], ["users", "Team"], ["user", "Person"],
  ["house", "Home"], ["settings", "Settings"], ["sliders-horizontal", "Controls"], ["message-square", "Messages"], ["paperclip", "Files"],
  ["link", "Link"], ["lock", "Lock"], ["eye", "Review"], ["bell", "Alerts"], ["search", "Research"],
  ["pencil", "Writing"], ["copy", "Copies"], ["upload", "Upload"], ["download", "Download"], ["circle-check", "Checklist"],
  ["palette", "Design"], ["calculator", "Accounting"], ["megaphone", "Marketing"], ["briefcase", "Business"], ["code", "Engineering"],
  ["rocket", "Launch"], ["shopping-cart", "Sales"], ["headphones", "Support"], ["graduation-cap", "Hiring"], ["chart-column", "Analytics"],
];

/* ───────────────────────── templates for a first board ───────────────────────── */
export type BoardTemplate = {
  id: string;
  name: string;
  description: string;
  icon: string;
  /** Optional tile colour (a key from ./boardColors); without one the board gets an automatic colour. */
  color?: string;
  lists: string[];
  labels: [string, string][];
  tasks: [number, string][];
};
export const BOARD_TEMPLATES: BoardTemplate[] = [
  { id: "blank", name: "Blank board", description: "Start with three empty lists.", icon: "columns-3",
    lists: ["To do", "In progress", "Done"], labels: [["Follow-up", "gray"]], tasks: [] },
  { id: "sprint", name: "Development sprint", description: "Backlog through release, with a review step.", icon: "columns-3",
    lists: ["Backlog", "To do", "In progress", "In review", "Done"],
    labels: [["Frontend", "blue"], ["Backend", "teal"], ["Bug", "danger"], ["Chore", "gray"]],
    tasks: [[1, "Set the sprint goal"], [1, "Break down the top backlog item"], [0, "Collect bugs from last release"]] },
  { id: "design", name: "Design workflow", description: "Ideas through handoff, with a review gate.", icon: "layout-grid",
    lists: ["Ideas", "In design", "Review", "Shipped"],
    labels: [["UX", "lavender"], ["Visual", "orange"], ["Research", "teal"], ["Handoff", "blue"]],
    tasks: [[0, "Collect reference screens"], [1, "Draft the first flow"], [2, "Book a critique"]] },
  { id: "campaign", name: "Marketing campaign", description: "Planning through published, with an approval step.", icon: "folder",
    lists: ["Planning", "In progress", "Needs review", "Published"],
    labels: [["Email", "amber"], ["Social", "blue"], ["Content", "teal"], ["Launch", "orange"]],
    tasks: [[0, "Write the campaign brief"], [0, "Pick the launch date"], [1, "Draft the announcement email"]] },
  { id: "general", name: "General team project", description: "A simple three-stage board for any team.", icon: "list",
    lists: ["To do", "Doing", "Done"], labels: [["Urgent", "danger"], ["Waiting", "amber"], ["Nice to have", "gray"]],
    tasks: [[0, "Agree on the goal"], [0, "List the first three steps"], [1, "Pick an owner"]] },
];
