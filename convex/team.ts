import { ConvexError, v } from "convex/values";
import { internalAction, internalMutation, mutation, query } from "./_generated/server";
import type { MutationCtx, QueryCtx } from "./_generated/server";
import { internal } from "./_generated/api";
import type { Doc, Id } from "./_generated/dataModel";
import { requireRole, requireViewer } from "./lib/viewer";
import { scopeFor } from "./lib/reads";
import { insertNotification, prefsOf } from "./lib/notify";
import { appUrl, sendEmail } from "./lib/email";
import { teamAlertEmail, teamDigestEmail } from "./lib/emailTemplates";
import { OPEN } from "./lib/settled";
import { unsubTokenFor } from "./emails";
import { canSeeBoardWith, todayInZone, uid } from "../src/shared/core";
import { BANDS, boardStatus, byUrgency, loadOf, rankPeople, type TeamTask } from "../src/shared/team";
import { hours, loggedBetween } from "../src/shared/timesheet";

/*
 * The Team page (owners and admins): each person's track record (src/shared/team.ts), private 1:1
 * notes, and what reaches owners and admins without opening the page: an alert when a board turns
 * At risk or someone reaches High load, and a weekly digest on Monday at 8:00 in the workspace's
 * time zone. Both arrive in the app (and as a push) and by email, unless the person turned email off.
 *
 * Members never see anyone's record but their own; the page itself is owners and admins only.
 */

const DAY = 86400e3;
const MAX_ROWS = 8000;
const MANAGERS = ["owner", "admin"] as const;

/** Tasks that can matter since `fromMs`: open work, anything settled since, and rows from before settledAt existed. */
async function tasksSince(ctx: QueryCtx, wsId: string, fromMs: number) {
  const legacy = await ctx.db.query("tasks").withIndex("by_ws_and_settledAt", (q) => q.eq("wsId", wsId).eq("settledAt", undefined)).take(MAX_ROWS);
  const recent = await ctx.db.query("tasks").withIndex("by_ws_and_settledAt", (q) => q.eq("wsId", wsId).gte("settledAt", fromMs)).take(MAX_ROWS);
  return { rows: legacy.concat(recent).filter((t) => !t.deletedAt), truncated: legacy.length >= MAX_ROWS || recent.length >= MAX_ROWS };
}

const asTeamTask = (t: Doc<"tasks">): TeamTask => ({
  assigneeIds: t.assigneeIds, dueDate: t.dueDate ?? null, done: t.done, completedAt: t.completedAt ?? null,
  archived: !!t.archived, parentId: t.parentId ?? null, estimate: t.estimate ?? null,
  timeLogs: ((t.timeLogs ?? []) as { userId: string; minutes: number; at: number }[]).map((l) => ({ userId: l.userId, minutes: l.minutes, at: l.at })),
});

/* ───────── the people ranking ───────── */

const periodDays = v.union(v.literal(30), v.literal(90), v.literal(182), v.literal(365));

/** Everyone's track record (managers), or only your own (members). Shared with the apps (convex/mobile.ts). */
export async function rankingFor(ctx: QueryCtx, userId: Id<"users">, a: { wsId: string; days: 30 | 90 | 182 | 365; now: number; boardIds: string[] | null }) {
  const s = await scopeFor(ctx, userId, a.wsId);
  const manager = s.role === "owner" || s.role === "admin";
  const members = await ctx.db.query("members").withIndex("by_ws", (q) => q.eq("wsId", a.wsId)).take(2000);
  const people = manager ? members.map((m) => m.userId as string) : [userId as string];
  // Early finishes on work due in the period settle before it starts: read 60 days more.
  const { rows, truncated } = await tasksSince(ctx, a.wsId, a.now - (a.days + 60) * DAY);
  const only = a.boardIds && a.boardIds.length ? new Set(a.boardIds) : null;
  const tasks = rows.filter((t) => s.boards.has(t.boardId) && (!only || only.has(t.boardId))).map(asTeamTask);
  return { manager, truncated, records: rankPeople(tasks, people, { now: a.now, tz: s.ws.timezone, days: a.days }) };
}

