import { ConvexError } from "convex/values";
import type { MutationCtx } from "../_generated/server";
import type { Doc, Id } from "../_generated/dataModel";
import { boardByCid, requireBoard, roleIn, workspaceByCid, type Viewer } from "./viewer";
import { materializeSeries } from "./scheduler";
import { randomToken } from "./random";
import { zonedEpoch } from "./time";
import { insertNotification } from "./notify";
import { runAutomations } from "./automations";
import { dispatchEvents } from "./outbox";
import { internal } from "../_generated/api";
import { addDays, labelNameProblem, todayInZone } from "../../src/shared/core";
import { isBoardColor, pickBoardColor, pickBoardIcon } from "../../src/shared/boardColors";
import { settledAtOf } from "./settled";
import { nextTaskSeq } from "./taskSeq";
import { readPrefs, writePrefs } from "./prefs";
import { cleanStaleDays, leaveList } from "../../src/shared/stale";
import { snoozeProblem } from "../../src/shared/snooze";
import { cleanFields, cleanListTotals } from "../../src/shared/numbers";
import { cleanGuide } from "../../src/shared/guide";
import type { FieldDef } from "../../src/shared/formula";
import { assertGuestRoom, assertSeatFree, planFor } from "./plan";
import { dropEmbedding, dropTaskEmbeddings, markDirty, requeueTask } from "./embed";
import type { Role } from "../../src/shared/core";
import { cancelBillingForDeletedWorkspace, scheduleSeatSync } from "./billing";
import { purgeAssistant } from "./assistantThreads";
import { audit, dropAuditLog } from "./audit";
import { addVote, dropVotes, moveVotes, removeVote } from "./votes";
import { vetAttachments, type CleanAttachment } from "./uploads";
import { cleanTimeLogs } from "../../src/shared/timesheet";
import { canSeeBoardWith } from "../../src/shared/core";
import { placementProblem } from "../../src/shared/placements";
import { approvalChange, nextApproval, type ApprovalChange } from "./approval";
import { dropVersion, timeChanges, type TimeChange } from "./timeEntries";
import { deletePlacements, MASKED, placementsOfTask, placementsOnBoard, taskAccess } from "./placements";

/*
 * Task service: the one write path for the web app (sync.apply), the MCP server, the REST API,
 * Slack, GitHub, forms, and email-to-task. Every caller passes an acting user; every op is checked
 * the same way:
 *   - the actor must be a workspace member who can see the board the document belongs to;
 *   - only whitelisted fields are written, and identity fields (author, creator, key) are set here;
 *   - workspace settings and roles follow the owner/admin rules.
 * Concurrent edits merge per field (last write wins), and comments/activity are separate rows,
 * so two people commenting at once never overwrite each other.
 *
 * While applying, the service records what changed as events (task.created, task.moved, …).
 * After the batch, board automations run inline (they write directly and never emit events, so
 * rules can't trigger rules) and webhooks / Slack posts are queued.
 */

export type AppEvent = {
  type:
    | "task.created" | "task.updated" | "task.moved" | "task.completed" | "task.reopened"
    | "task.assigned" | "task.labeled" | "task.deleted" | "checklist.completed" | "comment.created" | "time.changed" | "task.approval";
  wsId: string;
  boardId: string;
  taskId: string;
  actorId: string;
  at: number;
  data?: Record<string, unknown>;
  /** For board automations only: never sent to webhooks or Slack (e.g. a task placed on another board). */
  quiet?: boolean;
};

type Run = { me: Viewer; events: AppEvent[]; touchedSeries: Set<string>; ai: Map<string, boolean> };

type Fields = Record<string, unknown>;

const pick = (f: Fields | undefined, keys: readonly string[]): Fields => {
  const out: Fields = {};
  if (!f) return out;
  for (const k of keys) if (k in f) out[k] = f[k] === undefined ? null : f[k];
  return out;
};
const str = (x: unknown, max = 5000) => (typeof x === "string" ? x.slice(0, max) : "");
const strArr = (x: unknown) => (Array.isArray(x) ? x.filter((s): s is string => typeof s === "string") : []);
const nullable = <T>(x: T | undefined) => (x === undefined ? null : x);

/* Field whitelists. Anything else the client sends is ignored. */
const WS_FIELDS = ["name", "icon", "avatar", "timezone", "defaultVisibility"] as const;
// `starred` is gone: stars are per person now (boardStars, the "stars" collection below).
const BOARD_FIELDS = ["name", "description", "visibility", "memberIds", "archived", "icon", "color", "labels", "completionListId", "listOrder", "savedFilters", "templates", "fields", "categoryId", "sidebarOrder", "listTotals", "guide", "votes", "publicVotes"] as const;
const CATEGORY_FIELDS = ["name", "order"] as const;
const MAX_CATEGORIES = 100;
const MAX_STARS = 500;
const LIST_FIELDS = ["name", "order", "archived", "wipLimit", "staleDays"] as const;
const SERIES_FIELDS = ["listId", "rule", "template", "paused", "ended", "skipped", "generated"] as const;
const TASK_FIELDS = [
  "boardId", "listId", "order", "title", "description", "assigneeIds", "priority", "labelIds", "startDate", "dueDate", "dueTime",
  "done", "completedAt", "checklists", "attachments", "coverAttachmentId", "seriesId", "occurrenceDate", "followers", "archived",
  "archivedWithList", "estimate", "timeLogs", "timer", "parentId", "custom", "blockedBy", "reminder", "remindedFor",
  "snoozedUntil", "clientApproval",
] as const;
const INVITE_FIELDS = ["role", "status", "boardId", "sentAt", "expiresAt"] as const;
const PROFILE_FIELDS = ["name", "title", "color", "avatar", "timezone"] as const;
const SELF_FIELDS = ["prefs", "currentWorkspaceId", "onboarding"] as const;

function cleanLabels(x: unknown) {
  if (!Array.isArray(x)) return [];
  return x
    .filter((l) => l && typeof l === "object")
    .map((l: Fields) => ({ id: str(l.id, 100), name: str(l.name, 200), tone: str(l.tone, 40) || "gray" }));
}
function cleanChecklists(x: unknown) {
  if (!Array.isArray(x)) return [];
  return x
    .filter((c) => c && typeof c === "object")
    .map((c: Fields) => ({
      id: str(c.id, 100),
      title: str(c.title, 500),
      items: (Array.isArray(c.items) ? c.items : [])
        .filter((i: unknown) => i && typeof i === "object")
        .map((i: Fields) => ({ id: str(i.id, 100), text: str(i.text, 2000), done: !!i.done })),
    }));
}
/** Shape only; which files a task may point at is checked against the workspace by vetAttachments (lib/uploads.ts). */
function cleanAttachments(x: unknown): CleanAttachment[] {
  if (!Array.isArray(x)) return [];
  const out: CleanAttachment[] = [];
  for (const a of x as Fields[]) {
    if (!a || typeof a !== "object" || !a.id) continue;
    // An imported attachment names the original (task + attachment) instead of a storage id.
    const from = !a.storageId && a.from && typeof a.from === "object" ? { taskId: str((a.from as Fields).taskId, 200), attachmentId: str((a.from as Fields).attachmentId, 100) } : null;
    // Uploads still in flight (no storage id yet) stay local until they finish.
    if (!a.storageId && !(from && from.taskId && from.attachmentId)) continue;
    out.push({
      id: str(a.id, 100),
      name: str(a.name, 500) || "file",
      mime: typeof a.mime === "string" ? a.mime : undefined,
      size: typeof a.size === "number" ? a.size : undefined,
      ...(a.storageId ? { storageId: a.storageId as Id<"_storage"> } : { from: from! }),
      uploaderId: typeof a.uploaderId === "string" ? a.uploaderId : undefined,
      uploadedAt: typeof a.uploadedAt === "number" ? a.uploadedAt : undefined,
    });
  }
  return out;
}

function cleanPin(x: unknown, task: Doc<"tasks">) {
  if (!x || typeof x !== "object") return null;
  const p = x as Fields;
  const attachmentId = str(p.attachmentId, 100);
  if (!task.attachments.some((a) => a.id === attachmentId)) return null;
  const clamp = (n: unknown) => Math.min(1, Math.max(0, typeof n === "number" && Number.isFinite(n) ? n : 0));
  return { attachmentId, x: clamp(p.x), y: clamp(p.y), n: typeof p.n === "number" ? Math.max(1, Math.round(p.n)) : 1, resolved: !!p.resolved };
}

