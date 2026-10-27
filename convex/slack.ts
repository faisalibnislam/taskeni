import { ConvexError, v } from "convex/values";
import { env, httpAction, internalAction, internalMutation, internalQuery, mutation, query } from "./_generated/server";
import { internal } from "./_generated/api";
import type { Id } from "./_generated/dataModel";
import { requireRole, requireViewer } from "./lib/viewer";
import { randomToken } from "./lib/random";
import { appUrl } from "./lib/email";
import { actorFor, applyOps } from "./lib/service";
import { SLACK_EVENTS } from "./lib/outbox";
import { audit } from "./lib/audit";
import { convexSiteUrl, publicSiteUrl } from "./lib/site";
import { canSeeBoardWith, fmtShort, uid, type Role } from "../src/shared/core";

/*
 * Slack app: one workspace connection per Taskeni workspace.
 *   - "Add to Slack" (OAuth v2) picks a channel; selected board events are posted there.
 *   - Task links pasted in that Slack workspace unfurl (title, status, assignee, due) —
 *     only for tasks in the connected Taskeni workspace, on boards everyone there can see.
 *   - Message shortcut "Create task in Taskeni" files the message as a task, acting as the
 *     Taskeni user with the same email as the Slack user.
 * Every request from Slack is checked against SLACK_SIGNING_SECRET (v0 HMAC, 5-minute window).
 */

const SCOPES = ["incoming-webhook", "chat:write", "links:read", "links:write", "users:read", "users:read.email", "commands"].join(",");
// Slack's OAuth redirect stays on the deployment's own host: it must match the Slack app's settings.
const siteUrl = convexSiteUrl;

type SlackSecret = { botToken: string; webhookUrl: string };
type SlackConfig = { teamId: string; teamName: string; channelId: string; channelName: string; events: string[]; boardIds: string[]; defaultBoardId: string | null };

/* ───────── settings ───────── */

export const status = query({
  args: { wsId: v.string() },
  handler: async (ctx, { wsId }) => {
    const me = await requireViewer(ctx);
    await requireRole(ctx, wsId, me.userId);
    const row = await ctx.db.query("integrations").withIndex("by_ws_and_kind", (q) => q.eq("wsId", wsId).eq("kind", "slack")).first();
    const gh = await ctx.db.query("integrations").withIndex("by_ws_and_kind", (q) => q.eq("wsId", wsId).eq("kind", "github")).first();
    return {
      slackAvailable: !!(env.SLACK_CLIENT_ID && env.SLACK_CLIENT_SECRET && env.SLACK_SIGNING_SECRET),
      slack: row ? { ...(row.config as SlackConfig), connectedAt: row.createdAt } : null,
      slackEvents: SLACK_EVENTS,
      github: gh ? { connectedAt: gh.createdAt, autoComplete: !!(gh.config as { autoComplete?: boolean }).autoComplete, webhookUrl: `${publicSiteUrl()}/github/webhook?ws=${encodeURIComponent(wsId)}` } : null,
      siteUrl: publicSiteUrl(),
    };
  },
});

/** `app: true` from the iPhone/iPad app: Slack's callback then ends on `taskeni://integration-done`
 * (the system sign-in sheet closes on it) instead of the web app's settings page. */
export const startInstall = mutation({
  args: { wsId: v.string(), app: v.optional(v.boolean()) },
  handler: async (ctx, { wsId, app }) => {
    const me = await requireViewer(ctx);
    await requireRole(ctx, wsId, me.userId, ["owner", "admin"]);
    if (!env.SLACK_CLIENT_ID) throw new ConvexError("The Slack app isn't configured on this server yet.");
    const state = randomToken();
    await ctx.db.insert("oauthStates", { state, kind: app ? "slack-app" : "slack", wsId, userId: me.userId, expiresAt: Date.now() + 10 * 60e3 });
    const params = new URLSearchParams({ client_id: env.SLACK_CLIENT_ID, scope: SCOPES, redirect_uri: `${siteUrl()}/slack/oauth`, state });
    return { url: `https://slack.com/oauth/v2/authorize?${params}` };
  },
});

