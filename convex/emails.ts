import { ConvexError, v } from "convex/values";
import { internalAction, internalMutation, internalQuery, mutation } from "./_generated/server";
import type { MutationCtx } from "./_generated/server";
import { internal } from "./_generated/api";
import type { Doc, Id } from "./_generated/dataModel";
import { appUrl, sendEmail } from "./lib/email";
import { digestEmail, inviteEmail, notificationEmail, verifyEmail, type DigestNote, type DigestTask } from "./lib/emailTemplates";
import { randomToken, sha256Hex } from "./lib/random";
import { requireViewer } from "./lib/viewer";
import { insertNotification, prefsOf } from "./lib/notify";
import { writePrefs } from "./lib/prefs";
import { canSeeBoardWith, fmtShort, todayInZone, uid, type Role } from "../src/shared/core";

/*
 * Transactional email: invitations, email verification, per-notification emails, and the daily
 * digest. Sending happens in actions (network); everything they need is read in one internal
 * query first, and the outcome is written back in one internal mutation.
 */

const taskUrl = (boardId: string, taskId: string) => appUrl(`/b/${boardId}/t/${taskId}`);
const DAY = 86400e3;

export async function unsubTokenFor(ctx: MutationCtx, userId: Id<"users">) {
  const row = await ctx.db.query("userSecrets").withIndex("by_user", (q) => q.eq("userId", userId)).first();
  if (row?.unsubToken) return row.unsubToken;
  const token = randomToken();
  if (row) await ctx.db.patch(row._id, { unsubToken: token });
  else await ctx.db.insert("userSecrets", { userId, unsubToken: token });
  return token;
}

/* ───────── invitations ───────── */

export const inviteData = internalQuery({
  args: { invitationCid: v.string() },
  handler: async (ctx, { invitationCid }) => {
    const inv = await ctx.db.query("invitations").withIndex("by_cid", (q) => q.eq("cid", invitationCid)).unique();
    if (!inv || inv.status !== "pending") return null;
    const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", inv.wsId)).unique();
    const inviter = inv.invitedBy ? await ctx.db.get(inv.invitedBy as Id<"users">) : null;
    return {
      email: inv.email,
      token: inv.token,
      role: inv.role,
      expiresAt: inv.expiresAt,
      workspaceName: ws?.name ?? "a workspace",
      inviterName: inviter?.name ?? "",
    };
  },
});

export const markInvite = internalMutation({
  args: { invitationCid: v.string(), ok: v.boolean(), error: v.optional(v.string()) },
  handler: async (ctx, { invitationCid, ok, error }) => {
    const inv = await ctx.db.query("invitations").withIndex("by_cid", (q) => q.eq("cid", invitationCid)).unique();
    if (!inv) return null;
    await ctx.db.patch(inv._id, { emailStatus: ok ? "sent" : "failed", emailError: ok ? undefined : error });
    if (!ok && inv.invitedBy) {
      // The sender hears about it in the app (and their toast), never silent loss.
      await insertNotification(ctx, {
        cid: uid("n"), userId: inv.invitedBy, wsId: inv.wsId, kind: "system", taskId: null, boardId: null, actorId: null,
        text: `Couldn't email the invitation to ${inv.email}. ${error ?? ""} Copy the invite link from Members instead.`.trim(),
        at: Date.now(), read: false,
      });
    }
    return null;
  },
});

export const sendInvite = internalAction({
  args: { invitationCid: v.string() },
  handler: async (ctx, { invitationCid }) => {
    const d = await ctx.runQuery(internal.emails.inviteData, { invitationCid });
    if (!d) return null;
    const msg = inviteEmail({
      inviterName: d.inviterName,
      workspaceName: d.workspaceName,
      role: d.role,
      url: appUrl(`/invite/${d.token}`),
      expiresDays: Math.max(1, Math.round((d.expiresAt - Date.now()) / DAY)),
    });
    const res = await sendEmail({ to: d.email, ...msg, tags: { kind: "invite", ref: invitationCid } }, ctx);
    await ctx.runMutation(internal.emails.markInvite, { invitationCid, ok: res.ok, error: res.ok ? undefined : res.error });
    return null;
  },
});