function normalizeTask(f: Fields): Fields {
  const out: Fields = { ...f };
  if ("assigneeIds" in out) out.assigneeIds = strArr(out.assigneeIds);
  if ("labelIds" in out) out.labelIds = strArr(out.labelIds);
  if ("followers" in out) out.followers = strArr(out.followers);
  if ("blockedBy" in out) out.blockedBy = strArr(out.blockedBy);
  if ("checklists" in out) out.checklists = cleanChecklists(out.checklists);
  if ("attachments" in out) out.attachments = cleanAttachments(out.attachments);
  if ("title" in out) out.title = str(out.title, 1000);
  if ("description" in out) out.description = str(out.description, 100000);
  if ("done" in out) out.done = !!out.done;
  if ("order" in out) out.order = typeof out.order === "number" ? out.order : 0;
  // Time logs keep their fields; minutes are whole and non-negative, billable is kept only when true (src/shared/timesheet.ts).
  if ("timeLogs" in out) out.timeLogs = cleanTimeLogs(out.timeLogs);
  if ("snoozedUntil" in out) {
    // The date check is generous by a day either way: the workspace's time zone isn't known here.
    const problem = snoozeProblem(out.snoozedUntil, todayInZone("UTC"));
    if (problem) throw new ConvexError(problem);
    out.snoozedUntil = out.snoozedUntil || null;
  }
  return out;
}
function normalizeBoard(f: Fields): Fields {
  const out: Fields = { ...f };
  if ("labels" in out) out.labels = cleanLabels(out.labels);
  if ("memberIds" in out) out.memberIds = strArr(out.memberIds);
  if ("listOrder" in out) out.listOrder = strArr(out.listOrder);
  if ("name" in out) out.name = str(out.name, 300) || "Untitled board";
  if ("visibility" in out) out.visibility = out.visibility === "private" ? "private" : "workspace";
  if ("icon" in out) out.icon = str(out.icon, 60) || undefined;
  // A palette key (src/shared/boardColors.ts); empty clears it (the app then shows the board's
  // stable fallback colour), anything else is refused.
  if ("color" in out) {
    if (out.color == null || out.color === "") out.color = undefined;
    else if (!isBoardColor(out.color)) throw new ConvexError("That isn't one of the board colours.");
  }
  if ("categoryId" in out) out.categoryId = typeof out.categoryId === "string" && out.categoryId ? str(out.categoryId, 200) : null;
  if ("sidebarOrder" in out) out.sidebarOrder = finite(out.sidebarOrder);
  if ("guide" in out) out.guide = cleanGuide(out.guide);
  if ("votes" in out) out.votes = !!out.votes;
  if ("publicVotes" in out) out.publicVotes = !!out.publicVotes;
  if ("listTotals" in out) {
    const t = cleanListTotals(out.listTotals);
    if (t && "error" in t) throw new ConvexError(t.error);
    out.listTotals = t;
  }
  return out;
}

/**
 * Custom fields (src/shared/numbers.ts cleanFields): bounded shapes, and formula fields that parse,
 * use only number fields and don't loop. A new formula needs a plan with Reports (Pro, Business).
 */
function checkFields(f: Fields, before: unknown, ws: Pick<Doc<"workspaces">, "plan"> | null) {
  if (!("fields" in f)) return;
  const prev = (Array.isArray(before) ? before : []) as FieldDef[];
  const { fields, problem } = cleanFields(f.fields, prev);
  if (problem) throw new ConvexError(problem);
  const hadFormula = new Set(prev.filter((x) => x && x.type === "formula").map((x) => x.id));
  if (fields.some((x) => x.type === "formula" && !hadFormula.has(x.id)) && !planFor(ws).features.reports) {
    throw new ConvexError(`Formula fields are part of the Pro plan. This workspace is on ${planFor(ws).name}; an owner or admin can upgrade in Settings → Plan & billing.`);
  }
  f.fields = fields;
}

const finite = (x: unknown) => (typeof x === "number" && Number.isFinite(x) ? x : null);

/** A sidebar category of this workspace, or a refusal. */
async function categoryIn(ctx: MutationCtx, wsId: string, cid: string) {
  const c = await ctx.db.query("boardCategories").withIndex("by_cid", (q) => q.eq("cid", cid)).unique();
  if (!c || c.wsId !== wsId) throw new ConvexError("That category no longer exists.");
  return c;
}

type CidTable = "boards" | "lists" | "tasks" | "comments" | "activity" | "series" | "notifications" | "invitations";
async function byCid<T extends CidTable>(ctx: MutationCtx, table: T, cid: string): Promise<Doc<T> | null> {
  // Every CidTable has a `by_cid` index on its `cid` string field.
  const q = ctx.db.query(table as "tasks").withIndex("by_cid", (ix) => ix.eq("cid", cid));
  return (await q.unique()) as Doc<T> | null;
}

const isManager = (role: Role | null) => role === "owner" || role === "admin";


/** Schedules the reminder job for a task's current due date and reminder setting. */
async function scheduleReminder(ctx: MutationCtx, taskCid: string) {
  const t = await byCid(ctx, "tasks", taskCid);
  if (!t || !t.dueDate || t.done || t.archived) return;
  const days = Number(t.reminder);
  if (t.reminder == null || t.reminder === "none" || !Number.isFinite(days)) return;
  const tag = `${t.dueDate}:${t.reminder}`;
  if (t.remindedFor === tag) return;
  const ws = await workspaceByCid(ctx, t.wsId);
  const at = zonedEpoch(addDays(t.dueDate, -days), t.dueTime, ws?.timezone);
  await ctx.scheduler.runAt(Math.max(Date.now(), at), internal.jobs.fireReminder, { taskCid, tag });
}

/**
 * Schedules the wake-up for a snoozed task: midnight at the start of its date in the workspace's
 * time zone. The job checks the date it was scheduled for, so a changed or cleared snooze makes
 * older jobs no-ops.
 */
async function scheduleWake(ctx: MutationCtx, taskCid: string) {
  const t = await byCid(ctx, "tasks", taskCid);
  if (!t || !t.snoozedUntil) return;
  const ws = await workspaceByCid(ctx, t.wsId);
  const at = zonedEpoch(t.snoozedUntil, "00:00", ws?.timezone);
  await ctx.scheduler.runAt(Math.max(Date.now(), at), internal.jobs.wakeSnoozed, { taskCid, tag: t.snoozedUntil });
}

/* ───────── per-collection handlers ───────── */

async function applyWorkspace(ctx: MutationCtx, me: Viewer, o: Op, source: string) {
  const ws = await workspaceByCid(ctx, o.id);
  if (o.op === "del") {
    if (!ws) return;
    if (ws.ownerId !== me.userId) throw new ConvexError("Only the owner can delete a workspace.");
    await deleteWorkspace(ctx, ws.cid);
    await ctx.db.delete(ws._id);
    return;
  }
  const f = pick(o.f, WS_FIELDS);
  if (!ws) {
    const name = str(o.f?.name, 200).trim();
    if (!name) throw new ConvexError("Give the workspace a name.");
    await ctx.db.insert("workspaces", {
      cid: o.id,
      name,
      icon: str(o.f?.icon, 4) || name.slice(0, 1).toUpperCase(),
      timezone: str(o.f?.timezone, 80) || "America/Los_Angeles",
      defaultVisibility: o.f?.defaultVisibility === "private" ? "private" : "workspace",
      ownerId: me.userId,
      taskSeq: 0,
    });
    await ctx.db.insert("members", { wsId: o.id, userId: me.userId, role: "owner", joinedAt: Date.now() });
    await audit(ctx, { wsId: o.id, actorId: me.userId, action: "workspace.created", source, targetId: o.id, targetName: name });
    return;
  }
  const role = await roleIn(ctx, ws.cid, me.userId);
  if (Object.keys(f).length) {
    if (!isManager(role)) throw new ConvexError("Only the workspace owner or an admin can change workspace settings.");
    const changes = (Object.keys(f) as (keyof typeof ws)[])
      .filter((k) => (f[k] ?? null) !== (ws[k] ?? null))
      .map((k) => (k === "avatar" || k === "icon" ? { field: k } : { field: k, from: ws[k] ?? null, to: f[k] ?? null }));
    await ctx.db.patch(ws._id, f as Partial<Doc<"workspaces">>);
    if (changes.length) await audit(ctx, { wsId: ws.cid, actorId: me.userId, action: "workspace.settings_changed", source, targetId: ws.cid, targetName: ws.name, meta: { changes } });
  }
  // Ownership transfer: only the current owner, and only to an existing member.
  if (o.f && typeof o.f.ownerId === "string" && o.f.ownerId !== ws.ownerId) {
    if (ws.ownerId !== me.userId) throw new ConvexError("Only the owner can transfer ownership.");
    const next = await ctx.db
      .query("members")
      .withIndex("by_ws_and_user", (q) => q.eq("wsId", ws.cid).eq("userId", o.f!.ownerId as Id<"users">))
      .unique();
    if (!next) throw new ConvexError("The new owner has to be a member of the workspace.");
    await ctx.db.patch(ws._id, { ownerId: next.userId });
    await ctx.db.patch(next._id, { role: "owner" });
    const mine = await ctx.db
      .query("members")
      .withIndex("by_ws_and_user", (q) => q.eq("wsId", ws.cid).eq("userId", me.userId))
      .unique();
    if (mine) await ctx.db.patch(mine._id, { role: "admin" });
    await audit(ctx, { wsId: ws.cid, actorId: me.userId, action: "workspace.ownership_transferred", source, targetId: next.userId });
  }
}