export const configure = mutation({
  args: { wsId: v.string(), events: v.array(v.string()), boardIds: v.array(v.string()), defaultBoardId: v.union(v.string(), v.null()) },
  handler: async (ctx, { wsId, events, boardIds, defaultBoardId }) => {
    const me = await requireViewer(ctx);
    await requireRole(ctx, wsId, me.userId, ["owner", "admin"]);
    const row = await ctx.db.query("integrations").withIndex("by_ws_and_kind", (q) => q.eq("wsId", wsId).eq("kind", "slack")).first();
    if (!row) throw new ConvexError("Slack isn't connected.");
    const cfg = row.config as SlackConfig;
    await ctx.db.patch(row._id, {
      config: { ...cfg, events: events.filter((e) => (SLACK_EVENTS as readonly string[]).includes(e)), boardIds, defaultBoardId },
    });
    await audit(ctx, { wsId, actorId: me.userId, action: "slack.updated" });
    return null;
  },
});

export const disconnect = mutation({
  args: { wsId: v.string() },
  handler: async (ctx, { wsId }) => {
    const me = await requireViewer(ctx);
    await requireRole(ctx, wsId, me.userId, ["owner", "admin"]);
    const rows = await ctx.db.query("integrations").withIndex("by_ws_and_kind", (q) => q.eq("wsId", wsId).eq("kind", "slack")).take(5);
    for (const r of rows) await ctx.db.delete(r._id);
    if (rows.length) await audit(ctx, { wsId, actorId: me.userId, action: "slack.disconnected" });
    return null;
  },
});

/* ───────── OAuth callback ───────── */

export const consumeState = internalMutation({
  args: { state: v.string() },
  handler: async (ctx, { state }) => {
    const row = await ctx.db.query("oauthStates").withIndex("by_state", (q) => q.eq("state", state)).unique();
    if (!row || (row.kind !== "slack" && row.kind !== "slack-app")) return null;
    await ctx.db.delete(row._id);
    return { wsId: row.wsId, userId: row.userId, app: row.kind === "slack-app", expired: row.expiresAt < Date.now() };
  },
});

/** Where the round trip ends: the web app's settings page, or the app's fixed callback address. */
function slackResult(result: string, app: boolean) {
  const to = app ? `taskeni://integration-done?kind=slack&result=${result}` : appUrl(`/settings/integrations?slack=${result}`);
  return new Response(null, { status: 302, headers: { Location: to } });
}

export const saveInstall = internalMutation({
  args: { wsId: v.string(), userId: v.id("users"), secret: v.string(), config: v.any(), teamId: v.string() },
  handler: async (ctx, a) => {
    const old = await ctx.db.query("integrations").withIndex("by_ws_and_kind", (q) => q.eq("wsId", a.wsId).eq("kind", "slack")).take(5);
    for (const r of old) await ctx.db.delete(r._id);
    await ctx.db.insert("integrations", { wsId: a.wsId, kind: "slack", secret: a.secret, config: a.config, createdBy: a.userId, createdAt: Date.now(), externalId: a.teamId });
    const team = a.config && typeof a.config === "object" ? (a.config as { teamName?: unknown }).teamName : null;
    await audit(ctx, { wsId: a.wsId, actorId: a.userId, action: "slack.connected", targetName: typeof team === "string" ? team : null });
    return null;
  },
});