export const ranking = query({
  args: {
    wsId: v.string(),
    days: periodDays,
    now: v.number(),
    boardIds: v.union(v.array(v.string()), v.null()), // the page's board filter; null = every board
  },
  handler: async (ctx, a) => {
    const me = await requireViewer(ctx);
    return await rankingFor(ctx, me.userId, a);
  },
});

/* ───────── 1:1 notes: only the writer can read them ───────── */

export const noteBody = (s: string) => {
  const body = s.trim();
  if (!body) throw new ConvexError("Write something first.");
  if (body.length > 5000) throw new ConvexError("Keep a note under 5,000 characters.");
  return body;
};

/* The notes functions below take the writer's id, so the apps (convex/mobile.ts) share them. */

export async function notesBy(ctx: QueryCtx, authorId: Id<"users">, wsId: string, subjectId: Id<"users">) {
  await requireRole(ctx, wsId, authorId, [...MANAGERS]);
  const rows = await ctx.db.query("teamNotes")
    .withIndex("by_author_and_subject", (q) => q.eq("authorId", authorId).eq("wsId", wsId).eq("subjectId", subjectId))
    .order("desc").take(200);
  return rows.map((n) => ({ id: n._id, body: n.body, createdAt: n.createdAt, updatedAt: n.updatedAt }));
}

export async function addNoteBy(ctx: MutationCtx, authorId: Id<"users">, wsId: string, subjectId: Id<"users">, body: string) {
  await requireRole(ctx, wsId, authorId, [...MANAGERS]);
  await requireRole(ctx, wsId, subjectId); // they must be on the workspace
  const now = Date.now();
  return await ctx.db.insert("teamNotes", { wsId, authorId, subjectId, body: noteBody(body), createdAt: now, updatedAt: now });
}

/** A note the writer may change: theirs, and (for the apps) on the workspace they're signed in to. */
export async function ownNote(ctx: MutationCtx, authorId: Id<"users">, id: Id<"teamNotes">, wsId?: string) {
  const n = await ctx.db.get(id);
  if (!n || n.authorId !== authorId || (wsId !== undefined && n.wsId !== wsId)) throw new ConvexError("That note is gone.");
  await requireRole(ctx, n.wsId, authorId, [...MANAGERS]);
  return n;
}

export const notes = query({
  args: { wsId: v.string(), subjectId: v.id("users") },
  handler: async (ctx, a) => {
    const me = await requireViewer(ctx);
    return await notesBy(ctx, me.userId, a.wsId, a.subjectId);
  },
});

export const addNote = mutation({
  args: { wsId: v.string(), subjectId: v.id("users"), body: v.string() },
  handler: async (ctx, a) => {
    const me = await requireViewer(ctx);
    return await addNoteBy(ctx, me.userId, a.wsId, a.subjectId, a.body);
  },
});

export const updateNote = mutation({
  args: { id: v.id("teamNotes"), body: v.string() },
  handler: async (ctx, a) => {
    const me = await requireViewer(ctx);
    const n = await ownNote(ctx, me.userId, a.id);
    await ctx.db.patch(n._id, { body: noteBody(a.body), updatedAt: Date.now() });
    return null;
  },
});

export const removeNote = mutation({
  args: { id: v.id("teamNotes") },
  handler: async (ctx, a) => {
    const me = await requireViewer(ctx);
    const n = await ownNote(ctx, me.userId, a.id);
    await ctx.db.delete(n._id);
    return null;
  },
});

/* ───────── alerts and the weekly digest (hourly sweep) ───────── */

function hourAndDay(zone: string, now: number) {
  try {
    const parts = new Intl.DateTimeFormat("en-US", { timeZone: zone, hour: "numeric", hourCycle: "h23", weekday: "short" }).formatToParts(now);
    return { hour: Number(parts.find((p) => p.type === "hour")?.value), weekday: parts.find((p) => p.type === "weekday")?.value };
  } catch {
    return { hour: -1, weekday: "" };
  }
}

