import { ConvexError, v } from "convex/values";
import { httpAction, internalMutation, internalQuery, mutation, query } from "./_generated/server";
import type { ActionCtx } from "./_generated/server";
import { components, internal } from "./_generated/api";
import type { Id } from "./_generated/dataModel";
import { requireRole, requireViewer } from "./lib/viewer";
import { randomToken, sha256Hex } from "./lib/random";
import { limits } from "./lib/limits";
import { audit } from "./lib/audit";
import { briefingFacts } from "./mobile";
import { revokeWithDevices } from "./devices";
import { BOARD_TEMPLATES } from "../src/shared/core";

/*
 * Public REST API v1 with personal access tokens.
 *
 * Tokens: "tk_…", shown once, stored as SHA-256, scoped to one workspace and to read or write,
 * revocable, rate-limited per token. Requests: `Authorization: Bearer tk_…`.
 *
 *   GET    /api/v1/me
 *   GET    /api/v1/boards
 *   GET    /api/v1/boards/:board/summary
 *   GET    /api/v1/tasks?mine=1&due=today|week|overdue&board=…&q=search
 *   GET    /api/v1/tasks/:task               (:task is a key like TSK-12 or an id)
 *   POST   /api/v1/tasks                     { board, list?, title, description?, assignees?, due_date?, due_time?, priority?, labels? }
 *   PATCH  /api/v1/tasks/:task               { title?, description?, assignees?, due_date?, due_time?, priority?, labels?, done?, list?, board? }
 *   POST   /api/v1/tasks/:task/comments      { body }
 *   POST   /api/v1/devices/push              { platform, token, environment, bundleId }   (iOS/Mac apps)
 *   POST   /api/v1/devices/push/remove       { token }
 *   POST   /api/v1/token/revoke              revokes the calling token
 *   GET    /api/v1/home                      the apps' Home: my overdue/today/upcoming, boards, unread
 *   GET    /api/v1/home/mine?today=YYYY-MM-DD&offset=min  Home's cards about my own work (week, new, waiting, done, time, boards, following)
 *   GET    /api/v1/boards/:board             lists, labels, people who can see it, counts
 *   GET    /api/v1/people
 *   GET    /api/v1/notifications             the Inbox: updates (read/archived/bookmarked, comment, task) and my reminders;
 *                                             ?page_size=&before= pages it (`next` is the cursor for the next page)
 *   POST   /api/v1/notifications/read        { ids?, all?, read? }
 *   POST   /api/v1/notifications/archive     { ids?, all?, archived? }  archive (also marks read) or move back
 *   POST   /api/v1/notifications/bookmark    { ids, bookmarked? }
 *   POST   /api/v1/inbox/reminders           { task, at }  Remind me (ms); one per task, replaces the last
 *   DELETE /api/v1/inbox/reminders/:id       cancel a reminder
 *   POST   /api/v1/comments/:comment/like    { liked? }  thumbs-up a comment (toggles without "liked")
 *   GET    /api/v1/tasks/:task/detail        everything a task screen shows
 *   GET    /api/v1/boards/:board?tasks=1     …with every task on the board (the apps' board views)
 *   POST   /api/v1/tasks/:task/move          { list, index? }  move to a position in a list
 *   POST   /api/v1/tasks/:task/checklist-items { text, checklist? }  add a checklist item
 *   POST   /api/v1/boards/:board/lists       { name }          add a list
 *   PATCH  /api/v1/lists/:list               { name }          rename a list
 *   POST   /api/v1/tasks/:task/checklist     { item, done? , text?, remove? }  tick, rename or delete an item
 *   GET    /api/v1/team?days=30|90|182|365&boards=a,b   the Team screen (owners and admins; members: own record)
 *   POST   /api/v1/team/briefing             { days?, boards? }  Keni AI's briefing from those numbers
 *   POST   /api/v1/tasks/:task/nudge         notify whoever has the task
 *   GET    /api/v1/team/people/:user/notes   your 1:1 notes about someone; POST { body } adds one
 *   PATCH  /api/v1/team/notes/:note          { body }          DELETE removes it
 *   GET    /api/v1/board-templates           the built-in templates
 *   POST   /api/v1/boards                    { template, name, description?, visibility?, reference? }  a board from a template
 *   GET    /api/v1/boards?reference=…        the boards made with that reference
 *   GET    /api/v1/time-entries?since=&cursor=&limit=   time logged on the boards I can see (not for guests)
 *   GET    /api/v1/approvals?cursor=         tasks waiting for a client's approval (not for guests)
 *   POST   /api/v1/tasks/:task/approval      { message? }      ask for client approval; DELETE withdraws it
 *   POST   /api/v1/tasks/:task/approval/answer { approval, answer, name?, comment? }  the client's answer, kept as a comment
 *   GET    /api/v1/webhooks                  the webhooks this token added, and the events there are
 *   POST   /api/v1/webhooks                  { url, events }   adds one; the signing secret is in the answer, once
 *   DELETE /api/v1/webhooks/:id              removes one this token added
 *
 * docs/API.md describes the ones made for other services. Those can also connect with "Connect, Allow"
 * (convex/connectApps.ts): their access token (mcp_at_…) works here like a tk_ token.
 * Every call runs through convex/agent.ts — the same permission checks as the web app.
 */