export const oauthCallback = httpAction(async (ctx, req) => {
  const url = new URL(req.url);
  const code = url.searchParams.get("code");
  const state = url.searchParams.get("state") || "";
  // The state row says where to send the person back (and is used up either way).
  const who = state ? await ctx.runMutation(internal.slack.consumeState, { state }) : null;
  const back = (q: string) => slackResult(q, !!who?.app);
  if (!code) return back("cancelled");
  if (!who || who.expired) return back("expired");
  const res = await fetch("https://slack.com/api/oauth.v2.access", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ code, client_id: env.SLACK_CLIENT_ID || "", client_secret: env.SLACK_CLIENT_SECRET || "", redirect_uri: `${siteUrl()}/slack/oauth` }),
  });
  const data = (await res.json()) as {
    ok: boolean; error?: string; access_token?: string; team?: { id: string; name: string };
    incoming_webhook?: { channel: string; channel_id: string; url: string };
  };
  if (!data.ok || !data.access_token || !data.team) return back("error");
  const secret: SlackSecret = { botToken: data.access_token, webhookUrl: data.incoming_webhook?.url || "" };
  const config: SlackConfig = {
    teamId: data.team.id, teamName: data.team.name,
    channelId: data.incoming_webhook?.channel_id || "", channelName: data.incoming_webhook?.channel || "",
    events: [...SLACK_EVENTS], boardIds: [], defaultBoardId: null,
  };
  await ctx.runMutation(internal.slack.saveInstall, { wsId: who.wsId, userId: who.userId, secret: JSON.stringify(secret), config, teamId: data.team.id });
  return back("connected");
});

/* ───────── posting ───────── */

export const secretFor = internalQuery({
  args: { integrationId: v.optional(v.id("integrations")), teamId: v.optional(v.string()) },
  handler: async (ctx, { integrationId, teamId }) => {
    const row = integrationId
      ? await ctx.db.get(integrationId)
      : teamId
        ? await ctx.db.query("integrations").withIndex("by_external", (q) => q.eq("externalId", teamId)).first()
        : null;
    if (!row || row.kind !== "slack") return null;
    return { wsId: row.wsId, secret: JSON.parse(row.secret) as SlackSecret, config: row.config as SlackConfig };
  },
});

export const post = internalAction({
  args: { integrationId: v.id("integrations"), text: v.string() },
  handler: async (ctx, { integrationId, text }) => {
    const s = await ctx.runQuery(internal.slack.secretFor, { integrationId });
    if (!s?.secret.webhookUrl) return null;
    const res = await fetch(s.secret.webhookUrl, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ text, unfurl_links: false }) });
    if (!res.ok) console.warn("slack post failed", res.status);
    return null;
  },
});

/* ───────── signed requests from Slack ───────── */

async function verifySlack(req: Request, body: string) {
  const secret = env.SLACK_SIGNING_SECRET;
  if (!secret) return false;
  const ts = req.headers.get("x-slack-request-timestamp") || "";
  const sig = req.headers.get("x-slack-signature") || "";
  if (!ts || Math.abs(Date.now() / 1000 - Number(ts)) > 300) return false;
  const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const mac = await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(`v0:${ts}:${body}`));
  const expected = "v0=" + Array.from(new Uint8Array(mac), (b) => b.toString(16).padStart(2, "0")).join("");
  if (expected.length !== sig.length) return false;
  let diff = 0;
  for (let i = 0; i < expected.length; i++) diff |= expected.charCodeAt(i) ^ sig.charCodeAt(i);
  return diff === 0;
}

const TASK_LINK = /\/b\/([\w-]+)\/t\/([\w-]+)/;