async function applyMember(ctx: MutationCtx, me: Viewer, o: Op, source: string) {
  const [wsId, userId] = o.id.split(":");
  const ws = await workspaceByCid(ctx, wsId);
  if (!ws) return;
  const myRole = await roleIn(ctx, wsId, me.userId);
  const row = await ctx.db
    .query("members")
    .withIndex("by_ws_and_user", (q) => q.eq("wsId", wsId).eq("userId", userId as Id<"users">))
    .unique();
  if (o.op === "del") {
    if (!row) return;
    const self = userId === me.userId;
    if (row.role === "owner") throw new ConvexError("The owner can't leave or be removed. Transfer ownership first.");
    if (!self && !isManager(myRole)) throw new ConvexError("Only the workspace owner or an admin can remove people.");
    await ctx.db.delete(row._id);
    if (row.role !== "guest") await scheduleSeatSync(ctx, wsId);
    await audit(ctx, self
      ? { wsId, actorId: me.userId, action: "member.left", source, targetId: userId, meta: { role: row.role } }
      : { wsId, actorId: me.userId, action: "member.removed", source, targetId: userId, meta: { role: row.role } });
    // Their Keni AI chats and their starred boards in this workspace go with them.
    await purgeAssistant(ctx, { wsId, userId: row.userId });
    await dropStars(ctx, row.userId, wsId);
    // Drop them from private boards in this workspace too.
    const boards = await ctx.db.query("boards").withIndex("by_ws", (q) => q.eq("wsId", wsId)).take(500);
    for (const b of boards) {
      if (b.memberIds.includes(userId)) await ctx.db.patch(b._id, { memberIds: b.memberIds.filter((x) => x !== userId) });
    }
    return;
  }
  const role = String(o.f?.role || "member") as Role;
  if (!["admin", "member", "guest"].includes(role)) return; // owner changes go through ownership transfer
  if (!row) return; // people join through invitations, never by a direct write
  if (row.role === "owner") return;
  if (!isManager(myRole)) throw new ConvexError("Only the workspace owner or an admin can change roles.");
  if (row.role !== role) {
    await ctx.db.patch(row._id, { role });
    if (row.role === "guest" || role === "guest") await scheduleSeatSync(ctx, wsId);
    await audit(ctx, { wsId, actorId: me.userId, action: "member.role_changed", source, targetId: userId, meta: { from: row.role, to: role } });
  }
}

async function applyUser(ctx: MutationCtx, me: Viewer, o: Op) {
  const target = o.id as Id<"users">;
  const user = await ctx.db.get(target);
  if (!user || o.op === "del") return;
  const profile = pick(o.f, PROFILE_FIELDS);
  if (target === me.userId) {
    const self = pick(o.f, SELF_FIELDS);
    const patch: Fields = { ...profile, ...self };
    if ("name" in patch) patch.name = str(patch.name, 200);
    if ("avatar" in patch && patch.avatar !== null && str(patch.avatar, 400000).length !== String(patch.avatar).length) {
      throw new ConvexError("That picture is too large.");
    }
    for (const k of Object.keys(patch)) if (patch[k] === null && k !== "currentWorkspaceId" && k !== "onboarding") patch[k] = undefined;
    // Preferences have their own row (lib/prefs.ts), so changing one doesn't rewrite the user document.
    if ("prefs" in patch) {
      const prefs = patch.prefs;
      delete patch.prefs;
      await writePrefs(ctx, target, prefs && typeof prefs === "object" && !Array.isArray(prefs) ? (prefs as Record<string, unknown>) : {});
    }
    if (Object.keys(patch).length) await ctx.db.patch(target, patch as Partial<Doc<"users">>);
    return;
  }
  // Admins can set a teammate's job title and picture (Members screen); nothing else.
  const allowed = pick(profile, ["title", "avatar"]);
  if (!Object.keys(allowed).length) return;
  const theirs = await ctx.db.query("members").withIndex("by_user", (q) => q.eq("userId", target)).take(200);
  let ok = false;
  for (const m of theirs) if (isManager(await roleIn(ctx, m.wsId, me.userId))) ok = true;
  if (!ok) throw new ConvexError("Only a workspace owner or admin can edit a teammate's profile.");
  for (const k of Object.keys(allowed)) if (allowed[k] === null) allowed[k] = undefined;
  await ctx.db.patch(target, allowed as Partial<Doc<"users">>);
}

async function applyBoard(ctx: MutationCtx, me: Viewer, o: Op, source: string, ev: AppEvent[]) {
  const board = await boardByCid(ctx, o.id);
  if (o.op === "del") {
    if (!board) return;
    const { role } = await requireBoard(ctx, board.cid, me.userId);
    if (!isManager(role) && board.creatorId !== me.userId) throw new ConvexError("Only the board's creator or an admin can delete it.");
    const live = (await ctx.db.query("tasks").withIndex("by_board", (q) => q.eq("boardId", board.cid)).take(4000)).filter((t) => !t.deletedAt);
    const tasks = live.length;
    // Its hours go with it: said once for the whole board, before the rows are gone.
    const gone: TimeChange[] = [];
    for (const t of live) {
      gone.push(...await timeChanges(ctx, t.wsId, t, { logs: t.timeLogs, board }, null));
      pushApproval(ev, { wsId: t.wsId, boardId: board.cid, taskId: t.cid, actorId: me.userId, at: Date.now() }, await approvalChange(ctx, t.wsId, t, board, t.clientApproval ?? null, null));
    }
    pushTime(ev, { wsId: board.wsId, boardId: board.cid, taskId: "", actorId: me.userId, at: Date.now() }, gone);
    await audit(ctx, { wsId: board.wsId, actorId: me.userId, action: "board.deleted", source, targetId: board.cid, targetName: board.name, meta: { tasks } });
    await deleteBoardContents(ctx, board.cid);
    // Everyone's star on it goes with it (its category reference goes with the row).
    for (const s of await ctx.db.query("boardStars").withIndex("by_board", (q) => q.eq("boardId", board.cid)).take(2000)) await ctx.db.delete(s._id);
    await ctx.db.delete(board._id);
    return;
  }
  const f = normalizeBoard(pick(o.f, BOARD_FIELDS));
  if (!board) {
    const wsId = str(o.f?.wsId, 200);
    const role = await roleIn(ctx, wsId, me.userId);
    if (!role || role === "guest") throw new ConvexError("You can't create boards in this workspace.");
    if (f.categoryId) await categoryIn(ctx, wsId, f.categoryId as string);
    checkFields(f, [], await workspaceByCid(ctx, wsId));
    // Every way a board gets made (the app, templates, imports, Keni AI, duplicates) lands here, so
    // a board that arrives without a colour or icon gets one: random, avoiding the ones the
    // workspace's other boards already show until every one is used.
    let color = f.color as Doc<"boards">["color"];
    let icon = f.icon as string | undefined;
    if (!color || !icon) {
      const others = await ctx.db.query("boards").withIndex("by_ws", (q) => q.eq("wsId", wsId)).take(1000);
      if (!color) color = pickBoardColor(others);
      if (!icon) icon = pickBoardIcon(others);
    }
    await ctx.db.insert("boards", {
      cid: o.id,
      wsId,
      name: (f.name as string) || "Untitled board",
      visibility: (f.visibility as string) || "workspace",
      memberIds: (f.memberIds as string[]) || [me.userId],
      labels: (f.labels as Doc<"boards">["labels"]) || [],
      listOrder: (f.listOrder as string[]) || [],
      description: (f.description as string) || "",
      creatorId: me.userId,
      archived: !!f.archived,
      categoryId: (f.categoryId as string | null) ?? null,
      sidebarOrder: (f.sidebarOrder as number | null) ?? null,
      icon,
      color,
      completionListId: nullable(f.completionListId as string | null),
      savedFilters: f.savedFilters ?? [],
      templates: f.templates ?? [],
      fields: f.fields ?? [],
      listTotals: (f.listTotals as Doc<"boards">["listTotals"]) ?? null,
      ...(f.guide ? { guide: f.guide as string } : {}),
      ...(f.votes ? { votes: true } : {}),
      // The request page lists a board's open requests, so a private board never gets visitor voting.
      ...(f.votes && f.publicVotes && f.visibility !== "private" && planFor(await workspaceByCid(ctx, wsId)).features.shareLinks ? { publicVotes: true } : {}),
      createdAt: Date.now(),
    });
    await audit(ctx, { wsId, actorId: me.userId, action: "board.created", source, targetId: o.id, targetName: (f.name as string) || "Untitled board", meta: { visibility: (f.visibility as string) || "workspace" } });
    return;
  }
  const { role } = await requireBoard(ctx, board.cid, me.userId);
  if (role === "guest" && ("visibility" in f || "memberIds" in f)) throw new ConvexError("Guests can't change who sees a board.");
  // The board guide is the team's own rules: guests read it, members and admins write it.
  if (role === "guest" && "guide" in f && f.guide !== (board.guide ?? "")) throw new ConvexError("Guests can read the board guide but can't change it.");
  // Categories and the shared sidebar order belong to members; guests see them as they are.
  if ("categoryId" in f || "sidebarOrder" in f) {
    if (role === "guest") throw new ConvexError("Guests can't organise the workspace's boards.");
    if (f.categoryId) await categoryIn(ctx, board.wsId, f.categoryId as string);
  }
  // Votes are a board setting: members and admins turn them on; visitor voting needs share links (Pro).
  const flips = (k: "votes" | "publicVotes") => k in f && !!f[k] !== !!board[k];
  if (role === "guest" && (flips("votes") || flips("publicVotes"))) throw new ConvexError("Guests can't change the board's settings.");
  const willBePrivate = ("visibility" in f ? f.visibility : board.visibility) === "private";
  if (flips("publicVotes") && f.publicVotes) {
    // Visitors would see the open requests' titles, so a private board's stay private.
    if (willBePrivate) throw new ConvexError("Visitors can't vote on a private board's requests. Make the board visible to the workspace first.");
    const plan = planFor(await workspaceByCid(ctx, board.wsId));
    if (!plan.features.shareLinks) throw new ConvexError(`Voting on the request page is part of the Pro plan. This workspace is on ${plan.name}; an owner or admin can upgrade in Settings → Plan & billing.`);
  }
  // Making a board private turns visitor voting off with it (forms.votingOpen checks too).
  if (willBePrivate && board.publicVotes) f.publicVotes = false;
  if (Array.isArray(f.labels)) assertLabelNames(board.labels, f.labels as Doc<"boards">["labels"]);
  if ("fields" in f) checkFields(f, board.fields, await workspaceByCid(ctx, board.wsId));
  if (Array.isArray(f.memberIds) && f.memberIds.length > board.memberIds.length) {
    const ws = await workspaceByCid(ctx, board.wsId);
    if (ws) await assertGuestRoom(ctx, ws, f.memberIds as string[]);
  }
  if (Object.keys(f).length) await ctx.db.patch(board._id, f as Partial<Doc<"boards">>);
  await auditBoardChange(ctx, me, board, f, source);
}