/* ───────── token management (Settings → API & agents → REST API) ───────── */

export const listTokens = query({
  args: {},
  handler: async (ctx) => {
    const me = await requireViewer(ctx);
    const rows = await ctx.db.query("apiTokens").withIndex("by_user", (q) => q.eq("userId", me.userId)).order("desc").take(500);
    return rows
      .filter((r) => !r.revokedAt)
      .map((r) => ({ id: r._id, name: r.name, wsId: r.wsId, scope: r.scope, prefix: r.prefix, createdAt: r.createdAt, lastUsedAt: r.lastUsedAt ?? null, device: !!r.deviceId }));
  },
});

export const createToken = mutation({
  args: { wsId: v.string(), name: v.string(), scope: v.union(v.literal("read"), v.literal("write")) },
  handler: async (ctx, { wsId, name, scope }) => {
    const me = await requireViewer(ctx);
    await requireRole(ctx, wsId, me.userId);
    const mine = await ctx.db.query("apiTokens").withIndex("by_user", (q) => q.eq("userId", me.userId)).order("desc").take(500);
    if (mine.filter((t) => !t.revokedAt && !t.deviceId).length >= 25) throw new ConvexError("You can have up to 25 API tokens. Revoke one first.");
    const token = "tk_" + randomToken() + randomToken().slice(0, 8);
    await ctx.db.insert("apiTokens", {
      userId: me.userId, wsId, name: name.trim().slice(0, 80) || "API token", hash: await sha256Hex(token),
      prefix: token.slice(0, 9), scope, createdAt: Date.now(),
    });
    await audit(ctx, { wsId, actorId: me.userId, action: "api_token.created", targetName: name.trim().slice(0, 80) || "API token", meta: { scope } });
    return { token };
  },
});

export const revokeToken = mutation({
  args: { id: v.id("apiTokens") },
  handler: async (ctx, { id }) => {
    const me = await requireViewer(ctx);
    const row = await ctx.db.get(id);
    if (!row || row.userId !== me.userId) return null;
    if (!row.revokedAt && !row.deviceId) await audit(ctx, { wsId: row.wsId, actorId: me.userId, action: "api_token.revoked", targetName: row.name });
    // A linked device also loses its app session and push registration, not only the token.
    if (!row.revokedAt) await revokeWithDevices(ctx, id, Date.now());
    return null;
  },
});

/*
 * Checking a token is a read: requests that arrive together (the native apps send several at
 * once) never conflict over the token row. "Last used" is written separately, at most once a
 * minute and after the response, by touchToken.
 */