/** What an unfurl may show: only tasks in the connected workspace, on boards every member can see. */
export const unfurlData = internalQuery({
  args: { teamId: v.string(), urls: v.array(v.string()) },
  handler: async (ctx, { teamId, urls }) => {
    const integ = await ctx.db.query("integrations").withIndex("by_external", (q) => q.eq("externalId", teamId)).first();
    if (!integ) return null;
    const out: Record<string, unknown> = {};
    for (const u of urls.slice(0, 10)) {
      const m = TASK_LINK.exec(u);
      if (!m) continue;
      const task = await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", m[2])).unique();
      if (!task || task.deletedAt || task.wsId !== integ.wsId) continue;
      const board = await ctx.db.query("boards").withIndex("by_cid", (q) => q.eq("cid", task.boardId)).unique();
      if (!board || board.visibility === "private") continue;
      const list = await ctx.db.query("lists").withIndex("by_cid", (q) => q.eq("cid", task.listId)).unique();
      const people = [];
      for (const id of task.assigneeIds.slice(0, 4)) {
        const p = await ctx.db.get(id as Id<"users">);
        if (p) people.push(p.name || "Teammate");
      }
      const fields = [
        `*Status:* ${task.done ? "Done" : list?.name ?? "Open"}`,
        `*Assignee:* ${people.join(", ") || "Unassigned"}`,
        `*Due:* ${task.dueDate ? fmtShort(task.dueDate) + (task.dueTime ? " " + task.dueTime : "") : "No date"}`,
      ];
      out[u] = {
        blocks: [
          { type: "section", text: { type: "mrkdwn", text: `*<${u}|${task.key} ${task.title.replace(/[<>|]/g, "")}>*\n${board.name}` } },
          { type: "context", elements: [{ type: "mrkdwn", text: fields.join("   ") }] },
        ],
      };
    }
    return { unfurls: out };
  },
});

export const unfurl = internalAction({
  args: { teamId: v.string(), channel: v.string(), ts: v.string(), urls: v.array(v.string()) },
  handler: async (ctx, a) => {
    const s = await ctx.runQuery(internal.slack.secretFor, { teamId: a.teamId });
    const d = await ctx.runQuery(internal.slack.unfurlData, { teamId: a.teamId, urls: a.urls });
    if (!s || !d || !Object.keys(d.unfurls).length) return null;
    await fetch("https://slack.com/api/chat.unfurl", {
      method: "POST",
      headers: { Authorization: `Bearer ${s.secret.botToken}`, "Content-Type": "application/json; charset=utf-8" },
      body: JSON.stringify({ channel: a.channel, ts: a.ts, unfurls: d.unfurls }),
    });
    return null;
  },
});

export const events = httpAction(async (ctx, req) => {
  const body = await req.text();
  if (!(await verifySlack(req, body))) return new Response("invalid signature", { status: 401 });
  let payload: unknown;
  try { payload = JSON.parse(body); } catch { return new Response("bad request", { status: 400 }); }
  const p = payload as { type?: string; challenge?: string; team_id?: string; event?: { type?: string; channel?: string; message_ts?: string; links?: { url?: string }[] } };
  if (p.type === "url_verification" && typeof p.challenge === "string") return new Response(p.challenge, { headers: { "Content-Type": "text/plain" } });
  if (p.type === "event_callback" && p.event?.type === "link_shared" && p.team_id && p.event.channel && p.event.message_ts) {
    const urls = (p.event.links || []).map((l) => String(l.url || "")).filter((u) => TASK_LINK.test(u));
    if (urls.length) await ctx.scheduler.runAfter(0, internal.slack.unfurl, { teamId: p.team_id, channel: p.event.channel, ts: p.event.message_ts, urls });
  }
  return new Response("ok");
});

/* ───────── message shortcut: "Create task in Taskeni" ───────── */

