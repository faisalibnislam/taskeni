import { ConvexError, v } from "convex/values";
import { internalAction, internalQuery, mutation, query } from "./_generated/server";
import type { MutationCtx, QueryCtx } from "./_generated/server";
import { internal } from "./_generated/api";
import type { Doc, Id } from "./_generated/dataModel";
import { requireBoard, requireViewer } from "./lib/viewer";
import { planFor } from "./lib/plan";
import { addVote, boardVotes, visitorId } from "./lib/votes";
import { claimUpload } from "./lib/uploads";
import { columnEnd } from "./lib/placements";
import { isVoteEmail, sortByVotes, voteCount, voteEmail } from "../src/shared/votes";
import { randomToken } from "./lib/random";
import { limits } from "./lib/limits";
import { actorFor, applyOps, type Op } from "./lib/service";
import { sendEmail } from "./lib/email";
import { formDoneEmail, formReceiptEmail } from "./lib/emailTemplates";
import { uid } from "../src/shared/core";
import { audit } from "./lib/audit";

/*
 * Request forms: a public, shareable page per board (/f/<token>) that files a task.
 * People who aren't members submit title, details, an optional due date and file, and the
 * board's chosen custom fields. The task is created as the person who set the form up, with the
 * requester's email in the board's "Requester email" field; board members are notified and the
 * requester gets a receipt (and an email when the task is done).
 * Abuse controls: a honeypot field, a minimum fill time, per-email and global rate limits, one
 * file of at most 10 MB.
 * Voting (Pro): with the board's Votes and "Let visitors vote" on, the page also lists the open
 * requests in the form's list (titles and counts only) and visitors vote with their email, rate
 * limited like submissions; each voter gets one done email (lib/votes.ts notifyVoters).
 */

const REQUESTER_FIELD = "Requester email";
const MAX_FILE = 10 * 1024 * 1024;

type Field = { id: string; name: string; type: string; options?: string[] };

async function requesterField(ctx: MutationCtx, board: Doc<"boards">) {
  const fields = (board.fields as Field[] | undefined) ?? [];
  const found = fields.find((f) => f.name === REQUESTER_FIELD);
  if (found) return found.id;
  const id = uid("cf");
  await ctx.db.patch(board._id, { fields: [...fields, { id, name: REQUESTER_FIELD, type: "text", options: [] }] });
  return id;
}

/* ───────── settings (board members, not guests) ───────── */

export const forBoard = query({
  args: { boardId: v.string() },
  handler: async (ctx, { boardId }) => {
    const me = await requireViewer(ctx);
    await requireBoard(ctx, boardId, me.userId);
    const f = await ctx.db.query("forms").withIndex("by_board", (q) => q.eq("boardId", boardId)).first();
    return f ? { token: f.token, enabled: f.enabled, title: f.title, intro: f.intro, listId: f.listId, fieldIds: f.fieldIds } : null;
  },
});

export const save = mutation({
  args: { boardId: v.string(), enabled: v.boolean(), title: v.string(), intro: v.string(), listId: v.string(), fieldIds: v.array(v.string()) },
  handler: async (ctx, a) => {
    const me = await requireViewer(ctx);
    const { board, role } = await requireBoard(ctx, a.boardId, me.userId);
    if (role === "guest") throw new ConvexError("Guests can't set up request forms.");
    if (!board.listOrder.includes(a.listId)) throw new ConvexError("Pick a list on this board.");
    await requesterField(ctx, board);
    const fields = ((board.fields as Field[] | undefined) ?? []).filter((f) => f.name !== REQUESTER_FIELD);
    const fieldIds = a.fieldIds.filter((id) => fields.some((f) => f.id === id));
    const existing = await ctx.db.query("forms").withIndex("by_board", (q) => q.eq("boardId", a.boardId)).first();
    const doc = { enabled: a.enabled, title: a.title.trim().slice(0, 120) || `Request for ${board.name}`, intro: a.intro.slice(0, 2000), listId: a.listId, fieldIds };
    const base = { wsId: board.wsId, actorId: me.userId, targetId: board.cid, targetName: board.name };
    if (existing) {
      await ctx.db.patch(existing._id, doc);
      if (existing.enabled !== a.enabled) await audit(ctx, { ...base, action: a.enabled ? "form.enabled" : "form.disabled" });
      return { token: existing.token };
    }
    const token = randomToken();
    await ctx.db.insert("forms", { ...doc, wsId: board.wsId, boardId: board.cid, token, createdBy: me.userId });
    await audit(ctx, { ...base, action: "form.created", meta: { enabled: a.enabled } });
    return { token };
  },
});