/**
 * New and renamed labels can't be named like a task field or like another label on the board
 * (src/shared/core.ts). Labels that kept their name pass, so boards made before the rule still save.
 */
function assertLabelNames(before: Doc<"boards">["labels"], after: Doc<"boards">["labels"]) {
  const was = new Map(before.map((l) => [l.id, l.name.trim().toLowerCase()]));
  for (const l of after) {
    if (was.get(l.id) === l.name.trim().toLowerCase()) continue;
    const problem = labelNameProblem(l.name, after, l.id);
    if (problem) throw new ConvexError(problem + ".");
  }
}

/** The board changes worth a line in the audit log: name, archive, visibility, who's on a private board. */
async function auditBoardChange(ctx: MutationCtx, me: Viewer, board: Doc<"boards">, f: Fields, source: string) {
  const base = { wsId: board.wsId, actorId: me.userId, source, targetId: board.cid };
  const name = typeof f.name === "string" && f.name ? f.name : board.name;
  if (typeof f.name === "string" && f.name && f.name !== board.name) await audit(ctx, { ...base, action: "board.renamed", targetName: f.name, meta: { from: board.name, to: f.name } });
  if ("archived" in f && !!f.archived !== !!board.archived) await audit(ctx, { ...base, action: f.archived ? "board.archived" : "board.restored", targetName: name });
  if (typeof f.visibility === "string" && f.visibility !== board.visibility) await audit(ctx, { ...base, action: "board.visibility_changed", targetName: name, meta: { from: board.visibility, to: f.visibility } });
  const visibility = (f.visibility as string) || board.visibility;
  if (Array.isArray(f.memberIds) && visibility === "private") {
    const next = f.memberIds as string[];
    const added = next.filter((id) => !board.memberIds.includes(id));
    const removed = board.memberIds.filter((id) => !next.includes(id));
    if (added.length || removed.length) await audit(ctx, { ...base, action: "board.access_changed", targetName: name, meta: { added, removed } });
  }
}

async function applyList(ctx: MutationCtx, me: Viewer, o: Op) {
  const list = await byCid(ctx, "lists", o.id);
  if (o.op === "del") {
    if (!list) return;
    await requireBoard(ctx, list.boardId, me.userId);
    await ctx.db.delete(list._id);
    // Tasks of other boards placed in this column stop showing on this board.
    await deletePlacements(ctx, (await placementsOnBoard(ctx, list.boardId)).filter((p) => p.listId === list.cid));
    return;
  }
  const f = pick(o.f, LIST_FIELDS);
  if ("name" in f) f.name = str(f.name, 300) || "Untitled list";
  if ("staleDays" in f) f.staleDays = cleanStaleDays(f.staleDays);
  if (!list) {
    const boardId = str(o.f?.boardId, 200);
    const { board } = await requireBoard(ctx, boardId, me.userId);
    await ctx.db.insert("lists", {
      cid: o.id,
      wsId: board.wsId,
      boardId,
      name: (f.name as string) || "New list",
      order: typeof f.order === "number" ? f.order : 0,
      archived: !!f.archived,
      wipLimit: nullable(f.wipLimit as number | null),
      staleDays: (f.staleDays as number | null | undefined) ?? null,
    });
    return;
  }
  await requireBoard(ctx, list.boardId, me.userId);
  if (Object.keys(f).length) await ctx.db.patch(list._id, f as Partial<Doc<"lists">>);
}

async function applySeries(ctx: MutationCtx, me: Viewer, o: Op, touched: Set<string>) {
  const s = await byCid(ctx, "series", o.id);
  if (o.op === "del") {
    if (!s) return;
    await requireBoard(ctx, s.boardId, me.userId);
    await ctx.db.delete(s._id);
    return;
  }
  const f = pick(o.f, SERIES_FIELDS);
  if (!s) {
    const boardId = str(o.f?.boardId, 200);
    const { board } = await requireBoard(ctx, boardId, me.userId);
    await ctx.db.insert("series", {
      cid: o.id,
      wsId: board.wsId,
      boardId,
      listId: nullable(f.listId as string | null),
      rule: f.rule ?? null,
      template: f.template ?? {},
      paused: !!f.paused,
      ended: !!f.ended,
      skipped: strArr(f.skipped),
      generated: f.generated ?? {},
      createdAt: Date.now(),
      createdBy: me.userId,
    });
  } else {
    await requireBoard(ctx, s.boardId, me.userId);
    if ("skipped" in f) f.skipped = strArr(f.skipped);
    if (Object.keys(f).length) await ctx.db.patch(s._id, f as Partial<Doc<"series">>);
  }
  touched.add(o.id);
}

// Task fields that belong to its home board: only people who can see that board change them.
const HOME_ONLY = ["boardId", "listId", "order", "archived", "archivedWithList", "labelIds", "custom", "seriesId", "occurrenceDate", "parentId", "blockedBy"] as const;

/** Work starts when a task is outside its board's first list (Reports → cycle time). */
const startsWork = (board: Doc<"boards">, listId: string) => !!listId && board.listOrder.length > 0 && board.listOrder[0] !== listId;