export const authenticate = internalQuery({
  args: { hash: v.string() },
  handler: async (ctx, { hash }) => {
    const row = await ctx.db.query("apiTokens").withIndex("by_hash", (q) => q.eq("hash", hash)).unique();
    if (!row || row.revokedAt) return null;
    const user = await ctx.db.get(row.userId);
    if (!user || user.deleted || user.suspendedAt) return null;
    const member = await ctx.db.query("members").withIndex("by_ws_and_user", (q) => q.eq("wsId", row.wsId).eq("userId", row.userId)).unique();
    if (!member) return null;
    return { tokenId: row._id as string, userId: row.userId, wsId: row.wsId, scope: row.scope, lastUsedAt: row.lastUsedAt ?? null };
  },
});

const TOUCH_EVERY_MS = 60_000;

export const touchToken = internalMutation({
  args: { tokenId: v.id("apiTokens") },
  handler: async (ctx, { tokenId }) => {
    const row = await ctx.db.get(tokenId);
    if (!row || row.revokedAt) return null;
    const now = Date.now();
    if (!row.lastUsedAt || now - row.lastUsedAt > TOUCH_EVERY_MS) await ctx.db.patch(row._id, { lastUsedAt: now });
    return null;
  },
});

export const me = internalQuery({
  args: { userId: v.id("users"), wsId: v.string() },
  handler: async (ctx, { userId, wsId }) => {
    const u = await ctx.db.get(userId);
    const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", wsId)).unique();
    return { id: userId, name: u?.name ?? "", email: u?.email ?? "", workspace: ws ? { id: ws.cid, name: ws.name } : null };
  },
});

/* ───────── HTTP ───────── */

const json = (body: unknown, status = 200, extra: Record<string, string> = {}) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json", "Cache-Control": "no-store", ...extra } });
const fail = (status: number, message: string, extra?: Record<string, string>) => json({ error: { message } }, status, extra);

/** `app` is set for a connected app; its tokenId is the connection's id, not an apiTokens row. */
type Auth = { tokenId: string; userId: Id<"users">; wsId: string; scope: "read" | "write"; app?: true };

async function auth(ctx: ActionCtx, req: Request): Promise<Auth | Response> {
  const header = req.headers.get("authorization") || "";
  const connected = /^Bearer\s+(mcp_at_[A-Za-z0-9_-]+)$/.exec(header.trim());
  if (connected) {
    const who = await ctx.runQuery(internal.connectApps.authenticate, { hash: await sha256Hex(connected[1]), now: Date.now() });
    if (!who) return fail(401, "That access is invalid, has expired or was removed.", { "WWW-Authenticate": 'Bearer error="invalid_token"' });
    const { grantId, stale, ...rest } = who;
    if (stale) await ctx.runMutation(components.mcp.tokens.touch, { grantId });
    return { tokenId: grantId, ...rest, app: true };
  }
  const m = /^Bearer\s+(tk_[A-Za-z0-9_-]+)$/.exec(header.trim());
  if (!m) return fail(401, "Send a personal access token: Authorization: Bearer tk_…", { "WWW-Authenticate": "Bearer" });
  const who = await ctx.runQuery(internal.rest.authenticate, { hash: await sha256Hex(m[1]) });
  if (!who) return fail(401, "That token is invalid or was revoked.", { "WWW-Authenticate": "Bearer" });
  const { lastUsedAt, ...rest } = who;
  if (!lastUsedAt || Date.now() - lastUsedAt > TOUCH_EVERY_MS) await ctx.scheduler.runAfter(0, internal.rest.touchToken, { tokenId: who.tokenId as Id<"apiTokens"> });
  return rest as Auth;
}

async function body(req: Request): Promise<Record<string, unknown>> {
  try {
    const b = await req.json();
    if (b && typeof b === "object" && !Array.isArray(b)) return b as Record<string, unknown>;
  } catch {
    /* fall through */
  }
  throw new ConvexError("Send a JSON object body.");
}

const str = (x: unknown) => (typeof x === "string" ? x : undefined);
const strs = (x: unknown) => (Array.isArray(x) ? x.filter((s): s is string => typeof s === "string") : undefined);
const nstr = (x: unknown) => (x === null ? null : typeof x === "string" ? x : undefined);