/** New link; the old one stops working at once. */
export const rotate = mutation({
  args: { boardId: v.string() },
  handler: async (ctx, { boardId }) => {
    const me = await requireViewer(ctx);
    const { board } = await requireBoard(ctx, boardId, me.userId);
    const f = await ctx.db.query("forms").withIndex("by_board", (q) => q.eq("boardId", boardId)).first();
    if (!f) return null;
    const token = randomToken();
    await ctx.db.patch(f._id, { token, createdBy: me.userId });
    await audit(ctx, { wsId: board.wsId, actorId: me.userId, action: "form.link_rotated", targetId: board.cid, targetName: board.name });
    return { token };
  },
});

/* ───────── public ───────── */

async function liveForm(ctx: { db: MutationCtx["db"] }, token: string) {
  if (!token || token.length < 16) return null;
  const f = await ctx.db.query("forms").withIndex("by_token", (q) => q.eq("token", token)).unique();
  if (!f || !f.enabled) return null;
  const board = await ctx.db.query("boards").withIndex("by_cid", (q) => q.eq("cid", f.boardId)).unique();
  if (!board || board.archived) return null;
  const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", f.wsId)).unique();
  return { f, board, ws };
}

/** What the public form page shows. Only the form's own fields — nothing else about the board. */
export const publicForm = query({
  args: { token: v.string() },
  handler: async (ctx, { token }) => {
    const live = await liveForm(ctx as never, token);
    if (!live) return null;
    const fields = ((live.board.fields as Field[] | undefined) ?? []).filter((x) => live.f.fieldIds.includes(x.id));
    return {
      title: live.f.title,
      intro: live.f.intro,
      workspaceName: live.ws?.name ?? "",
      fields: fields.map((x) => ({ id: x.id, name: x.name, type: x.type, options: x.options ?? [] })),
      voting: votingOpen(live),
    };
  },
});

/* ───────── public voting (Pro: boards with Votes and "Let visitors vote" on) ───────── */

type Live = NonNullable<Awaited<ReturnType<typeof liveForm>>>;
// A private board's requests are never listed to visitors, whatever its settings say.
const votingOpen = (live: Live) => !!live.board.votes && !!live.board.publicVotes && live.board.visibility !== "private" && planFor(live.ws).features.shareLinks;
const MAX_REQUESTS = 100;

/** Open requests in the form's list, most votes first. Titles and counts only: no details, comments or people. */
async function openRequests(ctx: QueryCtx, live: Live) {
  const rows = await ctx.db.query("tasks").withIndex("by_board_and_listId_and_order", (q) => q.eq("boardId", live.board.cid).eq("listId", live.f.listId)).take(2000);
  const open = rows.filter((t) => !t.done && !t.archived && !t.deletedAt && !t.parentId);
  const votes = await boardVotes(ctx, live.board.cid);
  return sortByVotes(open.map((t) => ({ id: t.cid, title: t.title, votes: voteCount(votes[t.cid]), order: t.order })).sort((a, b) => a.order - b.order), votes)
    .slice(0, MAX_REQUESTS)
    .map(({ id, title, votes: n }) => ({ id, title, votes: n }));
}

export const publicRequests = query({
  args: { token: v.string() },
  handler: async (ctx, { token }) => {
    const live = await liveForm(ctx as never, token);
    if (!live || !votingOpen(live)) return null;
    return await openRequests(ctx, live);
  },
});

/**
 * A visitor votes for an open request with their email, once per email per request. Add-only and
 * the same answer every time: a visitor can't take back (or find out about) someone else's vote by
 * typing their address. Taking a vote back isn't offered on the public page.
 */