/* ───────── email verification (non-blocking: a banner asks until it's done) ───────── */

export async function issueVerification(ctx: MutationCtx, userId: Id<"users">) {
  const token = randomToken();
  const hash = await sha256Hex(token);
  const row = await ctx.db.query("userSecrets").withIndex("by_user", (q) => q.eq("userId", userId)).first();
  const fields = { verifyTokenHash: hash, verifyExpiresAt: Date.now() + 3 * DAY };
  if (row) await ctx.db.patch(row._id, fields);
  else await ctx.db.insert("userSecrets", { userId, ...fields });
  await ctx.scheduler.runAfter(0, internal.emails.sendVerify, { userId, token });
}

export const requestVerification = mutation({
  args: {},
  handler: async (ctx) => {
    const me = await requireViewer(ctx);
    if (me.user.emailVerificationTime) return { already: true };
    const row = await ctx.db.query("userSecrets").withIndex("by_user", (q) => q.eq("userId", me.userId)).first();
    // One email a minute at most.
    if (row?.verifyExpiresAt && row.verifyExpiresAt - 3 * DAY > Date.now() - 60_000) {
      throw new ConvexError("We just sent one. Check your inbox (and spam), or try again in a minute.");
    }
    await issueVerification(ctx, me.userId);
    return { already: false };
  },
});

export const confirmEmail = mutation({
  args: { token: v.string() },
  handler: async (ctx, { token }) => {
    const hash = await sha256Hex(token);
    const row = await ctx.db.query("userSecrets").withIndex("by_verify", (q) => q.eq("verifyTokenHash", hash)).first();
    if (!row || !row.verifyExpiresAt || row.verifyExpiresAt < Date.now()) {
      throw new ConvexError("That confirmation link has expired. Sign in and send a new one from the banner.");
    }
    await ctx.db.patch(row.userId, { emailVerificationTime: Date.now() });
    await ctx.db.patch(row._id, { verifyTokenHash: undefined, verifyExpiresAt: undefined });
    return { ok: true };
  },
});

export const verifyData = internalQuery({
  args: { userId: v.id("users") },
  handler: async (ctx, { userId }) => {
    const u = await ctx.db.get(userId);
    return u && u.email && !u.emailVerificationTime ? { email: u.email, name: u.name ?? "" } : null;
  },
});

export const sendVerify = internalAction({
  args: { userId: v.id("users"), token: v.string() },
  handler: async (ctx, { userId, token }) => {
    const d = await ctx.runQuery(internal.emails.verifyData, { userId });
    if (!d) return null;
    const msg = verifyEmail({ name: d.name, url: appUrl(`/verify?token=${encodeURIComponent(token)}`) });
    const res = await sendEmail({ to: d.email, ...msg, tags: { kind: "verify" } }, ctx);
    if (!res.ok) console.warn("verification email failed:", res.error);
    return null;
  },
});

/* ───────── one email per notification (for people who chose it) ───────── */

export const notificationData = internalQuery({
  args: { cid: v.string() },
  handler: async (ctx, { cid }) => {
    const n = await ctx.db.query("notifications").withIndex("by_cid", (q) => q.eq("cid", cid)).unique();
    if (!n || n.read || !n.taskId || !n.boardId) return null;
    const user = await ctx.db.get(n.userId as Id<"users">);
    if (!user?.email || user.deleted || (await prefsOf(ctx, user)).email !== "instant") return null;
    const task = await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", n.taskId!)).unique();
    if (!task || task.deletedAt) return null;
    const actor = n.actorId ? await ctx.db.get(n.actorId as Id<"users">) : null;
    const secrets = await ctx.db.query("userSecrets").withIndex("by_user", (q) => q.eq("userId", user._id)).first();
    return {
      to: user.email,
      userId: user._id,
      unsub: secrets?.unsubToken ?? null,
      actor: actor?.name ?? "Taskeni",
      text: n.text,
      task: `${task.key} ${task.title}`,
      url: taskUrl(task.boardId, task.cid),
    };
  },
});