async function applyTask(ctx: MutationCtx, me: Viewer, o: Op, ev: AppEvent[], ai: Map<string, boolean>, source: string) {
  const task = await byCid(ctx, "tasks", o.id);
  const now = Date.now();
  const base = task ? { wsId: task.wsId, boardId: task.boardId, taskId: task.cid, actorId: me.userId, at: now } : null;
  if (o.op === "del") {
    if (!task || task.deletedAt) return;
    const { board } = await requireBoard(ctx, task.boardId, me.userId);
    // Deleting moves the task to Trash for 30 days (Settings → Data & Trash → Trash); a daily job purges it.
    // A request to the client is withdrawn with it: coming back from Trash doesn't ask again.
    await ctx.db.patch(task._id, { deletedAt: now, deletedBy: me.userId, ...(task.clientApproval ? { clientApproval: null } : {}) });
    await audit(ctx, { wsId: task.wsId, actorId: me.userId, action: "task.trashed", source, targetId: task.cid, targetName: task.title, meta: { key: task.key, board: board.name } });
    await dropTaskEmbeddings(ctx, task.cid);
    ev.push({ ...base!, type: "task.deleted" });
    pushTime(ev, base!, await timeChanges(ctx, task.wsId, task, { logs: task.timeLogs, board }, null));
    pushApproval(ev, base!, await approvalChange(ctx, task.wsId, task, board, task.clientApproval ?? null, null));
    return;
  }
  const f = normalizeTask(pick(o.f, TASK_FIELDS));
  const restored = !!task?.deletedAt;
  if (task && task.deletedAt) {
    // A full re-create of a trashed task (Undo after delete) restores it; stray edits are ignored.
    if (!("boardId" in f)) return;
    await requireBoard(ctx, task.boardId, me.userId);
    await ctx.db.patch(task._id, { deletedAt: null, deletedBy: null });
    await requeueTask(ctx, task.wsId, task.cid);
  }
  if (f.parentId && typeof f.parentId === "string") {
    // Subtasks stay on their parent's board.
    const parent = await byCid(ctx, "tasks", f.parentId);
    if (!parent) f.parentId = null;
  }
  if (!task) {
    const boardId = str(o.f?.boardId, 200);
    const { board } = await requireBoard(ctx, boardId, me.userId);
    const ws = await workspaceByCid(ctx, board.wsId);
    if (!ws) throw new ConvexError("That workspace no longer exists.");
    if ("attachments" in f) f.attachments = await vetAttachments(ctx, board.wsId, me.userId, [], f.attachments as CleanAttachment[]);
    const seq = await nextTaskSeq(ctx, ws);
    await ctx.db.insert("tasks", {
      cid: o.id,
      wsId: board.wsId,
      boardId,
      listId: str(f.listId, 200),
      order: (f.order as number) ?? 0,
      key: "TSK-" + seq,
      title: (f.title as string) || "Untitled task",
      description: (f.description as string) || "",
      assigneeIds: (f.assigneeIds as string[]) || [],
      priority: (f.priority as string) || "none",
      labelIds: (f.labelIds as string[]) || [],
      startDate: nullable(f.startDate as string | null),
      dueDate: nullable(f.dueDate as string | null),
      dueTime: nullable(f.dueTime as string | null),
      done: !!f.done,
      completedAt: nullable(f.completedAt as number | null),
      checklists: (f.checklists as Doc<"tasks">["checklists"]) || [],
      attachments: (f.attachments as Doc<"tasks">["attachments"]) || [],
      coverAttachmentId: nullable(f.coverAttachmentId as string | null),
      seriesId: nullable(f.seriesId as string | null),
      occurrenceDate: nullable(f.occurrenceDate as string | null),
      followers: (f.followers as string[]) || [me.userId],
      archived: !!f.archived,
      archivedWithList: nullable(f.archivedWithList as string | null),
      createdAt: now,
      createdBy: me.userId,
      updatedAt: now,
      estimate: nullable(f.estimate as number | null),
      timeLogs: f.timeLogs ?? [],
      timer: f.timer ?? null,
      parentId: nullable(f.parentId as string | null),
      custom: f.custom ?? {},
      blockedBy: (f.blockedBy as string[]) || [],
      reminder: f.reminder ?? null,
      remindedFor: nullable(f.remindedFor as string | null),
      settledAt: settledAtOf({ done: !!f.done, completedAt: nullable(f.completedAt as number | null), archived: !!f.archived, updatedAt: now }),
      startedAt: startsWork(board, str(f.listId, 200)) ? now : null,
      listEnteredAt: now,
      listTime: {},
      snoozedUntil: (f.snoozedUntil as string | null | undefined) ?? null,
      snoozedBy: f.snoozedUntil ? me.userId : null,
    });
    await markDirty(ctx, board.wsId, "task", o.id, ai);
    if (f.reminder != null) await scheduleReminder(ctx, o.id);
    if (f.snoozedUntil) await scheduleWake(ctx, o.id);
    ev.push({ type: "task.created", wsId: board.wsId, boardId, taskId: o.id, actorId: me.userId, at: now, data: { listId: str(f.listId, 200) } });
    if (f.done) ev.push({ type: "task.completed", wsId: board.wsId, boardId, taskId: o.id, actorId: me.userId, at: now });
    const made = { cid: o.id, key: "TSK-" + seq, title: (f.title as string) || "Untitled task" };
    pushTime(ev, { wsId: board.wsId, boardId, taskId: o.id, actorId: me.userId, at: now }, await timeChanges(ctx, board.wsId, made, null, { logs: f.timeLogs, board }));
    return;
  }
  const access = await taskAccess(ctx, task, me.userId);
  let board = access.home;
  if (!access.viaHome) {
    // Someone who sees this task only on another board (its home is private to them) edits the
    // shared task, but its home column, board, labels and fields belong to the home board. The app
    // gets these masked (listId ""), so an unchanged or blank value is just dropped.
    for (const k of HOME_ONLY) {
      if (!(k in f)) continue;
      const json = JSON.stringify(f[k] ?? null);
      const same = json === JSON.stringify((task as Fields)[k] ?? null);
      const masked = k in MASKED && json === JSON.stringify(MASKED[k as keyof typeof MASKED]);
      if (!same && !masked) throw new ConvexError("This task's home board is private to you. Move it on " + access.via!.name + " instead.");
      delete f[k];
    }
  }
  if ("boardId" in f && f.boardId !== task.boardId) {
    // Moving a task to another board: the viewer needs that board too, and it must be in the same workspace.
    ({ board } = await requireBoard(ctx, String(f.boardId), me.userId));
    if (board.wsId !== task.wsId) throw new ConvexError("Tasks can only move between boards in the same workspace.");
  }
  if ("attachments" in f) f.attachments = await vetAttachments(ctx, task.wsId, me.userId, task.attachments, f.attachments as CleanAttachment[]);
  if ("clientApproval" in f) f.clientApproval = nextApproval(f.clientApproval, task.clientApproval ?? null, me.userId, access.role, now);
  const changed = Object.keys(f).filter((k) => JSON.stringify(f[k]) !== JSON.stringify((task as Fields)[k] ?? null));
  if (restored || changed.includes("timeLogs") || changed.includes("boardId")) {
    const after = { ...task, ...f } as Doc<"tasks">;
    pushTime(ev, { ...base!, boardId: board.cid }, await timeChanges(ctx, task.wsId, after, restored ? null : { logs: task.timeLogs, board: access.home }, { logs: after.timeLogs, board }));
  }
  if (!changed.length) return;
  const next = { ...task, ...f, updatedAt: now } as Doc<"tasks">;
  const moved = changed.includes("listId") || changed.includes("boardId");
  const started = !task.startedAt && moved && startsWork(board, next.listId) ? { startedAt: now } : {};
  // Time in each column: the stay in the old list ends, a new one starts (src/shared/stale.ts).
  const stay = moved ? leaveList(task, now) : {};
  // Who snoozed it gets the Inbox note when it wakes (with its assignees).
  const snoozer = changed.includes("snoozedUntil") ? { snoozedBy: f.snoozedUntil ? me.userId : null } : {};
  await ctx.db.patch(task._id, { ...f, updatedAt: now, settledAt: settledAtOf(next), ...started, ...stay, ...snoozer } as Partial<Doc<"tasks">>);
  if (changed.includes("snoozedUntil")) await scheduleWake(ctx, o.id);
  if (changed.includes("boardId")) {
    // Votes are read per board, so they follow the task to its new board.
    await moveVotes(ctx, task.cid, next.boardId);
    // A task never shows twice on its own board: moving it home onto a board it was placed on drops that placement.
    await deletePlacements(ctx, (await placementsOfTask(ctx, task.cid)).filter((p) => p.boardId === next.boardId));
  }
  if (changed.includes("title") || changed.includes("description")) await markDirty(ctx, task.wsId, "task", task.cid, ai);
  if ("reminder" in f || "dueDate" in f || "dueTime" in f) await scheduleReminder(ctx, o.id);
  if ("attachments" in f) await collectRemovedFiles(ctx, task, f.attachments as Doc<"tasks">["attachments"]);
  emitTaskChanges(ev, base!, task, f, changed);
  const was = task.clientApproval ?? null;
  if (changed.includes("clientApproval") || (changed.includes("boardId") && was?.state === "waiting")) {
    pushApproval(ev, { ...base!, boardId: board.cid }, await approvalChange(ctx, task.wsId, next, board, was, next.clientApproval ?? null, board.cid === access.home.cid ? undefined : access.home));
  }
}

const pushTime = (ev: AppEvent[], base: Omit<AppEvent, "type">, changes: TimeChange[]) => {
  if (changes.length) ev.push({ ...base, type: "time.changed", data: { changes } });
};

const pushApproval = (ev: AppEvent[], base: Omit<AppEvent, "type">, change: ApprovalChange | null) => {
  if (change) ev.push({ ...base, type: "task.approval", data: { change } });
};

/** Turns one task patch into the events automations, webhooks, and Slack listen for. */
function emitTaskChanges(ev: AppEvent[], base: Omit<AppEvent, "type">, before: Doc<"tasks">, f: Fields, changed: string[]) {
  if (changed.includes("listId") || (changed.includes("boardId") && f.boardId !== before.boardId)) {
    ev.push({ ...base, type: "task.moved", boardId: String(f.boardId ?? before.boardId), data: { from: before.listId, to: f.listId ?? before.listId, fromBoard: before.boardId } });
  }
  if (changed.includes("done")) ev.push({ ...base, type: f.done ? "task.completed" : "task.reopened" });
  if (changed.includes("labelIds")) {
    const added = (f.labelIds as string[]).filter((x) => !before.labelIds.includes(x));
    if (added.length) ev.push({ ...base, type: "task.labeled", data: { added } });
  }
  if (changed.includes("assigneeIds")) {
    const added = (f.assigneeIds as string[]).filter((x) => !before.assigneeIds.includes(x));
    if (added.length) ev.push({ ...base, type: "task.assigned", data: { added } });
  }
  if (changed.includes("checklists")) {
    const all = (cls: Doc<"tasks">["checklists"]) => {
      const items = cls.flatMap((c) => c.items);
      return items.length > 0 && items.every((i) => i.done);
    };
    if (all(f.checklists as Doc<"tasks">["checklists"]) && !all(before.checklists)) ev.push({ ...base, type: "checklist.completed" });
  }
  const quiet = new Set(["order", "updatedAt", "timer", "remindedFor", "overdueFiredFor", "clientApproval"]);
  const fields = changed.filter((k) => !quiet.has(k));
  if (fields.length) ev.push({ ...base, type: "task.updated", data: { fields } });
}