export const createFromSlack = internalMutation({
  args: { teamId: v.string(), email: v.string(), text: v.string(), permalink: v.string() },
  handler: async (ctx, { teamId, email, text, permalink }) => {
    const integ = await ctx.db.query("integrations").withIndex("by_external", (q) => q.eq("externalId", teamId)).first();
    if (!integ) return { error: "This Slack workspace isn't connected to Taskeni." };
    const user = await ctx.db.query("users").withIndex("email", (q) => q.eq("email", email.toLowerCase())).first();
    if (!user) return { error: `No Taskeni account uses ${email}.` };
    const member = await ctx.db.query("members").withIndex("by_ws_and_user", (q) => q.eq("wsId", integ.wsId).eq("userId", user._id)).unique();
    if (!member) return { error: "You're not a member of the connected Taskeni workspace." };
    const cfg = integ.config as SlackConfig;
    const boards = await ctx.db.query("boards").withIndex("by_ws", (q) => q.eq("wsId", integ.wsId)).take(500);
    const visible = boards.filter((b) => !b.archived && canSeeBoardWith(b, member.role as Role, user._id));
    // No default board picked: this person's first starred board, else the first one.
    const firstStar = (await ctx.db.query("boardStars").withIndex("by_user_and_ws", (q) => q.eq("userId", user._id).eq("wsId", integ.wsId)).take(500))
      .filter((r) => visible.some((b) => b.cid === r.boardId))
      .sort((x, y) => x.order - y.order)[0];
    const board = visible.find((b) => b.cid === cfg.defaultBoardId) ?? visible.find((b) => b.cid === firstStar?.boardId) ?? visible[0];
    if (!board || !board.listOrder.length) return { error: "There's no board to add the task to. Pick one in Taskeni → Settings → Integrations." };
    const firstLine = text.split("\n").find((l) => l.trim()) ?? "Task from Slack";
    const title = firstLine.replace(/<[^>|]+\|([^>]+)>/g, "$1").replace(/[<>]/g, "").slice(0, 200);
    const taskId = uid("t");
    const me = await actorFor(ctx, user._id);
    await applyOps(ctx, me, [{
      c: "tasks", id: taskId, op: "put",
      f: { boardId: board.cid, listId: board.listOrder[0], order: 0, title, description: `${text}\n\n[From Slack](${permalink})`, followers: [user._id] },
    }, { c: "activity", id: uid("a"), op: "put", f: { taskId, text: "created this from Slack" } }], { source: "slack" });
    const task = await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", taskId)).unique();
    return { url: appUrl(`/b/${board.cid}/t/${taskId}`), key: task?.key ?? "", board: board.name, title };
  },
});

export const shortcut = internalAction({
  args: { teamId: v.string(), slackUserId: v.string(), text: v.string(), permalink: v.string(), responseUrl: v.string() },
  handler: async (ctx, a) => {
    const s = await ctx.runQuery(internal.slack.secretFor, { teamId: a.teamId });
    if (!s) return null;
    const info = (await (await fetch(`https://slack.com/api/users.info?user=${encodeURIComponent(a.slackUserId)}`, { headers: { Authorization: `Bearer ${s.secret.botToken}` } })).json()) as { ok: boolean; user?: { profile?: { email?: string } } };
    const email = info.user?.profile?.email;
    const result = email
      ? await ctx.runMutation(internal.slack.createFromSlack, { teamId: a.teamId, email, text: a.text, permalink: a.permalink })
      : { error: "Taskeni couldn't read your Slack email address." };
    const message = "error" in result && result.error
      ? `:warning: ${result.error}`
      : `:white_check_mark: Created <${(result as { url: string }).url}|${(result as { key: string }).key} ${(result as { title: string }).title}> on ${(result as { board: string }).board}.`;
    await fetch(a.responseUrl, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ response_type: "ephemeral", text: message }) });
    return null;
  },
});

export const interactivity = httpAction(async (ctx, req) => {
  const body = await req.text();
  if (!(await verifySlack(req, body))) return new Response("invalid signature", { status: 401 });
  const raw = new URLSearchParams(body).get("payload");
  if (!raw) return new Response("bad request", { status: 400 });
  const p = JSON.parse(raw) as {
    type?: string; callback_id?: string; team?: { id: string }; user?: { id: string };
    message?: { text?: string; ts?: string }; channel?: { id: string }; response_url?: string;
  };
  if (p.type === "message_action" && p.callback_id === "create_task" && p.team && p.user && p.response_url) {
    const permalink = p.channel && p.message?.ts ? `https://slack.com/archives/${p.channel.id}/p${p.message.ts.replace(".", "")}` : "";
    await ctx.scheduler.runAfter(0, internal.slack.shortcut, {
      teamId: p.team.id, slackUserId: p.user.id, text: p.message?.text || "", permalink, responseUrl: p.response_url,
    });
  }
  return new Response("", { status: 200 });
});