export const ensureUnsubToken = internalMutation({
  args: { userId: v.id("users") },
  handler: async (ctx, { userId }) => await unsubTokenFor(ctx, userId),
});

export const sendNotification = internalAction({
  args: { cid: v.string() },
  handler: async (ctx, { cid }) => {
    const d = await ctx.runQuery(internal.emails.notificationData, { cid });
    if (!d) return null;
    const unsub = d.unsub ?? (await ctx.runMutation(internal.emails.ensureUnsubToken, { userId: d.userId }));
    const msg = notificationEmail({
      actor: d.actor, text: d.text, task: d.task, url: d.url,
      unsubscribeUrl: appUrl(`/unsubscribe?t=${unsub}`), settingsUrl: appUrl("/settings/notifications"),
    });
    const res = await sendEmail({ to: d.to, ...msg, unsubscribeUrl: appUrl(`/unsubscribe?t=${unsub}`), tags: { kind: "notification" } }, ctx);
    if (!res.ok) console.warn("notification email failed:", res.error);
    return null;
  },
});

/* ───────── daily digest at 8:00 local time ───────── */

function hourIn(zone: string, now: number) {
  try {
    return Number(new Intl.DateTimeFormat("en-US", { timeZone: zone, hour: "numeric", hourCycle: "h23" }).format(now));
  } catch {
    return -1;
  }
}

export type DigestContent = { to: string; name: string; dateLabel: string; overdue: DigestTask[]; today: DigestTask[]; notes: DigestNote[]; unsub: string };

/** What one person's digest would contain right now, or null when there's nothing to report. */
export async function buildDigest(ctx: MutationCtx, user: Doc<"users">, now: number, zone: string): Promise<DigestContent | null> {
  const today = todayInZone(zone);
  const overdue: DigestTask[] = [];
  const dueToday: DigestTask[] = [];
  const memberships = await ctx.db.query("members").withIndex("by_user", (q) => q.eq("userId", user._id)).take(50);
  for (const m of memberships) {
    const boards = await ctx.db.query("boards").withIndex("by_ws", (q) => q.eq("wsId", m.wsId)).take(500);
    const visible = new Map(boards.filter((b) => !b.archived && canSeeBoardWith(b, m.role as Role, user._id)).map((b) => [b.cid, b]));
    const tasks = await ctx.db.query("tasks").withIndex("by_ws", (q) => q.eq("wsId", m.wsId)).take(8000);
    for (const t of tasks) {
      if (t.done || t.archived || t.deletedAt || !t.dueDate || !t.assigneeIds.includes(user._id)) continue;
      const b = visible.get(t.boardId);
      if (!b || t.dueDate > today) continue;
      const row = { key: t.key, title: t.title, board: b.name, due: t.dueDate === today ? (t.dueTime ?? null) : fmtShort(t.dueDate), url: taskUrl(t.boardId, t.cid) };
      (t.dueDate === today ? dueToday : overdue).push(row);
    }
  }
  const notes: DigestNote[] = [];
  const recent = await ctx.db.query("notifications").withIndex("by_user", (q) => q.eq("userId", user._id)).order("desc").take(60);
  for (const n of recent) {
    if (n.at < now - DAY) break;
    if (n.read || !n.taskId || !n.boardId || !["mention", "assigned", "comment"].includes(n.kind)) continue;
    const task = await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", n.taskId!)).unique();
    if (!task || task.deletedAt) continue;
    const actor = n.actorId ? await ctx.db.get(n.actorId as Id<"users">) : null;
    notes.push({ text: n.text, actor: actor?.name ?? "Someone", task: `${task.key} ${task.title}`, url: taskUrl(task.boardId, task.cid) });
  }
  if (!overdue.length && !dueToday.length && !notes.length) return null;
  const dateLabel = new Intl.DateTimeFormat("en-US", { timeZone: zone, weekday: "long", month: "long", day: "numeric" }).format(now);
  return {
    to: user.email!, name: (user.name || "").split(" ")[0], dateLabel,
    overdue: overdue.slice(0, 15), today: dueToday.slice(0, 15), notes: notes.slice(0, 15),
    unsub: await unsubTokenFor(ctx, user._id),
  };
}

