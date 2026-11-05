import { BOARD_ICONS, BOARD_TEMPLATES, fmtLong, fromISO, fmtTime, LABEL_TONES, PRIORITIES, summarizeRule, todayInZone, type RecurrenceRule } from "../../src/shared/core";

/*
 * Keni AI: checking what the model proposes. The model only ever names things (task keys and
 * titles; board, list, label, field, rule, and people names); every change is resolved here
 * against what the person can see and edit, and anything that doesn't resolve, isn't one of the
 * allowed kinds, or needs a role the person doesn't have is dropped with a reason.
 *
 * A batch can build on itself: create a board, then lists on it, tasks in those lists, and a
 * label those tasks use. Each change is checked against a working copy that already includes
 * the earlier changes; things created in the batch get a temporary id ("new:…"), each change
 * lists the earlier changes it needs (`deps`), and the app maps temporary ids to real ones when
 * it applies them (src/app-view/features/assistant/apply.js).
 *
 * Never allowed: deleting anything (tasks, comments, lists, boards, labels, people), billing or
 * plans, ownership, or anything outside this workspace. Archiving is allowed because it can be
 * restored.
 */

export const CHANGE_TYPES = [
  // tasks
  "create", "move", "rename", "describe", "due", "start", "reminder", "snooze", "repeat", "assign", "unassign", "follow", "unfollow",
  "label", "unlabel", "priority", "complete", "reopen", "comment", "checklist", "check", "uncheck", "block", "unblock",
  "estimate", "log_time", "field", "archive_task",
  // board structure
  "create_board", "rename_board", "describe_board", "board_icon", "board_visibility", "archive_board",
  "create_list", "rename_list", "reorder_list", "wip_limit", "archive_list", "create_label", "rename_label",
  // people, settings, rules, sharing
  "invite", "set_role", "workspace_settings", "notification_setting", "automation", "share_link",
] as const;
export type ChangeType = (typeof CHANGE_TYPES)[number];

/** Kinds Undo can't take back: they send email, change access or settings, or run on the server. */
export const NOT_UNDOABLE: ReadonlySet<string> = new Set(["invite", "set_role", "workspace_settings", "notification_setting", "automation", "share_link"]);
/** Kinds that change the shape of a board; guests can't propose them. */
const STRUCTURE: ReadonlySet<string> = new Set([
  "create_board", "rename_board", "describe_board", "board_icon", "board_visibility", "archive_board",
  "create_list", "rename_list", "reorder_list", "wip_limit", "archive_list", "create_label", "rename_label",
]);
const MANAGERS_ONLY: ReadonlySet<string> = new Set(["invite", "set_role", "workspace_settings"]);

export const TRIGGER_TYPES = ["moved_to_list", "created_in_list", "label_added", "completed", "checklist_completed", "due_passed"] as const;
export const ACTION_TYPES = ["assign", "unassign", "add_label", "remove_label", "set_priority", "set_due", "move_to_list", "mark_done", "comment", "notify"] as const;
export const NOTIFY_SETTINGS: Record<string, string> = { assigned: "Assignments", mentions: "Mentions", comments: "Comments on tasks you follow", deadlines: "Deadlines" };
export const REMINDERS: Record<string, string> = { none: "no reminder", "0": "on the due date", "1": "1 day before", "2": "2 days before", "7": "1 week before" };

export type Role = "owner" | "admin" | "member" | "guest";
export type AssistantField = { id: string; name: string; type: string; options: string[] };
export type AssistantRule = { id: string; name: string; enabled: boolean; trigger?: unknown; actions?: unknown };
export type AssistantBoard = {
  id: string;
  name: string;
  lists: { id: string; name: string; wipLimit?: number | null }[]; // in board order, not archived
  completionListId: string | null;
  labels: { id: string; name: string }[];
  /** Who is on the board. Older callers pass null for a board everyone in the workspace can see. */
  memberIds: string[] | null;
  visibility?: "workspace" | "private";
  description?: string;
  icon?: string;
  creatorId?: string | null;
  fields?: AssistantField[];
  rules?: AssistantRule[];
};
export type AssistantChecklist = { id: string; title: string; items: { id: string; text: string; done: boolean }[] };
export type AssistantTask = {
  id: string; key: string; title: string; boardId: string; listId: string;
  assigneeIds: string[]; labelIds: string[]; dueDate: string | null; priority: string; done: boolean;
  dueTime?: string | null;
  startDate?: string | null;
  /** True when the model saw the whole description (so it may rewrite it, not only add to it). */
  descShown?: boolean;
  descLen?: number;
  checklists?: AssistantChecklist[];
  parentId?: string | null;
  blockedBy?: string[];
  estimate?: number | null;
  custom?: Record<string, unknown>;
  followers?: string[];
  reminder?: string | null;
  seriesId?: string | null;
  /** Snoozed until (YYYY-MM-DD), src/shared/snooze.ts. */
  snoozedUntil?: string | null;
};
export type AssistantPerson = { id: string; name: string; role?: Role; email?: string };
export type AssistantData = {
  boards: AssistantBoard[];
  tasks: AssistantTask[];
  people: AssistantPerson[];
  me?: { id: string; role: Role };
  workspace?: { name: string; timezone: string; defaultVisibility: string };
  plan?: { name: string; automations: boolean; shareLinks: boolean; memberLimit: number | null; seats: number; guestsPerBoard: number | null };
  /** Pending invitations (owners and admins only). */
  invites?: { email: string; role: string; boardId: string | null }[];
  notify?: Record<string, boolean>;
};

type Raw = Record<string, unknown>;
export type RawChange = Raw;

export type Change = {
  type: ChangeType;
  line: string;
  /** False when Undo can't take it back; the panel says so before Apply. */
  undoable: boolean;
  /** Something to know before applying (an email goes out, a link becomes public, …). */
  warn: string | null;
  /** Indexes of earlier changes in this list that this one needs. */
  deps: number[];
  /** The temporary id of what this change creates ("new:t1"), mapped to a real id on Apply. */
  newId: string | null;
  taskId: string | null;
  boardId: string | null;
  listId: string | null;
  date: string | null;
  userId: string | null;
  labelId: string | null;
  priority: string | null;
  title: string | null;
  body: string | null;
  [extra: string]: unknown;
};

const MAX_CHANGES = 30;
const s = (x: unknown) => (typeof x === "string" ? x.trim() : typeof x === "number" ? String(x) : "");
const strs = (x: unknown): string[] => (Array.isArray(x) ? x.map(s).filter(Boolean) : []);
const same = (a: string, b: string) => a.trim().toLowerCase() === b.trim().toLowerCase();
const quote = (t: string) => `‘${t.length > 60 ? t.slice(0, 59) + "…" : t}’`;
const clip = (t: string, n = 80) => (t.length > n ? t.slice(0, n - 1) + "…" : t);
const list = (xs: string[]) => (xs.length <= 1 ? xs.join("") : xs.slice(0, -1).join(", ") + " and " + xs[xs.length - 1]);
const PRIORITY_LABEL: Record<string, string> = Object.fromEntries(PRIORITIES.map((p) => [p.value, p.label]));
const ICONS = new Set(BOARD_ICONS.map(([n]) => n));
const DOW: Record<string, number> = { sun: 0, mon: 1, tue: 2, wed: 3, thu: 4, fri: 5, sat: 6 };
const isManager = (r: Role) => r === "owner" || r === "admin";

export function validDate(x: string) {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(x)) return false;
  const d = new Date(x + "T00:00:00Z");
  return !Number.isNaN(d.getTime()) && d.toISOString().slice(0, 10) === x;
}
const validTime = (x: string) => /^([01]\d|2[0-3]):[0-5]\d$/.test(x);
const validEmail = (x: string) => /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(x);
function validZone(z: string) {
  try {
    new Intl.DateTimeFormat("en-US", { timeZone: z });
    return true;
  } catch {
    return false;
  }
}
export function fmtMins(m: number) {
  m = Math.round(m || 0);
  if (!m) return "0m";
  const h = Math.floor(m / 60), r = m % 60;
  return (h ? h + "h" : "") + (h && r ? " " : "") + (r ? r + "m" : "");
}
function num(x: unknown): number | null {
  if (typeof x === "number" && Number.isFinite(x)) return x;
  if (typeof x === "string" && x.trim() !== "" && Number.isFinite(Number(x))) return Number(x);
  return null;
}
/** "1h 30m", "90", 90 → minutes. */
function minutesOf(x: unknown): number | null {
  const n = num(x);
  if (n !== null) return Math.round(n);
  const str = s(x).toLowerCase();
  const h = /(\d+(?:\.\d+)?)\s*h/.exec(str);
  const m = /(\d+)\s*m/.exec(str);
  if (!h && !m) return null;
  return Math.round((h ? Number(h[1]) * 60 : 0) + (m ? Number(m[1]) : 0));
}
function bool(x: unknown): boolean | null {
  if (typeof x === "boolean") return x;
  const t = s(x).toLowerCase();
  if (["true", "yes", "on", "1", "checked"].includes(t)) return true;
  if (["false", "no", "off", "0", "unchecked"].includes(t)) return false;
  return null;
}
const has = (r: Raw, k: string) => r[k] !== undefined && r[k] !== null && r[k] !== "";
/** The first of these fields the model filled in (it sometimes puts a value in the wrong slot). */
const first = (r: Raw, ...keys: string[]) => { for (const k of keys) if (has(r, k)) return r[k]; return undefined; };