export const vote = mutation({
  args: { token: v.string(), taskId: v.string(), email: v.string(), website: v.optional(v.string()) },
  handler: async (ctx, a) => {
    const live = await liveForm(ctx, a.token);
    if (!live || !votingOpen(live)) throw new ConvexError("Voting is closed on this page.");
    const email = voteEmail(a.email);
    if (!isVoteEmail(email)) throw new ConvexError("Enter a valid email address to vote.");
    if (a.website) return { ok: true }; // bots: pretend it worked
    const perEmail = await limits.limit(ctx, "formVote", { key: `${live.f.token}:${email}` });
    const global = await limits.limit(ctx, "formVoteGlobal", { key: live.f.token });
    const perTask = await limits.limit(ctx, "formVoteTask", { key: `${live.f.token}:${a.taskId.slice(0, 200)}` });
    if (!perEmail.ok || !global.ok || !perTask.ok) throw new ConvexError("Too many votes from here. Try again in a while.");
    const t = await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", a.taskId)).unique();
    if (!t || t.boardId !== live.board.cid || t.listId !== live.f.listId || t.done || t.archived || t.deletedAt || t.parentId) {
      throw new ConvexError("That request is closed.");
    }
    await addVote(ctx, { wsId: t.wsId, boardId: t.boardId, taskId: t.cid, voterKind: "public", voterId: await visitorId(email), email, createdAt: Date.now() });
    return { ok: true };
  },
});

export const sendVoteDone = internalAction({
  args: { to: v.string(), title: v.string(), key: v.string(), formTitle: v.string() },
  handler: async (ctx, a) => {
    const res = await sendEmail({ to: a.to, ...formDoneEmail({ ...a, voted: true }), tags: { kind: "form_vote_done" } }, ctx);
    if (!res.ok) console.warn("vote done email failed:", res.error);
    return null;
  },
});

export const uploadUrl = mutation({
  args: { token: v.string() },
  handler: async (ctx, { token }) => {
    const live = await liveForm(ctx, token);
    if (!live) throw new ConvexError("This form is closed.");
    const g = await limits.limit(ctx, "formSubmitGlobal", { key: live.f.token });
    if (!g.ok) throw new ConvexError("This form is busy. Try again later.");
    return await ctx.storage.generateUploadUrl();
  },
});