/** Hourly: anyone for whom it's now 8:00 and who hasn't had today's digest gets one (if there's news). */
export const planDigests = internalMutation({
  args: { cursor: v.optional(v.union(v.string(), v.null())), now: v.optional(v.number()) },
  handler: async (ctx, { cursor, now }) => {
    const at = now ?? Date.now();
    const page = await ctx.db.query("users").paginate({ numItems: 100, cursor: cursor ?? null });
    for (const user of page.page) {
      if (user.deleted || !user.email) continue;
      const prefs = await prefsOf(ctx, user);
      if (prefs.email === "off" || prefs.email === "instant") continue;
      const zone = user.timezone || "America/Los_Angeles";
      if (hourIn(zone, at) !== 8) continue;
      const day = todayInZone(zone);
      const secrets = await ctx.db.query("userSecrets").withIndex("by_user", (q) => q.eq("userId", user._id)).first();
      if (secrets?.lastDigestDate === day) continue;
      const content = await buildDigest(ctx, user, at, zone);
      // Re-read: building the digest can create the row (for the unsubscribe token), and inserting a
      // second one here once left two rows per person, which broke every query that reads it.
      const row = (await ctx.db.query("userSecrets").withIndex("by_user", (q) => q.eq("userId", user._id)).first())
        ?? (await ctx.db.get(await ctx.db.insert("userSecrets", { userId: user._id })))!;
      await ctx.db.patch(row._id, { lastDigestDate: day });
      if (content) await ctx.scheduler.runAfter(0, internal.emails.sendDigest, { content });
    }
    if (!page.isDone) await ctx.scheduler.runAfter(0, internal.emails.planDigests, { cursor: page.continueCursor, now: at });
    return null;
  },
});

const digestTask = v.object({ key: v.string(), title: v.string(), board: v.string(), due: v.union(v.string(), v.null()), url: v.string() });
export const sendDigest = internalAction({
  args: {
    content: v.object({
      to: v.string(), name: v.string(), dateLabel: v.string(), unsub: v.string(),
      overdue: v.array(digestTask), today: v.array(digestTask),
      notes: v.array(v.object({ text: v.string(), actor: v.string(), task: v.string(), url: v.string() })),
    }),
  },
  handler: async (ctx, { content }) => {
    const unsubscribeUrl = appUrl(`/unsubscribe?t=${content.unsub}`);
    const msg = digestEmail({ ...content, homeUrl: appUrl("/home"), unsubscribeUrl, settingsUrl: appUrl("/settings/notifications") });
    const res = await sendEmail({ to: content.to, ...msg, unsubscribeUrl, tags: { kind: "digest" } }, ctx);
    if (!res.ok) console.warn("digest email failed:", res.error);
    return null;
  },
});

/** One-click unsubscribe (link in every digest/notification email). The token only allows this. */
export const unsubscribe = mutation({
  args: { token: v.string() },
  handler: async (ctx, { token }) => {
    if (!token) return false;
    const row = await ctx.db.query("userSecrets").withIndex("by_unsub", (q) => q.eq("unsubToken", token)).first();
    if (!row) return false;
    const user = await ctx.db.get(row.userId);
    if (!user) return false;
    await writePrefs(ctx, user._id, { ...(await prefsOf(ctx, user)), email: "off" });
    return true;
  },
});