type Manager = { user: Doc<"users">; role: "owner" | "admin" };

async function managersOf(ctx: QueryCtx, members: Doc<"members">[]): Promise<Manager[]> {
  const out: Manager[] = [];
  for (const m of members) {
    if (m.role !== "owner" && m.role !== "admin") continue;
    const user = await ctx.db.get(m.userId);
    if (user && !user.deleted) out.push({ user, role: m.role });
  }
  return out;
}

/** What's true now on a workspace: boards at risk and people on high load. */
async function conditions(ctx: QueryCtx, ws: Doc<"workspaces">, members: Doc<"members">[], now: number) {
  const today = todayInZone(ws.timezone, now);
  const open = await ctx.db.query("tasks").withIndex("by_ws_and_settledAt", (q) => q.eq("wsId", ws.cid).eq("settledAt", OPEN)).take(MAX_ROWS);
  const recent = await ctx.db.query("tasks").withIndex("by_ws_and_settledAt", (q) => q.eq("wsId", ws.cid).gte("settledAt", now - 14 * DAY).lt("settledAt", OPEN)).take(MAX_ROWS);
  const boards = (await ctx.db.query("boards").withIndex("by_ws", (q) => q.eq("wsId", ws.cid)).take(500)).filter((b) => !b.archived);
  const live = open.filter((t) => !t.deletedAt && !t.archived);
  const per = new Map<string, { open: number; overdue: number; doneRecent: number; unassigned: number }>();
  for (const b of boards) per.set(b.cid, { open: 0, overdue: 0, doneRecent: 0, unassigned: 0 });
  for (const t of live) {
    const c = per.get(t.boardId);
    if (!c) continue;
    c.open++;
    if (t.dueDate && t.dueDate < today) c.overdue++;
    if (!t.assigneeIds.length) c.unassigned++;
  }
  for (const t of recent) if (t.done && !t.deletedAt) { const c = per.get(t.boardId); if (c) c.doneRecent++; }
  const risk = boards.filter((b) => boardStatus(per.get(b.cid)!) === "risk").map((b) => ({ board: b, ...per.get(b.cid)! }));
  // Load counts every board (an admin may not see a private one, but the person's load is real).
  const openBy = new Map<string, number>();
  for (const m of members) openBy.set(m.userId, 0);
  for (const t of live) for (const id of t.assigneeIds) if (openBy.has(id)) openBy.set(id, openBy.get(id)! + 1);
  const avg = members.length ? [...openBy.values()].reduce((x, y) => x + y, 0) / members.length : 0;
  const high = [...openBy.entries()].filter(([, n]) => loadOf(n, avg) === "high").map(([userId, n]) => ({ userId, open: n }));
  return { risk, high, avg };
}

type Alert = { key: string; text: string; mail?: string; boardId: string | null; actorId: string | null; board?: Doc<"boards"> };