/** Files dropped from a task wait in storageGc; the daily purge deletes them once nothing references them. */
async function collectRemovedFiles(ctx: MutationCtx, task: Doc<"tasks">, next: Doc<"tasks">["attachments"]) {
  const keep = new Set(next.map((a) => a.storageId).filter(Boolean));
  for (const a of task.attachments) {
    if (a.storageId && !keep.has(a.storageId)) await ctx.db.insert("storageGc", { storageId: a.storageId, wsId: task.wsId, at: Date.now() });
  }
}

/** The task a comment, history line or notification is about: anyone who sees it, on its home board or a board it's placed on. */
async function taskScope(ctx: MutationCtx, me: Viewer, taskCid: string) {
  const task = await byCid(ctx, "tasks", taskCid);
  if (!task) throw new ConvexError("That task no longer exists.");
  const { role } = await taskAccess(ctx, task, me.userId);
  return { task, role };
}

async function applyComment(ctx: MutationCtx, me: Viewer, o: Op, ev: AppEvent[], ai: Map<string, boolean>) {
  const c = await byCid(ctx, "comments", o.id);
  if (o.op === "del") {
    if (!c) return;
    const { role } = await taskScope(ctx, me, c.taskId);
    if (c.authorId !== me.userId && !isManager(role)) throw new ConvexError("You can only delete your own comments.");
    await ctx.db.delete(c._id);
    await dropEmbedding(ctx, c.cid);
    return;
  }
  if (!c) {
    const taskId = str(o.f?.taskId, 200);
    const { task } = await taskScope(ctx, me, taskId);
    const body = str(o.f?.body, 20000).trim();
    if (!body) return;
    await ctx.db.insert("comments", {
      cid: o.id,
      wsId: task.wsId,
      boardId: task.boardId,
      taskId,
      authorId: me.userId,
      body,
      createdAt: Date.now(),
      editedAt: null,
      reactions: o.f?.reactions ?? {},
      pin: cleanPin(o.f?.pin, task),
    });
    await markDirty(ctx, task.wsId, "comment", o.id, ai);
    ev.push({ type: "comment.created", wsId: task.wsId, boardId: task.boardId, taskId, actorId: me.userId, at: Date.now(), data: { commentId: o.id, body } });
    return;
  }
  await taskScope(ctx, me, c.taskId);
  const patch: Fields = {};
  if (o.f && "reactions" in o.f) patch.reactions = o.f.reactions ?? {};
  // Anyone on the board can resolve or reopen a feedback pin; only the author moves it.
  if (o.f && "pin" in o.f && c.pin && o.f.pin && typeof o.f.pin === "object") {
    const next = o.f.pin as Fields;
    patch.pin = { ...c.pin, resolved: !!next.resolved };
  }
  if (o.f && ("body" in o.f || "editedAt" in o.f)) {
    if (c.authorId !== me.userId) throw new ConvexError("You can only edit your own comments.");
    if ("body" in o.f) patch.body = str(o.f.body, 20000);
    patch.editedAt = Date.now();
  }
  if (Object.keys(patch).length) await ctx.db.patch(c._id, patch as Partial<Doc<"comments">>);
  if ("body" in patch && patch.body !== c.body) await markDirty(ctx, c.wsId, "comment", c.cid, ai);
}

async function applyActivity(ctx: MutationCtx, me: Viewer, o: Op) {
  if (o.op === "del") return; // history is append-only; it goes away with its task
  if (await byCid(ctx, "activity", o.id)) return;
  const taskId = str(o.f?.taskId, 200);
  const { task } = await taskScope(ctx, me, taskId);
  await ctx.db.insert("activity", {
    cid: o.id,
    wsId: task.wsId,
    boardId: task.boardId,
    taskId,
    userId: me.userId,
    text: str(o.f?.text, 1000),
    at: Date.now(),
  });
}

async function applyNotification(ctx: MutationCtx, me: Viewer, o: Op) {
  const n = await byCid(ctx, "notifications", o.id);
  if (n) {
    if (n.userId !== me.userId) return; // other people's inboxes are theirs to change
    if (o.op === "del") await ctx.db.delete(n._id);
    else if (o.f) {
      const patch: { read?: boolean; archived?: boolean; bookmarked?: boolean } = {};
      if ("read" in o.f) patch.read = !!o.f.read;
      if ("archived" in o.f) patch.archived = !!o.f.archived;
      if ("bookmarked" in o.f) patch.bookmarked = !!o.f.bookmarked;
      if (Object.keys(patch).length) await ctx.db.patch(n._id, patch);
    }
    return;
  }
  if (o.op === "del") return;
  // A new notification for a teammate: both people must belong to the task's workspace.
  const f = o.f || {};
  const userId = str(f.userId, 100);
  const taskId = typeof f.taskId === "string" ? f.taskId : null;
  let wsId: string | undefined;
  let boardId: string | null = null;
  if (taskId) {
    const { task } = await taskScope(ctx, me, taskId);
    wsId = task.wsId;
    boardId = task.boardId;
  }
  if (!wsId) return;
  const theirRole = await roleIn(ctx, wsId, userId as Id<"users">);
  if (!theirRole) return;
  if (userId !== me.userId) {
    const kind = str(f.kind, 40);
    const pref = ((await readPrefs(ctx, userId as Id<"users">)) as { notify?: Record<string, boolean> }).notify;
    const key = kind === "mention" ? "mentions" : kind === "comment" ? "comments" : kind === "assigned" ? "assigned" : kind === "deadline" ? "deadlines" : null;
    if (pref && key && pref[key] === false) return; // they turned this kind off
  }
  await insertNotification(ctx, {
    cid: o.id,
    userId,
    wsId,
    kind: str(f.kind, 40) || "comment",
    taskId,
    boardId,
    actorId: me.userId,
    text: str(f.text, 300),
    at: Date.now(),
    read: userId === me.userId ? !!f.read : false,
  });
}

async function applyInvitation(ctx: MutationCtx, me: Viewer, o: Op, source: string) {
  const inv = await byCid(ctx, "invitations", o.id);
  const wsId = inv ? inv.wsId : str(o.f?.wsId, 200);
  const role = await roleIn(ctx, wsId, me.userId);
  if (!isManager(role)) throw new ConvexError("Only the workspace owner or an admin can manage invitations.");
  if (o.op === "del") {
    if (inv) {
      await ctx.db.delete(inv._id);
      if (inv.status === "pending") await audit(ctx, { wsId, actorId: me.userId, action: "invitation.deleted", source, targetId: inv.cid, targetName: inv.email });
    }
    return;
  }
  const f = pick(o.f, INVITE_FIELDS);
  const inviteRole = ["admin", "member", "guest"].includes(String(f.role)) ? String(f.role) : "member";
  if (!inv) {
    const email = str(o.f?.email, 320).trim().toLowerCase();
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) throw new ConvexError("Check the email address: " + email);
    const ws = await workspaceByCid(ctx, wsId);
    if (ws) await assertSeatFree(ctx, ws, inviteRole, true);
    const now = Date.now();
    await ctx.db.insert("invitations", {
      cid: o.id,
      wsId,
      email,
      role: inviteRole,
      status: "pending",
      token: randomToken(),
      invitedBy: me.userId,
      boardId: typeof f.boardId === "string" ? f.boardId : null,
      sentAt: now,
      expiresAt: now + 7 * 86400e3,
      emailStatus: "queued",
    });
    await ctx.scheduler.runAfter(0, internal.emails.sendInvite, { invitationCid: o.id });
    const board = typeof f.boardId === "string" ? await boardByCid(ctx, f.boardId) : null;
    await audit(ctx, { wsId, actorId: me.userId, action: "invitation.sent", source, targetId: o.id, targetName: email, meta: { role: inviteRole, board: board?.name ?? null } });
    return;
  }
  const patch: Fields = {};
  if ("role" in f) patch.role = inviteRole;
  if (f.status === "revoked" || f.status === "pending") patch.status = f.status;
  if (typeof f.sentAt === "number" && f.sentAt !== inv.sentAt) {
    // Resend: fresh link and a fresh week.
    patch.sentAt = Date.now();
    patch.expiresAt = Date.now() + 7 * 86400e3;
    patch.token = randomToken();
    patch.status = "pending";
    patch.emailStatus = "queued";
    patch.emailError = undefined;
  }
  if (Object.keys(patch).length) await ctx.db.patch(inv._id, patch as Partial<Doc<"invitations">>);
  if (patch.emailStatus === "queued") await ctx.scheduler.runAfter(0, internal.emails.sendInvite, { invitationCid: inv.cid });
  const base = { wsId, actorId: me.userId, source, targetId: inv.cid, targetName: inv.email };
  if (patch.role && patch.role !== inv.role) await audit(ctx, { ...base, action: "invitation.role_changed", meta: { from: inv.role, to: patch.role } });
  if (patch.emailStatus === "queued") await audit(ctx, { ...base, action: "invitation.resent" });
  else if (patch.status === "revoked" && inv.status !== "revoked") await audit(ctx, { ...base, action: "invitation.revoked" });
}