type WBoard = Omit<AssistantBoard, "memberIds" | "lists" | "labels" | "fields" | "rules"> & {
  memberIds: string[]; visibility: "workspace" | "private";
  lists: { id: string; name: string; wipLimit: number | null }[];
  labels: { id: string; name: string }[];
  fields: AssistantField[]; rules: AssistantRule[];
  archived?: boolean;
};
type WTask = Required<Omit<AssistantTask, "custom">> & { custom: Record<string, unknown>; archived?: boolean };

/** Resolves and checks the model's proposed changes, in order. */
export function validateChanges(data: AssistantData, raw: RawChange[]): { changes: Change[]; dropped: string[] } {
  const changes: Change[] = [];
  const dropped: string[] = [];
  const me = data.me ?? { id: "", role: "member" as Role };
  const role = me.role;
  const plan = data.plan ?? { name: "your", automations: false, shareLinks: false, memberLimit: null, seats: 0, guestsPerBoard: null };
  const people = data.people.map((p) => ({ ...p }));
  const roleOf = (id: string): Role => people.find((p) => p.id === id)?.role ?? "member";

  // The working copy: what the workspace looks like after the changes accepted so far.
  const boards: WBoard[] = data.boards.map((b) => ({
    ...b,
    visibility: b.visibility ?? (b.memberIds ? "private" : "workspace"),
    memberIds: [...(b.memberIds ?? [])],
    lists: b.lists.map((l) => ({ ...l, wipLimit: l.wipLimit ?? null })),
    labels: b.labels.map((l) => ({ ...l })),
    fields: (b.fields ?? []).map((f) => ({ ...f, options: [...(f.options ?? [])] })),
    rules: (b.rules ?? []).map((r) => ({ ...r })),
    description: b.description ?? "",
    icon: b.icon ?? "columns-3",
    creatorId: b.creatorId ?? null,
  }));
  const boardById = new Map(boards.map((b) => [b.id, b]));
  const tasks: WTask[] = data.tasks.filter((t) => boardById.has(t.boardId)).map((t) => ({
    ...t,
    dueTime: t.dueTime ?? null, startDate: t.startDate ?? null, descShown: t.descShown ?? true, descLen: t.descLen ?? 0,
    checklists: (t.checklists ?? []).map((c) => ({ ...c, items: c.items.map((i) => ({ ...i })) })),
    parentId: t.parentId ?? null, blockedBy: [...(t.blockedBy ?? [])], estimate: t.estimate ?? null,
    custom: { ...(t.custom ?? {}) }, followers: [...(t.followers ?? [])], reminder: t.reminder ?? null, seriesId: t.seriesId ?? null,
    snoozedUntil: t.snoozedUntil ?? null,
  }));
  const invites = [...(data.invites ?? [])];
  const settings = { ...(data.workspace ?? { name: "", timezone: "UTC", defaultVisibility: "workspace" }) };
  const notify = { ...(data.notify ?? {}) };
  let seats = plan.seats + invites.filter((i) => i.role !== "guest").length;

  // Temporary ids for things this batch creates, and which change created each.
  let n = 0;
  const tmp = (kind: string) => `new:${kind}${++n}`;
  const made = new Map<string, number>();
  const seen = new Set<string>();

  const liveBoards = () => boards.filter((b) => !b.archived);
  const findBoard = (ref: string) => (ref ? liveBoards().find((b) => same(b.name, ref)) ?? null : null);
  const findList = (b: WBoard, ref: string) => (ref ? b.lists.find((l) => same(l.name, ref)) ?? null : null);
  const findLabel = (b: WBoard, ref: string) => (ref ? b.labels.find((l) => same(l.name, ref)) ?? null : null);
  const findTask = (ref: string) => {
    if (!ref) return null;
    const live = tasks.filter((t) => !t.archived && boardById.get(t.boardId) && !boardById.get(t.boardId)!.archived);
    const byKey = live.find((t) => t.key && same(t.key, ref));
    if (byKey) return byKey;
    const byTitle = live.filter((t) => same(t.title, ref));
    return byTitle.length === 1 ? byTitle[0] : null;
  };
  const canSee = (id: string, b: WBoard) => (roleOf(id) === "guest" || b.visibility === "private" ? b.memberIds.includes(id) : true);
  const findPerson = (ref: string, b?: WBoard) => {
    if (!ref) return null;
    if (/^(me|myself|i)$/i.test(ref)) {
      const self = people.find((p) => p.id === me.id);
      return self && (!b || canSee(self.id, b)) ? self : null;
    }
    const exact = people.filter((p) => same(p.name, ref) || (p.email && same(p.email, ref)));
    const first = people.filter((p) => same(p.name.split(/\s+/)[0] || "", ref));
    const pick = exact.length === 1 ? exact[0] : exact.length === 0 && first.length === 1 ? first[0] : null;
    return pick && (!b || canSee(pick.id, b)) ? pick : null;
  };
  const taskName = (t: WTask) => (t.key ? `${t.key} ${quote(t.title)}` : `the new task ${quote(t.title)}`);
  const depsOf = (...ids: (string | null | undefined)[]) => [...new Set(ids.filter((x): x is string => !!x && made.has(x)).map((x) => made.get(x)!))].sort((a, b) => a - b);

  const blank = { taskId: null, boardId: null, listId: null, date: null, userId: null, labelId: null, priority: null, title: null, body: null };
  /** Adds a resolved change (unless it repeats one already in the list). `refs` are the ids it builds on. */
  const push = (c: Partial<Change> & { type: ChangeType; line: string }, refs: (string | null | undefined)[] = []) => {
    const full = { ...blank, undoable: !NOT_UNDOABLE.has(c.type), warn: null, newId: null, ...c, deps: depsOf(...refs) } as Change;
    const sig = JSON.stringify({ ...full, line: undefined, newId: undefined, deps: undefined, listIds: undefined, labelIds: c.type === "create_board" ? undefined : full.labelIds, itemIds: undefined, checklistId: c.type === "checklist" ? undefined : full.checklistId });
    if (seen.has(sig)) return false;
    seen.add(sig);
    if (full.newId) made.set(full.newId, changes.length);
    changes.push(full);
    return true;
  };
  const refuse = (msg: string) => { dropped.push(msg); };

  for (const r0 of raw.slice(0, MAX_CHANGES * 2)) {
    if (changes.length >= MAX_CHANGES) { refuse(`Only the first ${MAX_CHANGES} changes are shown. Ask again for the rest.`); break; }
    const r: Raw = r0 && typeof r0 === "object" ? (r0 as Raw) : {};
    const type = s(r.type).toLowerCase();
    if (!(CHANGE_TYPES as readonly string[]).includes(type)) {
      refuse(/delet|remove_member|trash|purge|destroy|erase/.test(type)
        ? `Keni AI never deletes anything (tasks, comments, lists, boards, labels, or people). It can archive tasks, lists, and boards instead, which you can restore.`
        : /bill|plan|subscri|pay|owner/.test(type)
          ? `Keni AI can’t change billing, the plan, or who owns the workspace. An owner can do that in Settings.`
          : `“${type || "unknown"}” isn’t something Keni AI can do. It never deletes anything, never changes billing or the plan, and never works outside this workspace.`);
      continue;
    }
    const t = type as ChangeType;
    if (role === "guest" && STRUCTURE.has(t)) { refuse(`Guests can’t change boards, lists, or labels, so “${t.replace(/_/g, " ")}” was left out.`); continue; }
    if (MANAGERS_ONLY.has(t) && !isManager(role)) {
      refuse(t === "invite" ? "Only workspace owners and admins can invite people." : t === "set_role" ? "Only workspace owners and admins can change roles." : "Only workspace owners and admins can change workspace settings.");
      continue;
    }

    /* ───────── people, settings, rules, sharing ───────── */

    if (t === "invite") {
      const email = s(r.email).toLowerCase();
      const inviteRole = (s(r.role).toLowerCase() || "member") as Role;
      if (!validEmail(email)) { refuse(`Invite: ${email ? quote(email) + " isn’t an email address" : "give an email address"}.`); continue; }
      if (!["member", "admin", "guest"].includes(inviteRole)) { refuse(`Invite ${email}: people join as a member, admin, or guest.`); continue; }
      if (people.some((p) => p.email && same(p.email, email))) { refuse(`${email} is already in this workspace.`); continue; }
      let board: WBoard | null = null;
      if (inviteRole === "guest") {
        board = findBoard(s(r.board));
        if (!board) { refuse(`Invite ${email} as a guest: ${s(r.board) ? `no board ${quote(s(r.board))} that you can see` : "say which board they should see (guests join one board)"}.`); continue; }
        if (invites.some((i) => same(i.email, email) && i.boardId === board!.id)) { refuse(`${email} is already invited to ${board.name}.`); continue; }
        if (plan.guestsPerBoard !== null) {
          const guests = board.memberIds.filter((id) => roleOf(id) === "guest").length + invites.filter((i) => i.boardId === board!.id && i.role === "guest").length;
          if (guests >= plan.guestsPerBoard) { refuse(`Invite ${email}: the ${plan.name} plan allows ${plan.guestsPerBoard} guests per board, and ${board.name} is full.`); continue; }
        }
      } else {
        if (invites.some((i) => same(i.email, email) && !i.boardId)) { refuse(`${email} already has a pending invitation.`); continue; }
        if (plan.memberLimit !== null && seats >= plan.memberLimit) { refuse(`Invite ${email}: the ${plan.name} plan has room for ${plan.memberLimit} members, counting pending invitations. Invite them as a guest on one board, or move to Pro for unlimited members.`); continue; }
      }
      const ok = push({
        type: t, email, role: inviteRole, boardId: board?.id ?? null,
        line: board ? `Invite ${email} as a guest on ${board.name}` : `Invite ${email} to the workspace as ${inviteRole === "admin" ? "an admin" : "a member"}`,
        warn: `Sends an invitation email to ${email}. Undo doesn’t take it back; revoke it in Members if you change your mind.`,
      }, [board?.id]);
      if (ok) { invites.push({ email, role: inviteRole, boardId: board?.id ?? null }); if (inviteRole !== "guest") seats += 1; }
      continue;
    }

    if (t === "set_role") {
      const who = findPerson(s(r.person));
      const next = s(r.role).toLowerCase();
      if (!who) { refuse(`Change role: no one called ${quote(s(r.person))} in this workspace.`); continue; }
      if (!["admin", "member", "guest"].includes(next)) { refuse(`${who.name}: roles are admin, member, or guest. Ownership moves only through Settings → Members → Ownership.`); continue; }
      if (who.role === "owner") { refuse(`${who.name} owns the workspace; their role can’t change. The owner can transfer ownership in Settings.`); continue; }
      if (who.id === me.id) { refuse("Keni AI won’t change your own role. Ask another owner or admin."); continue; }
      if ((who.role ?? "member") === next) { refuse(`${who.name} is already ${next === "admin" ? "an admin" : "a " + next}.`); continue; }
      if (next !== "guest" && who.role === "guest" && plan.memberLimit !== null && seats >= plan.memberLimit) { refuse(`${who.name}: the ${plan.name} plan has room for ${plan.memberLimit} members.`); continue; }
      const ok = push({
        type: t, userId: who.id, role: next,
        line: `Make ${who.name} ${next === "admin" ? "an admin" : "a " + next}`,
        warn: next === "guest" ? `As a guest, ${who.name.split(" ")[0]} only sees boards they’re on. Undo doesn’t cover role changes.` : "Undo doesn’t cover role changes.",
      });
      if (ok) { if (who.role === "guest" && next !== "guest") seats += 1; if (next === "guest" && who.role !== "guest") seats -= 1; who.role = next as Role; }
      continue;
    }

    if (t === "workspace_settings") {
      const patch: Record<string, string> = {};
      const parts: string[] = [];
      const name = s(r.name).slice(0, 200);
      if (name && name !== settings.name) { patch.name = name; parts.push(`rename the workspace to ${quote(name)}`); }
      const tz = s(r.timezone);
      if (tz) {
        if (!validZone(tz)) { refuse(`Workspace time zone: ${quote(tz)} isn’t a time zone (use one like Europe/London).`); continue; }
        if (tz !== settings.timezone) { patch.timezone = tz; parts.push(`set its time zone to ${tz.replace(/_/g, " ")}`); }
      }
      const vis = s(r.visibility).toLowerCase();
      if (vis) {
        if (vis !== "workspace" && vis !== "private") { refuse("New boards can be visible to the workspace or private."); continue; }
        if (vis !== settings.defaultVisibility) { patch.defaultVisibility = vis; parts.push(vis === "private" ? "make new boards private by default" : "make new boards visible to the workspace by default"); }
      }
      if (!parts.length) { refuse("The workspace settings already match."); continue; }
      const line = parts.join(", ");
      if (push({ type: t, settings: patch, line: line[0].toUpperCase() + line.slice(1), warn: "Undo doesn’t cover workspace settings." })) Object.assign(settings, patch);
      continue;
    }

    if (t === "notification_setting") {
      const key = s(r.setting).toLowerCase();
      const on = bool(r.on);
      if (!NOTIFY_SETTINGS[key]) { refuse(`Notifications: choose one of ${Object.values(NOTIFY_SETTINGS).join(", ")}.`); continue; }
      if (on === null) { refuse(`Notifications: say whether ${NOTIFY_SETTINGS[key]} should be on or off.`); continue; }
      if ((notify[key] !== false) === on) { refuse(`Your ${NOTIFY_SETTINGS[key]} notifications are already ${on ? "on" : "off"}.`); continue; }
      if (push({ type: t, setting: key, on, line: `Turn ${on ? "on" : "off"} your “${NOTIFY_SETTINGS[key]}” notifications`, warn: "Undo doesn’t cover your settings; change them back in Settings → Notifications." })) notify[key] = on;
      continue;
    }

    if (t === "automation" || t === "share_link") {
      if (role === "guest") { refuse(t === "automation" ? "Guests can’t change board automations." : "Guests can’t share boards."); continue; }
      if (t === "automation" && !plan.automations) { refuse(`Board automations are on Pro and Business; this workspace is on ${plan.name}.`); continue; }
      if (t === "share_link" && !plan.shareLinks) { refuse(`Share links are on Pro and Business; this workspace is on ${plan.name}.`); continue; }
    }

    if (t === "share_link") {
      const board = findBoard(s(r.board));
      if (!board) { refuse(`Share link: ${s(r.board) ? `no board ${quote(s(r.board))} that you can see` : "say which board"}.`); continue; }
      if (board.visibility === "private") { refuse(`${board.name} is private, and private boards can’t be shared with a link. Make it visible to the workspace first.`); continue; }
      const days = num(r.expires_days);
      const expires = days === null ? (has(r, "expires_days") ? null : 30) : [7, 30, 90].includes(days) ? days : -1;
      if (expires === -1) { refuse(`Share link for ${board.name}: links last 7, 30, or 90 days, or never expire.`); continue; }
      const showPeople = bool(r.show_people) ?? false;
      push({
        type: t, boardId: board.id, expiresInDays: expires, showPeople,
        line: `Create a read-only share link for ${board.name} (${expires ? `expires in ${expires} days` : "never expires"}, ${showPeople ? "shows assignees’ first names" : "no names shown"})`,
        warn: `Anyone with the link can see ${board.name}’s lists, task titles, due dates, and labels. Undo doesn’t cover it; revoke the link in Share.`,
      }, [board.id]);
      continue;
    }

    if (t === "automation") {
      const board = findBoard(s(r.board));
      if (!board) { refuse(`Automation: ${s(r.board) ? `no board ${quote(s(r.board))} that you can see` : "say which board the rule is for"}.`); continue; }
      const name = s(r.name).slice(0, 120);
      const existing = name ? board.rules.find((x) => same(x.name, name)) ?? null : null;
      const enabled = bool(r.enabled);
      const trig = r.trigger && typeof r.trigger === "object" ? (r.trigger as Raw) : null;
      const acts = Array.isArray(r.actions) ? (r.actions as Raw[]) : [];
      if (existing && !trig && !acts.length) {
        if (enabled === null || enabled === existing.enabled) { refuse(`The rule ${quote(existing.name)} on ${board.name} is already ${existing.enabled ? "on" : "off"}.`); continue; }
        if (push({ type: t, boardId: board.id, ruleId: existing.id, name: existing.name, enabled, toggleOnly: true, line: `Turn ${enabled ? "on" : "off"} the rule ${quote(existing.name)} on ${board.name}`, warn: "Undo doesn’t cover rules; switch it back in Board automations." })) existing.enabled = enabled;
        continue;
      }
      const ttype = s(trig?.type).toLowerCase();
      if (!(TRIGGER_TYPES as readonly string[]).includes(ttype)) { refuse(`Automation on ${board.name}: say what starts the rule (a task moves to a list, is created in a list, gets a label, is completed, finishes its checklist, or passes its due date).`); continue; }
      const refs: string[] = [board.id];
      let trigger: Raw = { type: ttype };
      let when = "";
      if (ttype === "moved_to_list" || ttype === "created_in_list") {
        const l = findList(board, s(trig?.list));
        if (!l) { refuse(`Automation on ${board.name}: no list ${quote(s(trig?.list))} on that board.`); continue; }
        trigger = { type: ttype, listId: l.id }; refs.push(l.id);
        when = ttype === "moved_to_list" ? `a task moves to ${l.name}` : `a task is created in ${l.name}`;
      } else if (ttype === "label_added") {
        const lb = findLabel(board, s(trig?.label));
        if (!lb) { refuse(`Automation on ${board.name}: no label ${quote(s(trig?.label))} on that board.`); continue; }
        trigger = { type: ttype, labelId: lb.id }; refs.push(lb.id);
        when = `a task gets the label ${quote(lb.name)}`;
      } else when = ttype === "completed" ? "a task is completed" : ttype === "checklist_completed" ? "a task’s checklist is finished" : "a task passes its due date";
      if (!acts.length || acts.length > 3) { refuse(`Automation on ${board.name}: a rule does one to three things.`); continue; }
      const actions: Raw[] = [];
      const does: string[] = [];
      let bad = "";
      for (const a of acts) {
        const at = s(a?.type).toLowerCase();
        if (!(ACTION_TYPES as readonly string[]).includes(at)) { bad = `${quote(at || "?")} isn’t something a rule can do`; break; }
        if (at === "assign" || at === "unassign") {
          const who = findPerson(s(a.person));
          if (!who) { bad = `no one called ${quote(s(a.person))} in the workspace`; break; }
          actions.push({ type: at, userId: who.id }); does.push(`${at} ${who.name}`);
        } else if (at === "add_label" || at === "remove_label") {
          const lb = findLabel(board, s(a.label));
          if (!lb) { bad = `no label ${quote(s(a.label))} on ${board.name}`; break; }
          actions.push({ type: at, labelId: lb.id }); refs.push(lb.id); does.push(`${at === "add_label" ? "add" : "remove"} the label ${quote(lb.name)}`);
        } else if (at === "set_priority") {
          const p = s(a.priority).toLowerCase();
          if (!PRIORITY_LABEL[p]) { bad = `${quote(p)} isn’t a priority`; break; }
          actions.push({ type: at, priority: p }); does.push(`set priority ${PRIORITY_LABEL[p]}`);
        } else if (at === "set_due") {
          const d = num(a.days);
          if (d === null || d < 0 || d > 365) { bad = "the due date offset must be 0–365 days"; break; }
          actions.push({ type: at, days: Math.round(d) }); does.push(d === 0 ? "make it due today" : `make it due in ${Math.round(d)} day${Math.round(d) === 1 ? "" : "s"}`);
        } else if (at === "move_to_list") {
          const l = findList(board, s(a.list));
          if (!l) { bad = `no list ${quote(s(a.list))} on ${board.name}`; break; }
          actions.push({ type: at, listId: l.id }); refs.push(l.id); does.push(`move it to ${l.name}`);
        } else if (at === "mark_done") {
          actions.push({ type: at }); does.push("mark it done");
        } else if (at === "comment") {
          const text = s(a.text).slice(0, 2000);
          if (!text) { bad = "write the comment the rule should post"; break; }
          actions.push({ type: at, text }); does.push(`comment “${clip(text, 40)}”`);
        } else {
          const whoRef = s(a.who).toLowerCase() || "assignees";
          let who = whoRef;
          let label: string = whoRef;
          if (!["assignees", "followers", "creator"].includes(whoRef)) {
            const p = findPerson(s(a.who));
            if (!p) { bad = `no one called ${quote(s(a.who))} to notify`; break; }
            who = p.id; label = p.name;
          }
          actions.push({ type: at, who, text: s(a.text).slice(0, 200) || undefined }); does.push(`notify ${label === "creator" ? "the task’s creator" : label}`);
        }
      }
      if (bad) { refuse(`Automation on ${board.name}: ${bad}.`); continue; }
      const ruleName = name || clip(`When ${when}`, 120);
      const line = `${existing ? `Change the rule ${quote(existing.name)}` : `Add the rule ${quote(ruleName)}`} on ${board.name}: when ${when}, ${list(does)}${enabled === false ? " (off for now)" : ""}`;
      const ok = push({ type: t, boardId: board.id, ruleId: existing?.id ?? null, name: ruleName, enabled: enabled ?? true, trigger, actions, line, warn: "Undo doesn’t cover rules; turn it off or remove it in Board automations." }, refs);
      if (ok && !existing) board.rules.push({ id: tmp("au"), name: ruleName, enabled: enabled ?? true });
      continue;
    }

    /* ───────── board structure ───────── */

    if (t === "create_board") {
      const name = s(r.name || r.board).slice(0, 300);
      if (!name) { refuse("A new board needs a name."); continue; }
      if (findBoard(name)) { refuse(`There’s already a board called ${quote(name)}.`); continue; }
      const tplRef = s(r.template);
      const tpl = tplRef ? BOARD_TEMPLATES.find((x) => same(x.id, tplRef) || same(x.name, tplRef)) : BOARD_TEMPLATES[0];
      if (!tpl) { refuse(`Create ${quote(name)}: no template ${quote(tplRef)}. Templates: ${BOARD_TEMPLATES.map((x) => x.name).join(", ")}.`); continue; }
      const icon = s(r.icon) || tpl.icon;
      if (!ICONS.has(icon)) { refuse(`Create ${quote(name)}: ${quote(icon)} isn’t one of the board icons.`); continue; }
      const vis = (s(r.visibility).toLowerCase() || settings.defaultVisibility || "workspace") as "workspace" | "private";
      if (vis !== "workspace" && vis !== "private") { refuse(`Create ${quote(name)}: a board is visible to the workspace or private.`); continue; }
      const id = tmp("b");
      const lists = tpl.lists.map((ln) => ({ id: tmp("l"), name: ln, wipLimit: null }));
      const labels = tpl.labels.map(([ln]) => ({ id: tmp("lb"), name: ln }));
      const description = s(r.description).slice(0, 2000);
      const extra = tpl.id === "blank" ? `with lists ${lists.map((l) => l.name).join(" → ")}` : `from the ${tpl.name} template (${lists.map((l) => l.name).join(" → ")}${tpl.tasks.length ? `, ${tpl.tasks.length} starter tasks` : ""})`;
      const ok = push({
        type: t, newId: id, name, template: tpl.id, icon, visibility: vis, description, listIds: lists.map((l) => l.id), labelIds: labels.map((l) => l.id),
        line: `Create the board ${quote(name)} ${extra}, ${vis === "private" ? "private to you" : "visible to the workspace"}`,
      });
      if (ok) {
        for (const x of [...lists, ...labels]) made.set(x.id, changes.length - 1);
        const b: WBoard = { id, name, lists, labels, completionListId: lists[lists.length - 1]?.id ?? null, memberIds: [me.id], visibility: vis, description, icon, creatorId: me.id, fields: [], rules: [] };
        boards.push(b); boardById.set(id, b);
      }
      continue;
    }

    if (STRUCTURE.has(t)) {
      const board = findBoard(s(r.board));
      if (!board) { refuse(`${t.replace(/_/g, " ").replace(/^./, (c) => c.toUpperCase())}: ${s(r.board) ? `no board ${quote(s(r.board))} that you can see` : "say which board"}.`); continue; }
      const B = board.name;
      switch (t) {
        case "rename_board": {
          const name = s(r.name).slice(0, 300);
          if (!name) { refuse(`Rename ${B}: give the new name.`); break; }
          if (name === board.name) { refuse(`${B} already has that name.`); break; }
          if (findBoard(name) && findBoard(name) !== board) { refuse(`There’s already a board called ${quote(name)}.`); break; }
          if (push({ type: t, boardId: board.id, name, line: `Rename the board ${B} to ${quote(name)}` }, [board.id])) board.name = name;
          break;
        }
        case "describe_board": {
          const description = s(r.description).slice(0, 2000);
          if (description === (board.description ?? "")) { refuse(`${B} already has that description.`); break; }
          if (push({ type: t, boardId: board.id, description, line: description ? `Set the description of ${B} to “${clip(description)}”` : `Clear the description of ${B}` }, [board.id])) board.description = description;
          break;
        }
        case "board_icon": {
          const icon = s(r.icon);
          if (!ICONS.has(icon)) { refuse(`${B}: ${quote(icon || "?")} isn’t one of the board icons.`); break; }
          if (icon === board.icon) { refuse(`${B} already uses that icon.`); break; }
          const label = BOARD_ICONS.find(([nm]) => nm === icon)?.[1] ?? icon;
          if (push({ type: t, boardId: board.id, icon, line: `Change the icon of ${B} to ${label}` }, [board.id])) board.icon = icon;
          break;
        }
        case "board_visibility": {
          const vis = s(r.visibility).toLowerCase();
          if (vis !== "workspace" && vis !== "private") { refuse(`${B}: a board is visible to the workspace or private.`); break; }
          if (vis === board.visibility) { refuse(`${B} is already ${vis === "private" ? "private" : "visible to the workspace"}.`); break; }
          const addMe = vis === "private" && !board.memberIds.includes(me.id);
          const count = board.memberIds.length + (addMe ? 1 : 0);
          const ok = push({
            type: t, boardId: board.id, visibility: vis, addMe,
            line: vis === "private" ? `Make ${B} private (only its ${count} member${count === 1 ? "" : "s"} can see it${addMe ? "; you’ll be added" : ""})` : `Make ${B} visible to everyone in the workspace`,
            warn: vis === "private" ? "Share links to a private board stop working." : null,
          }, [board.id]);
          if (ok) { board.visibility = vis; if (addMe) board.memberIds.push(me.id); }
          break;
        }
        case "archive_board":
          if (push({ type: t, boardId: board.id, line: `Archive the board ${B} (restore it from All boards → Archived)` }, [board.id])) board.archived = true;
          break;
        case "create_list": {
          const name = s(r.name || r.list).slice(0, 300);
          if (!name) { refuse(`New list on ${B}: give it a name.`); break; }
          if (findList(board, name)) { refuse(`${B} already has a list called ${quote(name)}.`); break; }
          const pos = num(r.position);
          const at = pos === null ? board.lists.length : Math.max(0, Math.min(board.lists.length, Math.round(pos) - 1));
          const id = tmp("l");
          const ok = push({ type: t, boardId: board.id, newId: id, name, position: pos === null ? null : at + 1, line: `Add the list ${quote(name)} to ${B}${pos === null ? "" : ` at position ${at + 1}`}` }, [board.id]);
          if (ok) board.lists.splice(at, 0, { id, name, wipLimit: null });
          break;
        }
        case "rename_list":
        case "reorder_list":
        case "wip_limit":
        case "archive_list": {
          const l = findList(board, s(r.list));
          if (!l) { refuse(`${B}: no list ${quote(s(r.list))}.`); break; }
          const L = quote(l.name);
          if (t === "rename_list") {
            const name = s(r.name).slice(0, 300);
            if (!name || name === l.name) { refuse(`Rename ${L} on ${B}: give a new name.`); break; }
            if (findList(board, name) && findList(board, name) !== l) { refuse(`${B} already has a list called ${quote(name)}.`); break; }
            if (push({ type: t, boardId: board.id, listId: l.id, name, line: `Rename the list ${L} on ${B} to ${quote(name)}` }, [board.id, l.id])) l.name = name;
          } else if (t === "reorder_list") {
            const pos = num(r.position);
            if (pos === null || pos < 1) { refuse(`Move ${L} on ${B}: give its new position (1 is first).`); break; }
            const to = Math.min(board.lists.length, Math.round(pos));
            if (board.lists.indexOf(l) === to - 1) { refuse(`${L} is already at position ${to} on ${B}.`); break; }
            if (push({ type: t, boardId: board.id, listId: l.id, position: to, line: `Move the list ${L} on ${B} to position ${to} of ${board.lists.length}` }, [board.id, l.id])) {
              board.lists.splice(board.lists.indexOf(l), 1); board.lists.splice(to - 1, 0, l);
            }
          } else if (t === "wip_limit") {
            const limRaw = first(r, "limit", "value");
            const lim = limRaw !== undefined ? num(limRaw) : null;
            if (limRaw !== undefined && (lim === null || lim < 0 || lim > 999)) { refuse(`Task limit for ${L}: use a number from 1 to 999, or none.`); break; }
            const next = lim && lim > 0 ? Math.round(lim) : null;
            if (next === l.wipLimit) { refuse(`${L} on ${B} already has ${next ? "that limit" : "no limit"}.`); break; }
            if (push({ type: t, boardId: board.id, listId: l.id, limit: next, line: next ? `Limit ${L} on ${B} to ${next} task${next === 1 ? "" : "s"}` : `Remove the task limit from ${L} on ${B}` }, [board.id, l.id])) l.wipLimit = next;
          } else {
            if (board.lists.length <= 1) { refuse(`${L} is the only list on ${B}; a board needs at least one.`); break; }
            const inIt = tasks.filter((x) => x.listId === l.id && !x.archived);
            if (push({ type: t, boardId: board.id, listId: l.id, line: `Archive the list ${L} on ${B}${inIt.length ? " and the tasks in it" : ""} (restorable from the board’s Archived items)` }, [board.id, l.id])) {
              board.lists = board.lists.filter((x) => x !== l);
              inIt.forEach((x) => { x.archived = true; });
            }
          }
          break;
        }
        case "create_label": {
          const name = s(r.name || r.label).slice(0, 200);
          if (!name) { refuse(`New label on ${B}: give it a name.`); break; }
          if (findLabel(board, name)) { refuse(`${B} already has a label called ${quote(name)}.`); break; }
          const tone = s(r.tone).toLowerCase();
          if (tone && !LABEL_TONES.includes(tone)) { refuse(`Label ${quote(name)}: colours are ${LABEL_TONES.join(", ")}.`); break; }
          const id = tmp("lb");
          if (push({ type: t, boardId: board.id, newId: id, name, tone: tone || null, line: `Add the label ${quote(name)} to ${B}` }, [board.id])) board.labels.push({ id, name });
          break;
        }
        case "rename_label": {
          const lb = findLabel(board, s(r.label));
          if (!lb) { refuse(`${B}: no label ${quote(s(r.label))}.`); break; }
          const name = s(r.name).slice(0, 200);
          if (!name || name === lb.name) { refuse(`Rename the label ${quote(lb.name)}: give a new name.`); break; }
          if (findLabel(board, name) && findLabel(board, name) !== lb) { refuse(`${B} already has a label called ${quote(name)}.`); break; }
          if (push({ type: t, boardId: board.id, labelId: lb.id, name, line: `Rename the label ${quote(lb.name)} on ${B} to ${quote(name)}` }, [board.id, lb.id])) lb.name = name;
          break;
        }
      }
      continue;
    }

    /* ───────── creating a task (or subtask) ───────── */

    if (t === "create") {
      const title = s(r.title).slice(0, 300);
      if (!title) { refuse("A new task needs a title."); continue; }
      const parentRef = s(r.parent);
      const parent = parentRef ? findTask(parentRef) : null;
      if (parentRef && !parent) { refuse(`Create ${quote(title)}: ${parentRef} isn’t a task you can see, so it can’t be the parent.`); continue; }
      const board = parent ? boardById.get(parent.boardId)! : findBoard(s(r.board)) ?? (liveBoards().length === 1 && !s(r.board) ? liveBoards()[0] : null);
      if (!board) { refuse(`Create ${quote(title)}: ${s(r.board) ? `no board ${quote(s(r.board))} that you can add to` : "say which board it goes on"}.`); continue; }
      const listRef = s(r.list);
      const lst = listRef ? findList(board, listRef) : parent ? board.lists.find((l) => l.id === parent.listId) ?? board.lists[0] : board.lists[0];
      if (!lst) { refuse(`Create ${quote(title)}: ${listRef ? `no list ${quote(listRef)} on ${board.name}` : `${board.name} has no lists`}.`); continue; }
      const date = s(r.date);
      if (date && !validDate(date)) { refuse(`Create ${quote(title)}: ${date} isn’t a date.`); continue; }
      const time = s(r.time);
      if (time && (!validTime(time) || !date)) { refuse(`Create ${quote(title)}: ${!date ? "a due time needs a due date" : `${time} isn’t a time (use 24-hour HH:MM)`}.`); continue; }
      const start = s(r.start);
      if (start && (!validDate(start) || (date && start > date))) { refuse(`Create ${quote(title)}: ${!validDate(start) ? `${start} isn’t a date` : "it would start after it’s due"}.`); continue; }
      const whoRefs = [...new Set([s(r.person), ...strs(r.people)].filter(Boolean))];
      const who = whoRefs.map((x) => findPerson(x, board));
      const missing = whoRefs.filter((_, i) => !who[i]);
      if (missing.length) { refuse(`Create ${quote(title)}: no one called ${missing.map(quote).join(", ")} can see ${board.name}.`); continue; }
      const labelRefs = [...new Set([s(r.label), ...strs(r.labels)].filter(Boolean))];
      const labels = labelRefs.map((x) => findLabel(board, x));
      const noLabel = labelRefs.filter((_, i) => !labels[i]);
      if (noLabel.length) { refuse(`Create ${quote(title)}: no label ${noLabel.map(quote).join(", ")} on ${board.name}.`); continue; }
      const pr = s(r.priority).toLowerCase();
      if (pr && !PRIORITY_LABEL[pr]) { refuse(`Create ${quote(title)}: ${quote(pr)} isn’t a priority.`); continue; }
      const description = s(r.description).slice(0, 20000);
      const userIds = [...new Set(who.map((p) => p!.id))];
      const labelIds = labels.map((l) => l!.id);
      const extra = [
        parent ? `as a subtask of ${taskName(parent)}` : "",
        date ? `due ${fmtLong(date)}${time ? " at " + fmtTime(time) : ""}` : "",
        start ? `starting ${fmtLong(start)}` : "",
        userIds.length ? `assigned to ${list(who.map((p) => p!.name))}` : "",
        labelIds.length ? `labelled ${list(labels.map((l) => quote(l!.name)))}` : "",
        pr && pr !== "none" ? `priority ${PRIORITY_LABEL[pr]}` : "",
        description ? "with a description" : "",
      ].filter(Boolean).join(", ");
      const id = tmp("t");
      const ok = push({
        type: t, newId: id, boardId: board.id, listId: lst.id, title, date: date || null, time: time || null, startDate: start || null,
        userId: userIds[0] ?? null, userIds, labelIds, priority: pr || null, description: description || null, parentId: parent?.id ?? null,
        line: `Create ${quote(title)} in ${board.name} → ${lst.name}${extra ? ", " + extra : ""}`,
      }, [board.id, lst.id, parent?.id, ...labelIds]);
      if (ok) {
        tasks.push({
          id, key: "", title, boardId: board.id, listId: lst.id, assigneeIds: userIds, labelIds, dueDate: date || null, dueTime: time || null, startDate: start || null,
          priority: pr || "none", done: board.completionListId === lst.id, descShown: true, descLen: description.length, checklists: [], parentId: parent?.id ?? null,
          blockedBy: [], estimate: null, custom: {}, followers: [...new Set([me.id, ...userIds])], reminder: null, seriesId: null,
          snoozedUntil: null,
        });
      }
      continue;
    }

    /* ───────── changes to one task ───────── */

    const ref = s(r.task);
    const task = findTask(ref);
    if (!task) { refuse(`${ref || "A change"}: not a task you can see.`); continue; }
    const board = boardById.get(task.boardId)!;
    const name = taskName(task);
    const base = { type: t, taskId: task.id };
    const refs: (string | null)[] = [task.id];

    switch (t) {
      case "move": {
        const toBoard = s(r.board) ? findBoard(s(r.board)) : board;
        if (!toBoard) { refuse(`Move ${name}: no board ${quote(s(r.board))} that you can see.`); break; }
        const lst = s(r.list) ? findList(toBoard, s(r.list)) : toBoard !== board ? toBoard.lists[0] ?? null : null;
        if (!lst) { refuse(`Move ${name}: ${s(r.list) ? `no list ${quote(s(r.list))} on ${toBoard.name}` : "say which list"}.`); break; }
        if (toBoard === board) {
          if (lst.id === task.listId) { refuse(`${name} is already in ${lst.name}.`); break; }
          if (push({ ...base, listId: lst.id, line: `Move ${name} to ${lst.name}` }, [...refs, lst.id])) {
            if (board.completionListId === lst.id) task.done = true; else if (board.completionListId === task.listId) task.done = false;
            task.listId = lst.id;
          }
          break;
        }
        const lost = task.labelIds.map((id) => board.labels.find((l) => l.id === id)?.name).filter((x): x is string => !!x && !findLabel(toBoard, x));
        const ok = push({
          ...base, boardId: toBoard.id, listId: lst.id,
          line: `Move ${name} to ${toBoard.name} → ${lst.name}${task.parentId ? " (it stops being a subtask)" : ""}${lost.length ? ` (labels not on that board are dropped: ${lost.join(", ")})` : ""}`,
        }, [...refs, toBoard.id, lst.id]);
        if (ok) {
          task.labelIds = task.labelIds.map((id) => findLabel(toBoard, board.labels.find((l) => l.id === id)?.name ?? "")?.id).filter((x): x is string => !!x);
          task.boardId = toBoard.id; task.listId = lst.id; task.parentId = null;
          if (toBoard.visibility === "private") task.assigneeIds = task.assigneeIds.filter((u) => toBoard.memberIds.includes(u));
        }
        break;
      }
      case "rename": {
        const title = s(r.title || r.name).slice(0, 300);
        if (!title || title === task.title) { refuse(`Rename ${name}: give a new title.`); break; }
        if (push({ ...base, title, line: `Rename ${name} to ${quote(title)}` }, refs)) task.title = title;
        break;
      }
      case "describe": {
        const text = s(r.description || r.body).slice(0, 20000);
        const mode = s(r.mode).toLowerCase() === "append" ? "append" : "replace";
        if (!text && mode === "append") { refuse(`${name}: nothing to add to the description.`); break; }
        if (mode === "replace" && task.descLen > 0 && !task.descShown) {
          refuse(`${name} has a long description that Keni AI only saw part of, so it can add to the end of it but not rewrite it.`);
          break;
        }
        const line = mode === "append" ? `Add to the description of ${name}: “${clip(text)}”` : !text ? `Clear the description of ${name}` : task.descLen ? `Rewrite the description of ${name}: “${clip(text)}”` : `Write a description for ${name}: “${clip(text)}”`;
        if (push({ ...base, description: text, mode, line }, refs)) { task.descLen = mode === "append" ? task.descLen + text.length : text.length; task.descShown = true; }
        break;
      }
      case "due": {
        const date = s(r.date);
        const time = s(r.time);
        if (date && !validDate(date)) { refuse(`${name}: ${date} isn’t a date.`); break; }
        if (time && !validTime(time)) { refuse(`${name}: ${time} isn’t a time (use 24-hour HH:MM).`); break; }
        const nextDate = date || (time ? task.dueDate : null);
        if (time && !nextDate) { refuse(`${name}: a due time needs a due date.`); break; }
        const nextTime = nextDate ? time || task.dueTime || null : null;
        if (nextDate && task.startDate && nextDate < task.startDate) { refuse(`${name}: it would be due before it starts (${fmtLong(task.startDate)}).`); break; }
        if (nextDate === task.dueDate && nextTime === task.dueTime) { refuse(`${name} already has that due date.`); break; }
        const line = !nextDate ? `Remove the due date from ${name}` : `Set the due date of ${name} to ${fmtLong(nextDate)}${time ? " at " + fmtTime(time) : ""}`;
        if (push({ ...base, date: nextDate, time: nextTime, line }, refs)) { task.dueDate = nextDate; task.dueTime = nextTime; }
        break;
      }
      case "start": {
        const date = s(r.date || r.start);
        if (date && !validDate(date)) { refuse(`${name}: ${date} isn’t a date.`); break; }
        if (date && task.dueDate && date > task.dueDate) { refuse(`${name}: it would start after it’s due (${fmtLong(task.dueDate)}).`); break; }
        if ((date || null) === task.startDate) { refuse(`${name} already has that start date.`); break; }
        if (push({ ...base, date: date || null, line: date ? `Set the start date of ${name} to ${fmtLong(date)}` : `Remove the start date from ${name}` }, refs)) task.startDate = date || null;
        break;
      }
      case "reminder": {
        const val = s(first(r, "reminder", "value")).toLowerCase() || "none";
        if (!REMINDERS[val]) { refuse(`${name}: reminders are on the due date, or 1, 2, or 7 days before.`); break; }
        if (val !== "none" && !task.dueDate) { refuse(`${name}: a reminder needs a due date first.`); break; }
        if (val === (task.reminder ?? "none")) { refuse(`${name} already has ${REMINDERS[val]}.`); break; }
        if (push({ ...base, reminder: val, line: val === "none" ? `Remove the reminder from ${name}` : `Remind about ${name} ${REMINDERS[val]}` }, refs)) task.reminder = val;
        break;
      }
      case "snooze": {
        // Like a reminder: the task leaves the views until the date, then comes back with an Inbox note.
        const date = s(first(r, "date", "until"));
        const today = todayInZone(settings.timezone || "UTC");
        const snoozed = !!task.snoozedUntil && task.snoozedUntil > today;
        if (!date || /^(none|null|off|no)$/i.test(date)) {
          if (!snoozed) { refuse(`${name} isn’t snoozed.`); break; }
          if (push({ ...base, date: null, line: `Unsnooze ${name} (it’s back on its board now)` }, refs)) task.snoozedUntil = null;
          break;
        }
        if (!validDate(date)) { refuse(`${name}: ${date} isn’t a date.`); break; }
        if (date <= today) { refuse(`${name}: snooze it until a date after today.`); break; }
        if (date === task.snoozedUntil) { refuse(`${name} is already snoozed until ${fmtLong(date)}.`); break; }
        if (push({ ...base, date, line: `Snooze ${name} until ${fmtLong(date)}` }, refs)) task.snoozedUntil = date;
        break;
      }
      case "repeat": {
        const rp: Raw = r.repeat && typeof r.repeat === "object" ? (r.repeat as Raw) : {};
        const freq = s(rp.freq || r.freq).toLowerCase();
        if (freq === "none" || freq === "never" || freq === "stop") {
          if (!task.seriesId) { refuse(`${name} doesn’t repeat.`); break; }
          if (push({ ...base, stop: true, line: `Stop ${name} repeating (no new occurrences; existing ones stay)` }, refs)) task.seriesId = null;
          break;
        }
        if (!["daily", "weekdays", "weekly", "monthly", "custom"].includes(freq)) { refuse(`${name}: repeat daily, on weekdays, weekly, monthly, or every few days, weeks, or months.`); break; }
        const startDate = s(rp.start) || task.dueDate || s(r.date);
        if (!startDate || !validDate(startDate)) { refuse(`${name}: say when the schedule starts (a date), or give the task a due date first.`); break; }
        const interval = Math.max(1, Math.min(365, Math.round(num(rp.interval) ?? 1)));
        const unit = s(rp.unit).toLowerCase().replace(/s$/, "");
        if (freq === "custom" && !["day", "week", "month"].includes(unit)) { refuse(`${name}: a custom schedule repeats every few days, weeks, or months.`); break; }
        const wd = strs(rp.weekdays).map((x) => DOW[x.toLowerCase().slice(0, 3)]).filter((x) => x !== undefined);
        const time = s(rp.time) || task.dueTime || "09:00";
        if (!validTime(time)) { refuse(`${name}: ${time} isn’t a time (use 24-hour HH:MM).`); break; }
        const endType = s(rp.ends).toLowerCase();
        const until = s(rp.until);
        const count = num(rp.count);
        if (endType === "on" && !validDate(until)) { refuse(`${name}: say the date the schedule ends.`); break; }
        if (endType === "after" && (count === null || count < 1 || count > 500)) { refuse(`${name}: say how many times it repeats (1–500).`); break; }
        const weekdays = wd.length ? [...new Set(wd)].sort((a, b) => a - b) : [fromISO(startDate).getDay()];
        const rule: RecurrenceRule = {
          freq: freq as RecurrenceRule["freq"], interval, unit: (freq === "custom" ? unit : freq === "monthly" ? "month" : freq === "weekly" ? "week" : "day") as RecurrenceRule["unit"],
          weekdays, monthDay: Math.round(num(rp.month_day) ?? Number(startDate.slice(8, 10))), startDate, time,
          end: endType === "on" ? { type: "on", date: until } : endType === "after" ? { type: "after", count: Math.round(count!) } : { type: "never" },
        };
        const what = summarizeRule(rule);
        if (push({ ...base, rule, line: task.seriesId ? `Change the schedule of ${name} to ${what} (this and future occurrences)` : `Make ${name} repeat: ${what}, starting ${fmtLong(startDate)}` }, refs) && !task.seriesId) {
          task.seriesId = tmp("s"); if (!task.dueDate) task.dueDate = startDate;
        }
        break;
      }
      case "assign":
      case "unassign":
      case "follow":
      case "unfollow": {
        const who = findPerson(s(r.person) || (t === "follow" || t === "unfollow" ? "me" : ""), board);
        if (!who) { refuse(`${name}: no one called ${quote(s(r.person))} can see ${board.name}.`); break; }
        const self = who.id === me.id;
        if (t === "assign" || t === "unassign") {
          const on = task.assigneeIds.includes(who.id);
          if (t === "assign" && on) { refuse(`${who.name} is already on ${name}.`); break; }
          if (t === "unassign" && !on) { refuse(`${who.name} isn’t assigned to ${name}.`); break; }
          if (push({ ...base, userId: who.id, line: t === "assign" ? `Assign ${who.name} to ${name}` : `Unassign ${who.name} from ${name}` }, refs)) {
            task.assigneeIds = t === "assign" ? [...task.assigneeIds, who.id] : task.assigneeIds.filter((x) => x !== who.id);
            if (t === "assign" && !task.followers.includes(who.id)) task.followers.push(who.id);
          }
        } else {
          const on = task.followers.includes(who.id);
          if (t === "follow" && on) { refuse(`${self ? "You already follow" : who.name + " already follows"} ${name}.`); break; }
          if (t === "unfollow" && !on) { refuse(`${self ? "You don’t follow" : who.name + " doesn’t follow"} ${name}.`); break; }
          const line = t === "follow" ? (self ? `Follow ${name}` : `Add ${who.name} as a follower of ${name}`) : self ? `Stop following ${name}` : `Remove ${who.name} from the followers of ${name}`;
          if (push({ ...base, userId: who.id, line }, refs)) task.followers = t === "follow" ? [...task.followers, who.id] : task.followers.filter((x) => x !== who.id);
        }
        break;
      }
      case "label":
      case "unlabel": {
        const lb = findLabel(board, s(r.label));
        if (!lb) { refuse(`${name}: no label ${quote(s(r.label))} on ${board.name}.`); break; }
        const on = task.labelIds.includes(lb.id);
        if (t === "label" && on) { refuse(`${name} already has the label ${lb.name}.`); break; }
        if (t === "unlabel" && !on) { refuse(`${name} doesn’t have the label ${lb.name}.`); break; }
        if (push({ ...base, labelId: lb.id, line: t === "label" ? `Add the label ${quote(lb.name)} to ${name}` : `Remove the label ${quote(lb.name)} from ${name}` }, [...refs, lb.id])) {
          task.labelIds = t === "label" ? [...task.labelIds, lb.id] : task.labelIds.filter((x) => x !== lb.id);
        }
        break;
      }
      case "priority": {
        const p = s(first(r, "priority", "value", "field_value")).toLowerCase();
        if (!PRIORITY_LABEL[p]) { refuse(`${name}: ${quote(p)} isn’t a priority.`); break; }
        if (p === (task.priority || "none")) { refuse(`${name} already has that priority.`); break; }
        if (push({ ...base, priority: p, line: `Set the priority of ${name} to ${PRIORITY_LABEL[p]}` }, refs)) task.priority = p;
        break;
      }
      case "complete":
        if (task.done) { refuse(`${name} is already done.`); break; }
        if (push({ ...base, line: `Mark ${name} done` }, refs)) task.done = true;
        break;
      case "reopen":
        if (!task.done) { refuse(`${name} is already open.`); break; }
        if (push({ ...base, line: `Reopen ${name}` }, refs)) task.done = false;
        break;
      case "comment": {
        const body = s(r.body).slice(0, 4000);
        if (!body) { refuse(`${name}: the comment was empty.`); break; }
        push({ ...base, body, line: `Comment on ${name}: “${clip(body)}”` }, refs);
        break;
      }
      case "checklist": {
        const items = (strs(r.items).length ? strs(r.items) : [s(first(r, "item", "value", "body"))].filter(Boolean)).map((x) => x.slice(0, 500)).slice(0, 50);
        if (!items.length) { refuse(`${name}: a checklist needs at least one item.`); break; }
        const title = s(r.checklist || r.title).slice(0, 200);
        // More items for a checklist this batch is already adding: one change, not one per item.
        const earlier = changes.find((x) => x.type === "checklist" && x.taskId === task.id && x.newChecklist && same(String(x.checklistTitle ?? ""), title));
        if (earlier) {
          const fresh = items.filter((x) => !(earlier.items as string[]).some((y) => same(y, x)));
          if (!fresh.length) break;
          const ids = fresh.map(() => tmp("ci"));
          const idx = changes.indexOf(earlier);
          earlier.items = [...(earlier.items as string[]), ...fresh];
          earlier.itemIds = [...(earlier.itemIds as string[]), ...ids];
          const all = earlier.items as string[];
          earlier.line = `Add a checklist ${quote(title || "Checklist")} to ${name} with ${all.length} items: ${all.slice(0, 3).map((x) => `“${clip(x, 40)}”`).join(", ")}${all.length > 3 ? `, and ${all.length - 3} more` : ""}`;
          const cl = task.checklists.find((c) => c.id === earlier.checklistId);
          if (cl) cl.items.push(...fresh.map((text, i) => ({ id: ids[i], text, done: false })));
          ids.forEach((id) => made.set(id, idx));
          break;
        }
        const cl = title ? task.checklists.find((c) => same(c.title, title)) ?? null : null;
        const clId = cl ? cl.id : tmp("cl");
        const itemIds = items.map(() => tmp("ci"));
        const preview = items.slice(0, 3).map((x) => `“${clip(x, 40)}”`).join(", ") + (items.length > 3 ? `, and ${items.length - 3} more` : "");
        const line = cl
          ? `Add ${items.length} item${items.length === 1 ? "" : "s"} to the checklist ${quote(cl.title)} on ${name}: ${preview}`
          : `Add a checklist ${quote(title || "Checklist " + (task.checklists.length + 1))} to ${name} with ${items.length} item${items.length === 1 ? "" : "s"}: ${preview}`;
        if (push({ ...base, checklistId: clId, newChecklist: !cl, checklistTitle: title || null, items, itemIds, line }, cl ? [...refs, cl.id] : refs)) {
          const its = items.map((text, i) => ({ id: itemIds[i], text, done: false }));
          if (cl) cl.items.push(...its); else task.checklists.push({ id: clId, title: title || "Checklist " + (task.checklists.length + 1), items: its });
          itemIds.forEach((id) => made.set(id, changes.length - 1));
          made.set(clId, changes.length - 1);
        }
        break;
      }
      case "check":
      case "uncheck": {
        const itemRef = s(r.item);
        const scope = s(r.checklist) ? task.checklists.filter((c) => same(c.title, s(r.checklist))) : task.checklists;
        const hits = scope.flatMap((c) => c.items.filter((i) => same(i.text, itemRef)).map((i) => ({ c, i })));
        const loose = hits.length ? hits : scope.flatMap((c) => c.items.filter((i) => itemRef && i.text.toLowerCase().includes(itemRef.toLowerCase())).map((i) => ({ c, i })));
        if (loose.length !== 1) { refuse(`${name}: ${loose.length ? `more than one checklist item matches ${quote(itemRef)}` : `no checklist item ${quote(itemRef)}`}.`); break; }
        const { c, i } = loose[0];
        const target = t === "check";
        if (i.done === target) { refuse(`${quote(i.text)} on ${name} is already ${target ? "ticked" : "unticked"}.`); break; }
        if (push({ ...base, checklistId: c.id, itemId: i.id, done: target, line: `${target ? "Tick" : "Untick"} ${quote(i.text)} on ${name}` }, [...refs, c.id, i.id])) i.done = target;
        break;
      }
      case "block":
      case "unblock": {
        const other = findTask(s(r.blocker));
        if (!other) { refuse(`${name}: ${s(r.blocker) || "the blocking task"} isn’t a task you can see.`); break; }
        if (other.id === task.id) { refuse(`${name} can’t block itself.`); break; }
        const on = task.blockedBy.includes(other.id);
        if (t === "block" && on) { refuse(`${name} is already blocked by ${other.key || quote(other.title)}.`); break; }
        if (t === "unblock" && !on) { refuse(`${other.key || quote(other.title)} isn’t blocking ${name}.`); break; }
        if (t === "block" && other.blockedBy.includes(task.id)) { refuse(`${name} and ${other.key || quote(other.title)} would block each other.`); break; }
        if (push({ ...base, blockerId: other.id, line: t === "block" ? `Mark ${name} as blocked by ${taskName(other)}` : `Remove ${taskName(other)} as a blocker of ${name}` }, [...refs, other.id])) {
          task.blockedBy = t === "block" ? [...task.blockedBy, other.id] : task.blockedBy.filter((x) => x !== other.id);
        }
        break;
      }
      case "estimate":
      case "log_time": {
        const minsRaw = first(r, "minutes", "value", "field_value");
        const mins = minsRaw !== undefined ? minutesOf(minsRaw) : null;
        if (t === "log_time") {
          if (!mins || mins < 1 || mins > 1440) { refuse(`${name}: log between 1 minute and 24 hours at a time.`); break; }
          push({ ...base, minutes: mins, line: `Log ${fmtMins(mins)} on ${name} (as you)` }, refs);
          break;
        }
        if (minsRaw !== undefined && (mins === null || mins < 0 || mins > 100000)) { refuse(`${name}: ${s(minsRaw)} isn’t an estimate (use minutes, e.g. 90).`); break; }
        const next = mins && mins > 0 ? mins : null;
        if (next === task.estimate) { refuse(`${name} already has ${next ? "that estimate" : "no estimate"}.`); break; }
        if (push({ ...base, minutes: next, line: next ? `Set the estimate of ${name} to ${fmtMins(next)}` : `Clear the estimate of ${name}` }, refs)) task.estimate = next;
        break;
      }
      case "field": {
        const fd = board.fields.find((f) => same(f.name, s(r.field)));
        if (!fd) { refuse(`${name}: no field ${quote(s(r.field))} on ${board.name}.`); break; }
        // Formula values are worked out from other fields (src/shared/formula.ts), never set.
        if (fd.type === "formula") { refuse(`${name}: ${fd.name} is a formula, so it works itself out from other fields. Change the fields it uses instead.`); break; }
        const rawVal = first(r, "field_value", "value");
        const empty = rawVal === null || rawVal === undefined || s(rawVal) === "";
        let value: unknown = "";
        let shown = "";
        if (!empty) {
          if (fd.type === "number") { const v = num(rawVal); if (v === null) { refuse(`${name}: ${fd.name} takes a number.`); break; } value = v; shown = String(v); }
          else if (fd.type === "select") { const o = fd.options.find((x) => same(x, s(rawVal))); if (!o) { refuse(`${name}: ${fd.name} is one of ${fd.options.join(", ")}.`); break; } value = o; shown = o; }
          else if (fd.type === "date") { if (!validDate(s(rawVal))) { refuse(`${name}: ${fd.name} takes a date.`); break; } value = s(rawVal); shown = fmtLong(s(rawVal)); }
          else if (fd.type === "checkbox") { const v = bool(rawVal); if (v === null) { refuse(`${name}: ${fd.name} is yes or no.`); break; } value = v; shown = v ? "yes" : "no"; }
          else if (fd.type === "url") { if (!/^https?:\/\/\S+$/i.test(s(rawVal))) { refuse(`${name}: ${fd.name} takes a link starting with https://.`); break; } value = s(rawVal); shown = s(rawVal); }
          else { value = s(rawVal).slice(0, 2000); shown = `“${clip(String(value), 40)}”`; }
        }
        const cur = task.custom[fd.id];
        if ((cur ?? "") === value || (empty && (cur === undefined || cur === null || cur === ""))) { refuse(`${name}: ${fd.name} already has that value.`); break; }
        if (push({ ...base, fieldId: fd.id, value, line: empty ? `Clear ${fd.name} on ${name}` : `Set ${fd.name} on ${name} to ${shown}` }, refs)) task.custom[fd.id] = value;
        break;
      }
      case "archive_task":
        if (push({ ...base, line: `Archive ${name} (restorable from the board’s Archived items)` }, refs)) task.archived = true;
        break;
    }
  }
  return { changes, dropped };
}