async function sweepWorkspace(ctx: MutationCtx, ws: Doc<"workspaces">, now: number) {
  const members = await ctx.db.query("members").withIndex("by_ws", (q) => q.eq("wsId", ws.cid)).take(2000);
  if (members.length < 2) return;
  const managers = await managersOf(ctx, members);
  if (!managers.length) return;
  const c = await conditions(ctx, ws, members, now);
  const active: Alert[] = c.risk.map((r) => ({
    key: "risk:" + r.board.cid, board: r.board, boardId: r.board.cid, actorId: null,
    text: `${r.board.name} is at risk: ${r.overdue} of ${r.open} open ${r.overdue === 1 ? "task is" : "tasks are"} overdue`,
  }));
  for (const h of c.high) {
    const u = await ctx.db.get(h.userId as Id<"users">);
    if (!u || u.deleted) continue;
    // The person is the notification's actor (apps put their name first); the email says it in full.
    const what = `has a high load: ${h.open} open tasks (the team averages ${Math.round(c.avg)})`;
    active.push({ key: "load:" + h.userId, boardId: null, actorId: h.userId, text: what, mail: `${u.name} ${what}` });
  }
  // Remember what's true now; tell people only about what's new. The first sweep of a workspace
  // just records the current state, so turning this on doesn't flood anyone.
  const rows = await ctx.db.query("teamAlerts").withIndex("by_ws_and_key", (q) => q.eq("wsId", ws.cid)).take(4000);
  const had = new Map(rows.map((r) => [r.key, r]));
  const first = !had.has("seeded");
  if (first) await ctx.db.insert("teamAlerts", { wsId: ws.cid, key: "seeded", since: now });
  const keys = new Set(active.map((a) => a.key));
  for (const r of rows) if (r.key !== "seeded" && !keys.has(r.key)) await ctx.db.delete(r._id);
  const fresh = active.filter((a) => !had.has(a.key));
  for (const a of fresh) await ctx.db.insert("teamAlerts", { wsId: ws.cid, key: a.key, since: now });
  if (first || !fresh.length) return;
  for (const m of managers) {
    // Board alerts only reach people who can see the board.
    const mine = fresh.filter((a) => !a.board || canSeeBoardWith(a.board, m.role, m.user._id));
    if (!mine.length) continue;
    for (const a of mine) {
      await insertNotification(ctx, { cid: uid("n"), userId: m.user._id, wsId: ws.cid, kind: "team", taskId: null, boardId: a.boardId, actorId: a.actorId, text: a.text, at: now, read: false });
    }
    if (m.user.email && (await prefsOf(ctx, m.user)).email !== "off") {
      await ctx.scheduler.runAfter(0, internal.team.sendMail, { kind: "team-alert", to: m.user.email, unsub: await unsubTokenFor(ctx, m.user._id), msg: { workspace: ws.name, alerts: mine.map((a) => a.mail ?? a.text) } });
    }
  }
}

async function digestWorkspace(ctx: MutationCtx, ws: Doc<"workspaces">, now: number, today: string) {
  await ctx.db.patch(ws._id, { teamDigestDate: today });
  const members = await ctx.db.query("members").withIndex("by_ws", (q) => q.eq("wsId", ws.cid)).take(2000);
  if (members.length < 2) return;
  const managers = await managersOf(ctx, members);
  const { rows } = await tasksSince(ctx, ws.cid, now - 90 * DAY);
  const records = rankPeople(rows.map(asTeamTask), members.map((m) => m.userId as string), { now, tz: ws.timezone, days: 30 }).sort(byUrgency);
  const count = (b: string) => records.filter((r) => r.band === b).length;
  const doneWeek = rows.filter((t) => t.done && (t.completedAt ?? 0) >= now - 7 * DAY).length;
  const c = await conditions(ctx, ws, members, now);
  const names = new Map<string, string>();
  for (const r of records) { const u = await ctx.db.get(r.userId as Id<"users">); if (u) names.set(r.userId, u.name ?? "Someone"); }
  const support = records.filter((r) => r.band === "support").slice(0, 10).map((r) => ({
    name: names.get(r.userId) ?? "Someone",
    why: `${Math.round((r.rate ?? 0) * 100)}% on time over 30 days, ${r.overdueNow} overdue now`,
  }));
  const summary = [
    `${doneWeek} done last week`,
    `${count("support")} ${BANDS.support.label.toLowerCase()}`,
    `${c.risk.length} ${c.risk.length === 1 ? "board" : "boards"} at risk`,
  ].join(", ");
  const dateLabel = new Intl.DateTimeFormat("en-US", { timeZone: ws.timezone || "America/Los_Angeles", weekday: "long", month: "long", day: "numeric" }).format(now);
  // Time logged in the last 7 days on the boards each manager can see (src/shared/timesheet.ts).
  const logged = rows.filter((t) => Array.isArray(t.timeLogs) && t.timeLogs.length > 0);
  const boards = logged.length ? new Map((await ctx.db.query("boards").withIndex("by_ws", (q) => q.eq("wsId", ws.cid)).take(500)).map((b) => [b.cid, b])) : new Map<string, Doc<"boards">>();
  for (const m of managers) {
    const risk = c.risk.filter((r) => canSeeBoardWith(r.board, m.role, m.user._id)).map((r) => ({ name: r.board.name, why: `${r.overdue} of ${r.open} open overdue, ${r.doneRecent} done in 14 days` }));
    const mine = logged.filter((t) => { const b = boards.get(t.boardId); return !!b && canSeeBoardWith(b, m.role, m.user._id); });
    const time = timeLine(loggedBetween(mine, now - 7 * DAY, now));
    await insertNotification(ctx, { cid: uid("n"), userId: m.user._id, wsId: ws.cid, kind: "team", taskId: null, boardId: null, actorId: null, text: `Your weekly team digest: ${summary}`, at: now, read: false });
    if (m.user.email && (await prefsOf(ctx, m.user)).email !== "off") {
      await ctx.scheduler.runAfter(0, internal.team.sendMail, {
        kind: "team-digest", to: m.user.email, unsub: await unsubTokenFor(ctx, m.user._id),
        msg: { name: (m.user.name || "").split(" ")[0], workspace: ws.name, dateLabel, summary, support, risk, ...(time ? { time } : {}) },
      });
    }
  }
}