export const handle = httpAction(async (ctx, req) => {
  const url = new URL(req.url);
  const parts = url.pathname.replace(/^\/api\/v1\/?/, "").split("/").filter(Boolean).map(decodeURIComponent);
  const who = await auth(ctx, req);
  if (who instanceof Response) return who;
  const write = req.method !== "GET";
  if (write && who.scope !== "write") return fail(403, "This token is read-only.");
  const rl = await limits.limit(ctx, write ? "apiWrite" : "apiRead", { key: who.tokenId });
  if (!rl.ok) return fail(429, "Too many requests.", { "Retry-After": String(Math.ceil((rl.retryAfter ?? 1000) / 1000)) });
  const base = { userId: who.userId, tokenWs: who.wsId };
  try {
    const [a, b, c] = parts;
    if (who.app) {
      if (req.method === "POST" && a === "token" && b === "revoke" && !c) {
        await ctx.runMutation(components.mcp.grants.revoke, { userId: who.userId, grantId: who.tokenId });
        return json({ ok: true });
      }
      // Push registrations belong to our own apps, and 1:1 notes only to the person who wrote them.
      if (a === "devices" || (a === "team" && (b === "notes" || parts[3] === "notes"))) return fail(403, "Connected apps can't use this.");
    }
    if (req.method === "GET" && a === "me" && !b) return json(await ctx.runQuery(internal.rest.me, { userId: who.userId, wsId: who.wsId }));
    // The native apps (convex/devices.ts). provider: "apns" or "fcm"; unsent, Android means FCM and anything else APNs.
    if (req.method === "POST" && a === "devices" && b === "push" && !c) {
      const x = await body(req);
      await ctx.runMutation(internal.devices.registerPush, {
        tokenId: who.tokenId, token: str(x.token) ?? "", environment: str(x.environment) ?? "sandbox", bundleId: str(x.bundleId) ?? "",
        platform: str(x.platform) ?? "ios", provider: str(x.provider) ?? (str(x.platform) === "android" ? "fcm" : "apns"),
      });
      return json({ ok: true });
    }
    if (req.method === "POST" && a === "devices" && b === "push" && c === "remove") {
      await ctx.runMutation(internal.devices.removePush, { tokenId: who.tokenId, token: str((await body(req)).token) ?? "" });
      return json({ ok: true });
    }
    if (req.method === "POST" && a === "token" && b === "revoke" && !c) {
      await ctx.runMutation(internal.devices.revokeSelf, { tokenId: who.tokenId });
      return json({ ok: true });
    }
    // Screens of the iOS/Mac apps (convex/mobile.ts).
    const app = { userId: who.userId, tokenWs: who.wsId };
    if (req.method === "GET" && a === "home" && !b) return json(await ctx.runQuery(internal.mobile.home, { ...app, now: Date.now() }));
    if (req.method === "GET" && a === "home" && b === "mine" && !c) {
      const today = url.searchParams.get("today") ?? "";
      return json(await ctx.runQuery(internal.mobile.myHome, {
        ...app, now: Date.now(), today: /^\d{4}-\d\d-\d\d$/.test(today) ? today : new Date().toISOString().slice(0, 10), offset: Number(url.searchParams.get("offset")) || 0,
      }));
    }
    if (req.method === "GET" && a === "people" && !b) return json(await ctx.runQuery(internal.mobile.people, app));
    if (req.method === "GET" && a === "notifications" && !b) {
      // ?page_size=&before= pages the Inbox (newer apps); ?limit= alone is the older apps' one-shot list.
      const num = (k: string) => { const n = Number(url.searchParams.get(k)); return url.searchParams.has(k) && Number.isFinite(n) && n > 0 ? n : undefined; };
      return json(await ctx.runQuery(internal.mobile.notifications, { ...app, limit: num("limit"), pageSize: num("page_size"), before: num("before") }));
    }
    if (req.method === "POST" && a === "notifications" && (b === "read" || b === "archive" || b === "bookmark") && !c) {
      const p = await body(req);
      const field = b === "read" ? "read" : b === "archive" ? "archived" : "bookmarked";
      const value = typeof p[field] === "boolean" ? (p[field] as boolean) : true;
      return json(await ctx.runMutation(internal.mobile.setInboxFlag, { ...app, ids: strs(p.ids), all: b !== "bookmark" && p.all === true, field, value }));
    }
    if (a === "inbox" && b === "reminders") {
      if (req.method === "POST" && !c) {
        const p = await body(req);
        return json(await ctx.runMutation(internal.mobile.setReminder, { ...app, task: str(p.task) ?? "", at: typeof p.at === "number" ? p.at : NaN }), 201);
      }
      if (req.method === "DELETE" && c && !parts[3]) return json(await ctx.runMutation(internal.mobile.clearReminder, { ...app, id: c }));
    }
    if (req.method === "POST" && a === "comments" && b && c === "like") {
      const p = await body(req);
      return json(await ctx.runMutation(internal.mobile.likeComment, { ...app, comment: b, liked: typeof p.liked === "boolean" ? p.liked : undefined }));
    }
    if (req.method === "GET" && a === "boards" && b && !c) {
      return json(await ctx.runQuery(internal.mobile.boardDetail, { ...app, board: b, now: Date.now(), includeTasks: url.searchParams.get("tasks") === "1" }));
    }
    if (req.method === "POST" && a === "tasks" && b && c === "checklist-items") {
      const p = await body(req);
      return json(await ctx.runMutation(internal.mobile.addChecklistItem, { ...app, task: b, checklist: str(p.checklist), text: str(p.text) ?? "" }), 201);
    }
    if (req.method === "POST" && a === "tasks" && b && c === "move") {
      const p = await body(req);
      return json(await ctx.runMutation(internal.mobile.moveTask, { ...app, task: b, list: str(p.list) ?? "", index: typeof p.index === "number" ? p.index : undefined }));
    }
    if (req.method === "POST" && a === "boards" && b && c === "lists") {
      return json(await ctx.runMutation(internal.mobile.addList, { ...app, board: b, name: str((await body(req)).name) ?? "" }), 201);
    }
    if (req.method === "PATCH" && a === "lists" && b && !c) {
      return json(await ctx.runMutation(internal.mobile.renameList, { ...app, list: b, name: str((await body(req)).name) ?? "" }));
    }
    if (req.method === "GET" && a === "tasks" && b && c === "detail") return json(await ctx.runQuery(internal.mobile.taskDetail, { ...app, task: b }));
    if (req.method === "POST" && a === "tasks" && b && c === "checklist") {
      const p = await body(req);
      return json(await ctx.runMutation(internal.mobile.setChecklistItem, {
        ...app, task: b, item: str(p.item) ?? "",
        done: typeof p.done === "boolean" ? p.done : undefined, text: str(p.text), remove: p.remove === true ? true : undefined,
      }));
    }
    // The Team screen (convex/mobile.ts → team) and its 1:1 notes (only their writer can read them).
    const teamPick = (days: unknown, boards: unknown) => ({
      days: ([30, 90, 182, 365].includes(Number(days)) ? Number(days) : 30) as 30 | 90 | 182 | 365,
      boards: (typeof boards === "string" ? boards.split(",") : strs(boards) ?? []).map((x) => x.trim()).filter(Boolean),
      // Hourly, like the web page's subscription, so a refresh within the hour reads the same numbers.
      now: Math.floor(Date.now() / 3600e3) * 3600e3,
    });
    if (req.method === "GET" && a === "team" && !b) {
      const p = teamPick(url.searchParams.get("days"), url.searchParams.get("boards"));
      return json(await ctx.runQuery(internal.mobile.team, { ...app, ...p, boards: p.boards.length ? p.boards : null }));
    }
    if (req.method === "POST" && a === "team" && b === "briefing" && !c) {
      const x = await body(req);
      const p = teamPick(x.days, x.boards);
      const screen = await ctx.runQuery(internal.mobile.team, { ...app, ...p, boards: p.boards.length ? p.boards : null });
      if (!screen.manager) return fail(403, "Only owners and admins can get a team briefing.");
      return json(await ctx.runAction(internal.ai.teamBriefingFor, { userId: who.userId, wsId: who.wsId, ...briefingFacts(screen) }));
    }
    if (req.method === "POST" && a === "tasks" && b && c === "nudge") return json(await ctx.runMutation(internal.mobile.nudge, { ...app, task: b }));
    if (a === "team" && b === "people" && c && parts[3] === "notes" && !parts[4]) {
      if (req.method === "GET") return json(await ctx.runQuery(internal.mobile.teamNotes, { ...app, subject: c }));
      if (req.method === "POST") return json(await ctx.runMutation(internal.mobile.addTeamNote, { ...app, subject: c, body: str((await body(req)).body) ?? "" }), 201);
    }
    if (a === "team" && b === "notes" && c && !parts[3]) {
      if (req.method === "PATCH") return json(await ctx.runMutation(internal.mobile.updateTeamNote, { ...app, note: c, body: str((await body(req)).body) ?? "" }));
      if (req.method === "DELETE") return json(await ctx.runMutation(internal.mobile.removeTeamNote, { ...app, note: c }));
    }
    if (req.method === "GET" && a === "boards" && !b) return json(await ctx.runQuery(internal.agent.listBoards, { ...base, reference: url.searchParams.get("reference") ?? undefined }));
    if (req.method === "POST" && a === "boards" && !b) {
      const p = await body(req);
      return json(await ctx.runMutation(internal.agent.createBoard, {
        ...base, source: "api", template: str(p.template) ?? "", name: str(p.name) ?? "", description: str(p.description), visibility: str(p.visibility),
        // A client's id elsewhere may well be a number.
        reference: typeof p.reference === "number" ? String(p.reference) : str(p.reference),
        clientKey: str(p.client_key) ?? req.headers.get("idempotency-key") ?? undefined,
      }), 201);
    }
    if (req.method === "GET" && a === "board-templates" && !b) {
      return json({ templates: BOARD_TEMPLATES.map((t) => ({ id: t.id, name: t.name, description: t.description, lists: t.lists, labels: t.labels.map(([n]) => n), tasks: t.tasks.map(([, title]) => title) })) });
    }
    if (req.method === "GET" && a === "boards" && b && c === "summary") return json(await ctx.runQuery(internal.agent.getBoardSummary, { ...base, board: b, now: Date.now() }));
    if (a === "tasks" && !b) {
      if (req.method === "GET") {
        const q = url.searchParams.get("q");
        if (q) return json(await ctx.runQuery(internal.agent.search, { ...base, query: q, limit: Number(url.searchParams.get("limit")) || 25 }));
        const due = url.searchParams.get("due") ?? undefined;
        return json(await ctx.runQuery(internal.agent.listMyTasks, {
          ...base, due, board: url.searchParams.get("board") ?? undefined, includeDone: url.searchParams.get("include_done") === "1", now: Date.now(),
        }));
      }
      if (req.method === "POST") {
        const p = await body(req);
        const created = await ctx.runMutation(internal.agent.createTask, {
          ...base, source: "api", board: str(p.board) ?? "", list: str(p.list), title: str(p.title) ?? "",
          description: str(p.description), assignees: strs(p.assignees), due_date: nstr(p.due_date), due_time: nstr(p.due_time),
          start_date: nstr(p.start_date), priority: str(p.priority), labels: strs(p.labels),
          // Retry-safe creates: the same key (body client_key or an Idempotency-Key header) returns the same task.
          clientKey: str(p.client_key) ?? req.headers.get("idempotency-key") ?? undefined,
        });
        return json(created, 201);
      }
    }
    if (a === "tasks" && b && !c) {
      if (req.method === "GET") return json(await ctx.runQuery(internal.agent.getTask, { ...base, task: b }));
      if (req.method === "PATCH") {
        const p = await body(req);
        let out: unknown = null;
        const fields = ["title", "description", "assignees", "due_date", "due_time", "start_date", "priority", "labels"];
        if (fields.some((k) => k in p)) {
          out = await ctx.runMutation(internal.agent.updateTask, {
            ...base, source: "api", task: b, title: str(p.title), description: str(p.description), assignees: strs(p.assignees),
            due_date: "due_date" in p ? nstr(p.due_date) : undefined, due_time: "due_time" in p ? nstr(p.due_time) : undefined,
            start_date: "start_date" in p ? nstr(p.start_date) : undefined,
            priority: str(p.priority), labels: strs(p.labels),
          });
        }
        if (str(p.list)) out = await ctx.runMutation(internal.agent.moveTask, { ...base, source: "api", task: b, list: str(p.list)!, board: str(p.board) });
        if (typeof p.done === "boolean") out = await ctx.runMutation(internal.agent.completeTask, { ...base, source: "api", task: b, done: p.done });
        if (out === null) return fail(400, "Nothing to change.");
        return json(out);
      }
    }
    if (a === "tasks" && b && c === "comments" && req.method === "POST") {
      const p = await body(req);
      return json(await ctx.runMutation(internal.agent.addComment, { ...base, source: "api", task: b, body: str(p.body) ?? "" }), 201);
    }
    if (req.method === "GET" && a === "time-entries" && !b) {
      const whole = (k: string) => {
        const raw = url.searchParams.get(k);
        if (raw === null) return undefined;
        if (!/^\d{1,15}$/.test(raw)) throw new ConvexError(`"${k}" is a whole number.`);
        return Number(raw);
      };
      return json(await ctx.runQuery(internal.timeEntries.list, { ...app, cursor: url.searchParams.get("cursor") || null, limit: whole("limit") ?? 100, since: whole("since") }));
    }
    if (req.method === "GET" && a === "approvals" && !b) return json(await ctx.runQuery(internal.approvals.list, { ...app, cursor: url.searchParams.get("cursor") || null }));
    if (a === "tasks" && b && c === "approval") {
      const d = parts[3];
      if (req.method === "DELETE" && !d) return json(await ctx.runMutation(internal.approvals.withdraw, { ...app, task: b }));
      if (req.method === "POST" && !d) return json(await ctx.runMutation(internal.approvals.request, { ...app, task: b, message: str((await body(req)).message) ?? "" }), 201);
      if (req.method === "POST" && d === "answer" && !parts[4]) {
        const p = await body(req);
        return json(await ctx.runMutation(internal.approvals.answer, { ...app, task: b, approval: str(p.approval) ?? "", answer: str(p.answer) ?? "", name: str(p.name) ?? "", comment: str(p.comment) ?? "" }));
      }
    }
    if (a === "webhooks") {
      const key = who.app ? { grantId: who.tokenId, userId: who.userId, wsId: who.wsId } : { tokenId: who.tokenId as Id<"apiTokens"> };
      if (req.method === "GET" && !b) return json(await ctx.runQuery(internal.webhooks.keyList, { key }));
      if (req.method === "POST" && !b) {
        const p = await body(req);
        return json(await ctx.runMutation(internal.webhooks.keyCreate, { key, url: str(p.url) ?? "", events: strs(p.events) ?? [] }), 201);
      }
      if (req.method === "DELETE" && b && !c) return json(await ctx.runMutation(internal.webhooks.keyRemove, { key, id: b }));
    }
    return fail(404, "No such endpoint. See /api/v1 in the Taskeni docs (Settings → API & agents → REST API).");
  } catch (e) {
    const told = e instanceof ConvexError ? (e.data as { status?: number; message?: string } | string) : null;
    if (told && typeof told === "object" && told.status && told.message) return fail(told.status, told.message);
    const msg = e instanceof ConvexError ? (typeof e.data === "string" ? e.data : "Request failed.") : "Something went wrong.";
    if (!(e instanceof ConvexError)) console.error(e);
    return fail(e instanceof ConvexError ? (/^No (task|board|one)/.test(msg) ? 404 : 400) : 500, msg);
  }
});