export const submit = mutation({
  args: {
    token: v.string(),
    email: v.string(),
    title: v.string(),
    details: v.string(),
    dueDate: v.optional(v.union(v.string(), v.null())),
    custom: v.optional(v.record(v.string(), v.union(v.string(), v.number(), v.boolean(), v.null()))),
    file: v.optional(v.union(v.object({ storageId: v.id("_storage"), name: v.string() }), v.null())),
    website: v.optional(v.string()), // honeypot: people never see it
    elapsedMs: v.number(),
  },
  handler: async (ctx, a) => {
    const live = await liveForm(ctx, a.token);
    if (!live) throw new ConvexError("This form is closed.");
    const email = a.email.trim().toLowerCase();
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || email.length > 320) throw new ConvexError("Enter a valid email address so they can reply.");
    const title = a.title.trim().slice(0, 300);
    if (!title) throw new ConvexError("Give your request a title.");
    if (a.website || a.elapsedMs < 2500) return { ok: true }; // bots: pretend it worked, create nothing
    const perEmail = await limits.limit(ctx, "formSubmit", { key: `${live.f.token}:${email}` });
    const global = await limits.limit(ctx, "formSubmitGlobal", { key: live.f.token });
    if (!perEmail.ok || !global.ok) throw new ConvexError("Too many requests from this form. Try again in a while.");
    if (a.dueDate && !/^\d{4}-\d{2}-\d{2}$/.test(a.dueDate)) throw new ConvexError("Pick a valid date.");

    const { f, board } = live;
    const requesterId = await requesterField(ctx, board);
    const fields = ((board.fields as Field[] | undefined) ?? []).filter((x) => f.fieldIds.includes(x.id));
    const custom: Record<string, unknown> = { [requesterId]: email };
    for (const fd of fields) {
      const val = a.custom?.[fd.id];
      if (val === undefined || val === null || val === "") continue;
      if (fd.type === "select" && !(fd.options ?? []).includes(String(val))) continue;
      custom[fd.id] = fd.type === "number" ? Number(val) : fd.type === "checkbox" ? !!val : String(val).slice(0, 1000);
    }
    const attachments = [];
    if (a.file) {
      const meta = await ctx.db.system.get("_storage", a.file.storageId);
      if (!meta || meta.size > MAX_FILE) {
        if (meta) await ctx.storage.delete(a.file.storageId);
        throw new ConvexError("Files can be up to 10 MB.");
      }
      // Only a file uploaded just now through this page, never one that belongs to a workspace (lib/uploads.ts).
      if (!(await claimUpload(ctx, a.file.storageId, board.wsId))) throw new ConvexError("Couldn't attach that file. Pick it again and resend.");
      attachments.push({ id: uid("f"), name: a.file.name.slice(0, 200) || "file", mime: meta.contentType, size: meta.size, storageId: a.file.storageId, uploadedAt: Date.now() });
    }
    const actor = await actorFor(ctx, f.createdBy as Id<"users">);
    const taskId = uid("t");
    const listId = board.listOrder.includes(f.listId) ? f.listId : board.listOrder[0];
    const order = await columnEnd(ctx, board.cid, listId);
    const ops: Op[] = [
      {
        c: "tasks", id: taskId, op: "put",
        f: {
          boardId: board.cid, listId, order, title, description: `${a.details.trim().slice(0, 20000)}\n\n— Submitted by ${email} through “${f.title}”`,
          dueDate: a.dueDate ?? null, custom, attachments, followers: [f.createdBy],
        },
      },
      { c: "activity", id: uid("a"), op: "put", f: { taskId, text: `received this request from ${email}` } },
    ];
    // Everyone on the board hears about it (private boards: their members; otherwise the form's owner).
    const notifyIds = board.visibility === "private" ? board.memberIds : [f.createdBy];
    for (const userId of new Set(notifyIds)) {
      ops.push({ c: "notifications", id: uid("n"), op: "put", f: { userId, kind: "form", taskId, text: `new request from ${email}` } });
    }
    await applyOps(ctx, actor, ops, { source: "form" });
    const task = await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", taskId)).unique();
    await ctx.scheduler.runAfter(0, internal.forms.sendReceipt, { to: email, boardName: board.name, title, key: task?.key ?? "", formTitle: f.title });
    return { ok: true, key: task?.key ?? "" };
  },
});

export const sendReceipt = internalAction({
  args: { to: v.string(), boardName: v.string(), title: v.string(), key: v.string(), formTitle: v.string() },
  handler: async (ctx, a) => {
    const res = await sendEmail({ to: a.to, ...formReceiptEmail(a), tags: { kind: "form_receipt" } }, ctx);
    if (!res.ok) console.warn("form receipt failed:", res.error);
    return null;
  },
});

/** Called when a task completes: if it came from a form, tell the requester. */
export const doneData = internalQuery({
  args: { taskCid: v.string() },
  handler: async (ctx, { taskCid }) => {
    const t = await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", taskCid)).unique();
    if (!t || !t.done) return null;
    const board = await ctx.db.query("boards").withIndex("by_cid", (q) => q.eq("cid", t.boardId)).unique();
    const field = ((board?.fields as Field[] | undefined) ?? []).find((f) => f.name === REQUESTER_FIELD);
    const email = field ? (t.custom as Record<string, unknown> | undefined)?.[field.id] : null;
    const form = await ctx.db.query("forms").withIndex("by_board", (q) => q.eq("boardId", t.boardId)).first();
    if (typeof email !== "string" || !email.includes("@") || !form) return null;
    return { to: email, title: t.title, key: t.key, formTitle: form.title };
  },
});

export const sendDone = internalAction({
  args: { taskCid: v.string() },
  handler: async (ctx, { taskCid }) => {
    const d = await ctx.runQuery(internal.forms.doneData, { taskCid });
    if (!d) return null;
    const res = await sendEmail({ to: d.to, ...formDoneEmail(d), tags: { kind: "form_done" } }, ctx);
    if (!res.ok) console.warn("form done email failed:", res.error);
    return null;
  },
});