/** "12.5 h logged last week (8 h billable)", or nothing when no time was logged. */
export function timeLine(t: { total: number; billable: number }) {
  if (!t.total) return "";
  return `${hours(t.total)} h logged last week (${hours(t.billable)} h billable)`;
}

/** Hourly: alerts for every workspace, and the digest where it's Monday 8:00. */
export const sweep = internalMutation({
  args: { cursor: v.optional(v.union(v.string(), v.null())), now: v.optional(v.number()) },
  handler: async (ctx, { cursor, now }) => {
    const at = now ?? Date.now();
    const page = await ctx.db.query("workspaces").paginate({ numItems: 10, cursor: cursor ?? null });
    for (const ws of page.page) {
      await sweepWorkspace(ctx, ws, at);
      const zone = ws.timezone || "America/Los_Angeles";
      const { hour, weekday } = hourAndDay(zone, at);
      const today = todayInZone(zone, at);
      if (weekday === "Mon" && hour === 8 && ws.teamDigestDate !== today) await digestWorkspace(ctx, ws, at, today);
    }
    if (!page.isDone) await ctx.scheduler.runAfter(0, internal.team.sweep, { cursor: page.continueCursor, now: at });
    return null;
  },
});

const said = v.object({ name: v.string(), why: v.string() });
export const sendMail = internalAction({
  args: {
    kind: v.union(v.literal("team-alert"), v.literal("team-digest")),
    to: v.string(),
    unsub: v.string(),
    msg: v.union(
      v.object({ workspace: v.string(), alerts: v.array(v.string()) }),
      v.object({ name: v.string(), workspace: v.string(), dateLabel: v.string(), summary: v.string(), support: v.array(said), risk: v.array(said), time: v.optional(v.string()) }),
    ),
  },
  handler: async (ctx, a) => {
    const links = { teamUrl: appUrl("/team"), settingsUrl: appUrl("/settings/notifications"), unsubscribeUrl: appUrl(`/unsubscribe?t=${a.unsub}`) };
    const m = a.msg as Record<string, unknown>;
    const mail = a.kind === "team-alert"
      ? teamAlertEmail({ ...(m as { workspace: string; alerts: string[] }), ...links })
      : teamDigestEmail({ ...(m as Parameters<typeof teamDigestEmail>[0]), ...links });
    const res = await sendEmail({ to: a.to, ...mail, unsubscribeUrl: links.unsubscribeUrl, tags: { kind: a.kind } }, ctx);
    if (!res.ok) console.warn(a.kind + " email failed:", res.error);
    return null;
  },
});