/* ───────── sidebar: categories (shared) and stars (personal) ───────── */

async function applyCategory(ctx: MutationCtx, me: Viewer, o: Op) {
  const c = await ctx.db.query("boardCategories").withIndex("by_cid", (q) => q.eq("cid", o.id)).unique();
  const wsId = c ? c.wsId : str(o.f?.wsId, 200);
  const role = await roleIn(ctx, wsId, me.userId);
  if (!role) throw new ConvexError("You're not a member of this workspace.");
  if (role === "guest") throw new ConvexError("Guests can't change the workspace's categories.");
  if (o.op === "del") {
    if (!c) return;
    // Its boards go back to Boards, including private ones the person deleting can't see.
    for (const b of await ctx.db.query("boards").withIndex("by_category", (q) => q.eq("categoryId", c.cid)).take(1000)) {
      if (b.wsId === c.wsId) await ctx.db.patch(b._id, { categoryId: null });
    }
    await ctx.db.delete(c._id);
    return;
  }
  const f = pick(o.f, CATEGORY_FIELDS);
  if ("name" in f) {
    f.name = str(f.name, 100).trim();
    if (!f.name) throw new ConvexError("Give the category a name.");
  }
  if ("order" in f) f.order = finite(f.order) ?? 0;
  if (!c) {
    if (!(await workspaceByCid(ctx, wsId))) throw new ConvexError("That workspace no longer exists.");
    const existing = await ctx.db.query("boardCategories").withIndex("by_ws", (q) => q.eq("wsId", wsId)).take(MAX_CATEGORIES);
    if (existing.length >= MAX_CATEGORIES) throw new ConvexError(`A workspace can have up to ${MAX_CATEGORIES} categories.`);
    await ctx.db.insert("boardCategories", {
      cid: o.id,
      wsId,
      name: (f.name as string) || "New category",
      order: (f.order as number | undefined) ?? existing.reduce((m, x) => Math.max(m, x.order), 0) + 1024,
      createdBy: me.userId,
      createdAt: Date.now(),
    });
    return;
  }
  if (Object.keys(f).length) await ctx.db.patch(c._id, f as Partial<Doc<"boardCategories">>);
}

/** My star on a board (id = the board's cid): anyone who can see the board stars it for themselves. */
async function applyStar(ctx: MutationCtx, me: Viewer, o: Op) {
  const row = await ctx.db.query("boardStars").withIndex("by_user_and_board", (q) => q.eq("userId", me.userId).eq("boardId", o.id)).unique();
  if (o.op === "del") {
    if (row) await ctx.db.delete(row._id);
    return;
  }
  const order = finite(o.f?.order) ?? Date.now();
  if (row) {
    if (row.order !== order) await ctx.db.patch(row._id, { order });
    return;
  }
  const { board } = await requireBoard(ctx, o.id, me.userId);
  const mine = await ctx.db.query("boardStars").withIndex("by_user_and_ws", (q) => q.eq("userId", me.userId).eq("wsId", board.wsId)).take(MAX_STARS);
  if (mine.length >= MAX_STARS) throw new ConvexError(`You can star up to ${MAX_STARS} boards.`);
  await ctx.db.insert("boardStars", { wsId: board.wsId, userId: me.userId, boardId: board.cid, order });
}

/** Someone leaving a workspace (or their account) takes their stars there with them. */
export async function dropStars(ctx: MutationCtx, userId: Id<"users">, wsId?: string) {
  const rows = await ctx.db
    .query("boardStars")
    .withIndex("by_user_and_ws", (q) => (wsId ? q.eq("userId", userId).eq("wsId", wsId) : q.eq("userId", userId)))
    .take(4000);
  for (const r of rows) await ctx.db.delete(r._id);
}

/* ───────── votes (boards with Votes on) ───────── */

/** My vote on a task (id = the task's cid): put votes, del takes it back. Anyone who can see the board, guests too. */
async function applyVote(ctx: MutationCtx, me: Viewer, o: Op) {
  const row = await ctx.db.query("votes").withIndex("by_task_and_voter", (q) => q.eq("taskId", o.id).eq("voterId", me.userId)).unique();
  if (o.op === "del") {
    if (row) await removeVote(ctx, row);
    return;
  }
  if (row) return;
  const task = await byCid(ctx, "tasks", o.id);
  if (!task || task.deletedAt) throw new ConvexError("That task no longer exists.");
  const { board } = await requireBoard(ctx, task.boardId, me.userId);
  if (!board.votes) throw new ConvexError("Votes are off on this board.");
  await addVote(ctx, { wsId: task.wsId, boardId: task.boardId, taskId: task.cid, voterKind: "member", voterId: me.userId, createdAt: Date.now() });
}

/* ───────── placements: one task on several boards (Pro) ───────── */

/**
 * "Also show on…": the same task in a column of another board (src/shared/placements.ts).
 *  - put, new: anyone but guests who can see BOTH the task's home board and the target board, on
 *    Pro or Business. Free workspaces keep (and can move or remove) the ones they already have.
 *  - put, existing: moving the card on that board (listId, order), by anyone who can see that
 *    board. A move into that board's completion list completes the task, as on its home board.
 *  - del: anyone but guests who can see the placement's board or the task's home board.
 */
async function applyPlacement(ctx: MutationCtx, me: Viewer, o: Op, ev: AppEvent[]) {
  const row = await ctx.db.query("placements").withIndex("by_cid", (q) => q.eq("cid", o.id)).unique();
  const now = Date.now();
  if (o.op === "del") {
    if (!row) return;
    const role = await roleIn(ctx, row.wsId, me.userId);
    if (role === "guest") throw new ConvexError("Guests can't change where a task shows.");
    const sees = (b: Doc<"boards"> | null) => !!b && canSeeBoardWith(b, role, me.userId);
    const task = await byCid(ctx, "tasks", row.taskId);
    if (!sees(await boardByCid(ctx, row.boardId)) && !sees(task ? await boardByCid(ctx, task.boardId) : null)) throw new ConvexError("You don't have access to this board.");
    await ctx.db.delete(row._id);
    return;
  }
  const f = o.f || {};
  if (!row) {
    const task = await byCid(ctx, "tasks", str(f.taskId, 200));
    if (!task || task.deletedAt) throw new ConvexError("That task no longer exists.");
    const { board: home, role } = await requireBoard(ctx, task.boardId, me.userId);
    if (role === "guest") throw new ConvexError("Guests can't show a task on another board.");
    const { board } = await requireBoard(ctx, str(f.boardId, 200), me.userId);
    const plan = planFor(await workspaceByCid(ctx, home.wsId));
    if (!plan.features.reports) throw new ConvexError(`Showing a task on more than one board is part of the Pro plan. This workspace is on ${plan.name}; an owner or admin can upgrade in Settings → Plan & billing.`);
    const list = await byCid(ctx, "lists", str(f.listId, 200));
    const problem = placementProblem({ ...task, id: task.cid }, { ...board, id: board.cid }, list ? { ...list, id: list.cid } : null, await placementsOfTask(ctx, task.cid));
    if (problem) throw new ConvexError(problem);
    await ctx.db.insert("placements", {
      cid: o.id, wsId: task.wsId, taskId: task.cid, boardId: board.cid, listId: list!.cid,
      order: finite(f.order) ?? 0, createdBy: me.userId, createdAt: now, listEnteredAt: now,
    });
    // Rules on that board hear it arrive ("created in list"); webhooks don't, since the task isn't new.
    ev.push({ type: "task.created", wsId: task.wsId, boardId: board.cid, taskId: task.cid, actorId: me.userId, at: now, quiet: true, data: { listId: list!.cid, placement: o.id } });
    return;
  }
  const { board } = await requireBoard(ctx, row.boardId, me.userId);
  const patch: Partial<Doc<"placements">> = {};
  if ("order" in f) patch.order = finite(f.order) ?? row.order;
  if ("listId" in f && f.listId !== row.listId) {
    const list = await byCid(ctx, "lists", str(f.listId, 200));
    if (!list || list.boardId !== row.boardId || list.archived) throw new ConvexError("Pick a column on " + board.name + ".");
    patch.listId = list.cid;
    patch.listEnteredAt = now;
  }
  if (!Object.keys(patch).length) return;
  await ctx.db.patch(row._id, patch);
  if (!patch.listId) return;
  const task = await byCid(ctx, "tasks", row.taskId);
  if (!task || task.deletedAt) return;
  ev.push({ type: "task.moved", wsId: row.wsId, boardId: row.boardId, taskId: task.cid, actorId: me.userId, at: now, data: { from: row.listId, to: patch.listId, fromBoard: row.boardId, placement: row.cid, homeBoard: task.boardId } });
  // That board's completion list completes the task, as moving it there on its home board does.
  if (board.completionListId === patch.listId && !task.done) {
    const next = { ...task, done: true, completedAt: now, updatedAt: now };
    await ctx.db.patch(task._id, { done: true, completedAt: now, updatedAt: now, settledAt: settledAtOf(next) });
    ev.push({ type: "task.completed", wsId: task.wsId, boardId: task.boardId, taskId: task.cid, actorId: me.userId, at: now });
  }
}

/* ───────── cascades ───────── */

async function deleteTaskRows(ctx: MutationCtx, taskCid: string) {
  for (const table of ["comments", "activity"] as const) {
    const rows = await ctx.db.query(table).withIndex("by_task", (q) => q.eq("taskId", taskCid)).take(4000);
    for (const r of rows) await ctx.db.delete(r._id);
  }
  const notes = await ctx.db.query("notifications").withIndex("by_task", (q) => q.eq("taskId", taskCid)).take(4000);
  for (const n of notes) await ctx.db.delete(n._id);
  for (const r of await ctx.db.query("inboxReminders").withIndex("by_task", (q) => q.eq("taskId", taskCid)).take(500)) await ctx.db.delete(r._id);
  await dropVotes(ctx, { by: "task", id: taskCid });
  await deletePlacements(ctx, await placementsOfTask(ctx, taskCid));
  await dropVersion(ctx, taskCid);
}

async function deleteBoardContents(ctx: MutationCtx, boardCid: string) {
  const tasks = await ctx.db.query("tasks").withIndex("by_board", (q) => q.eq("boardId", boardCid)).take(4000);
  for (const t of tasks) {
    // Uploaded files leave storage on the next daily purge (back-dated so they don't wait out the Trash period).
    for (const a of t.attachments) if (a.storageId) await ctx.db.insert("storageGc", { storageId: a.storageId, wsId: t.wsId, at: 0 });
    await deleteTaskRows(ctx, t.cid);
    await dropTaskEmbeddings(ctx, t.cid);
    await ctx.db.delete(t._id);
  }
  const lists = await ctx.db.query("lists").withIndex("by_board", (q) => q.eq("boardId", boardCid)).take(1000);
  for (const l of lists) await ctx.db.delete(l._id);
  // Tasks of other boards placed here stop showing here (they stay on their home board).
  await deletePlacements(ctx, await placementsOnBoard(ctx, boardCid));
  for (const table of ["automations", "forms", "shareLinks"] as const) {
    const rows = await ctx.db.query(table).withIndex("by_board", (q) => q.eq("boardId", boardCid)).take(500);
    for (const r of rows) await ctx.db.delete(r._id);
  }
  for (const r of await ctx.db.query("boardReferences").withIndex("by_boardId", (q) => q.eq("boardId", boardCid)).take(10)) await ctx.db.delete(r._id);
  // All of them: what doesn't fit this transaction is deleted by a follow-up job (lib/votes.ts).
  await dropVotes(ctx, { by: "board", id: boardCid });
}

export async function deleteWorkspace(ctx: MutationCtx, wsId: string) {
  await cancelBillingForDeletedWorkspace(ctx, wsId);
  const boards = await ctx.db.query("boards").withIndex("by_ws", (q) => q.eq("wsId", wsId)).take(500);
  for (const b of boards) {
    await deleteBoardContents(ctx, b.cid);
    await ctx.db.delete(b._id);
  }
  for (const table of ["series", "invitations", "automations", "webhookDeliveries", "webhooks", "embeddings", "embedQueue", "boardCategories", "boardStars", "placements", "uploads", "taskCounters"] as const) {
    const rows = await ctx.db.query(table).withIndex("by_ws", (q) => q.eq("wsId", wsId)).take(4000);
    for (const r of rows) await ctx.db.delete(r._id);
  }
  await dropVotes(ctx, { by: "ws", id: wsId });
  // Team page 1:1 notes and alert state.
  for (const r of await ctx.db.query("teamNotes").withIndex("by_ws", (q) => q.eq("wsId", wsId)).take(4000)) await ctx.db.delete(r._id);
  for (const r of await ctx.db.query("teamAlerts").withIndex("by_ws_and_key", (q) => q.eq("wsId", wsId)).take(4000)) await ctx.db.delete(r._id);
  for (const r of await ctx.db.query("inboxReminders").withIndex("by_ws", (q) => q.eq("wsId", wsId)).take(4000)) await ctx.db.delete(r._id);
  // Nightly backups (Business) and their files.
  for (const r of await ctx.db.query("backups").withIndex("by_ws_and_createdAt", (q) => q.eq("wsId", wsId)).take(200)) {
    if (await ctx.db.system.get("_storage", r.storageId)) await ctx.storage.delete(r.storageId);
    await ctx.db.delete(r._id);
  }
  for (const r of await ctx.db.query("taskVersions").withIndex("by_wsId_and_timeN", (q) => q.eq("wsId", wsId)).take(4000)) await ctx.db.delete(r._id);
  // Everyone's Keni AI chats in this workspace, and its audit log.
  await purgeAssistant(ctx, { wsId });
  await dropAuditLog(ctx, wsId);
  // Integration secrets (Slack, GitHub) and the AI usage ledger.
  for (const r of await ctx.db.query("integrations").withIndex("by_ws_and_kind", (q) => q.eq("wsId", wsId)).take(100)) await ctx.db.delete(r._id);
  for (const r of await ctx.db.query("aiUsage").withIndex("by_ws_and_month", (q) => q.eq("wsId", wsId)).take(8000)) await ctx.db.delete(r._id);
  const members = await ctx.db.query("members").withIndex("by_ws", (q) => q.eq("wsId", wsId)).take(2000);
  for (const m of members) {
    // API and device tokens scoped to this workspace stop working with it.
    for (const t of await ctx.db.query("apiTokens").withIndex("by_user", (q) => q.eq("userId", m.userId)).take(200)) {
      if (t.wsId !== wsId) continue;
      for (const d of await ctx.db.query("apnsDevices").withIndex("by_api_token", (q) => q.eq("apiTokenId", t._id)).take(20)) await ctx.db.delete(d._id);
      await ctx.db.delete(t._id);
    }
    await ctx.db.delete(m._id);
  }
}

/* ───────── entry points ───────── */

export type Op = { c: string; id: string; op: "put" | "del"; f?: Record<string, unknown> };

/** Applies a batch of ops as `me`, then runs automations and queues outgoing events. */
export async function applyOps(ctx: MutationCtx, me: Viewer, ops: Op[], opts: { source?: string } = {}) {
  if (ops.length > 2000) throw new ConvexError("Too many changes in one save.");
  const run: Run = { me, events: [], touchedSeries: new Set(), ai: new Map() };
  const source = opts.source ?? "app";
  for (const o of ops) {
    switch (o.c) {
      case "workspaces": await applyWorkspace(ctx, me, o, source); break;
      case "members": await applyMember(ctx, me, o, source); break;
      case "users": await applyUser(ctx, me, o); break;
      case "boards": await applyBoard(ctx, me, o, source, run.events); break;
      case "lists": await applyList(ctx, me, o); break;
      case "series": await applySeries(ctx, me, o, run.touchedSeries); break;
      case "tasks": await applyTask(ctx, me, o, run.events, run.ai, source); break;
      case "comments": await applyComment(ctx, me, o, run.events, run.ai); break;
      case "activity": await applyActivity(ctx, me, o); break;
      case "notifications": await applyNotification(ctx, me, o); break;
      case "invitations": await applyInvitation(ctx, me, o, source); break;
      case "categories": await applyCategory(ctx, me, o); break;
      case "stars": await applyStar(ctx, me, o); break;
      case "votes": await applyVote(ctx, me, o); break;
      case "placements": await applyPlacement(ctx, me, o, run.events); break;
    }
  }
  // Rules on the other boards a task shows on hear when it's completed there too.
  for (const e of [...run.events]) {
    if (e.quiet || (e.type !== "task.completed" && e.type !== "checklist.completed")) continue;
    for (const p of await placementsOfTask(ctx, e.taskId)) {
      if (p.boardId !== e.boardId) run.events.push({ ...e, boardId: p.boardId, quiet: true, data: { ...(e.data ?? {}), placement: p.cid } });
    }
  }
  // A new or edited schedule produces its upcoming occurrences right away.
  let generated = 0;
  for (const cid of run.touchedSeries) generated += await materializeSeries(ctx, cid);
  if (run.events.length) {
    await runAutomations(ctx, run.events);
    const loud = run.events.filter((e) => !e.quiet);
    if (loud.length) await dispatchEvents(ctx, loud, opts.source);
  }
  return { generated, events: run.events };
}

/** An acting user for server-side callers (MCP, API tokens, Slack, GitHub). Membership is still checked per op. */
export async function actorFor(ctx: MutationCtx, userId: Id<"users">): Promise<Viewer> {
  const user = await ctx.db.get(userId);
  if (!user || user.deleted) throw new ConvexError("That account no longer exists.");
  if (user.suspendedAt) throw new ConvexError("This account is suspended.");
  return { userId, sessionId: null, user, mfaLocked: false };
}
