import { ConvexError, v } from "convex/values";
import { internalMutation, mutation, query } from "./_generated/server";
import type { MutationCtx, QueryCtx } from "./_generated/server";
import { internal } from "./_generated/api";
import type { Doc } from "./_generated/dataModel";
import { requireBoard, requireViewer, workspaceByCid } from "./lib/viewer";
import { randomToken, sha256Hex } from "./lib/random";
import { planFor, requireFeature } from "./lib/plan";
import { limits } from "./lib/limits";
import { audit } from "./lib/audit";
import { guideLegend } from "../src/shared/guide";

/*
 * Client share links (Pro and Business): a read-only view of one board at /s/<token>, for people
 * outside the workspace. No sign-in. Only the token's sha-256 is stored.
 *
 * Visitors see lists, task titles, due dates, labels, checklist progress, and (if the link says
 * so) assignee first names and the board guide. Never descriptions, comments, files, time logs, custom fields, or
 * anything from a private board: a board that becomes private (or is deleted, or archived) stops
 * every link to it. Links can expire (a scheduled job marks them at expiresAt) and be revoked.
 */

const EXPIRY_DAYS = [7, 30, 90] as const;
const MAX_TASKS = 2000;

/** Who may manage a board's links: anyone who can edit the board, except guests. */
async function requireSharer(ctx: QueryCtx | MutationCtx, boardId: string) {
  const me = await requireViewer(ctx);
  const { board, role } = await requireBoard(ctx, boardId, me.userId);
  if (role === "guest") throw new ConvexError("Guests can't share boards.");
  return { me, board };
}

export const list = query({
  args: { boardId: v.string() },
  handler: async (ctx, { boardId }) => {
    const { board } = await requireSharer(ctx, boardId);
    const ws = await workspaceByCid(ctx, board.wsId);
    const plan = planFor(ws);
    const rows = await ctx.db.query("shareLinks").withIndex("by_board", (q) => q.eq("boardId", boardId)).order("desc").take(100);
    return {
      allowed: plan.features.shareLinks,
      planName: plan.name,
      privateBoard: board.visibility === "private",
      links: rows
        .filter((l) => !l.revokedAt && !l.expired)
        .map((l) => ({ id: l._id, prefix: l.prefix, createdAt: l.createdAt, expiresAt: l.expiresAt, showPeople: l.showPeople, showGuide: !!l.showGuide, views: l.views })),
      hasGuide: !!(board.guide ?? "").trim(),
    };
  },
});

export const create = mutation({
  args: { boardId: v.string(), expiresInDays: v.union(v.literal(7), v.literal(30), v.literal(90), v.null()), showPeople: v.boolean(), showGuide: v.optional(v.boolean()) },
  handler: async (ctx, { boardId, expiresInDays, showPeople, showGuide }) => {
    const { me, board } = await requireSharer(ctx, boardId);
    requireFeature(await workspaceByCid(ctx, board.wsId), "shareLinks");
    if (board.visibility === "private") throw new ConvexError("Private boards can't be shared with a link. Make the board visible to the workspace first.");
    if (expiresInDays !== null && !EXPIRY_DAYS.includes(expiresInDays)) throw new ConvexError("Pick 7, 30, or 90 days, or never.");
    const live = (await ctx.db.query("shareLinks").withIndex("by_board", (q) => q.eq("boardId", boardId)).take(200)).filter((l) => !l.revokedAt && !l.expired);
    if (live.length >= 20) throw new ConvexError("This board has 20 active links. Revoke one before creating another.");
    const token = randomToken(24);
    const now = Date.now();
    const expiresAt = expiresInDays === null ? null : now + expiresInDays * 86400e3;
    const id = await ctx.db.insert("shareLinks", {
      wsId: board.wsId, boardId, tokenHash: await sha256Hex(token), prefix: token.slice(0, 6), createdBy: me.userId,
      createdAt: now, expiresAt, showPeople, showGuide: !!showGuide, views: 0, revokedAt: null,
    });
    if (expiresAt !== null) await ctx.scheduler.runAt(expiresAt, internal.share.expire, { id });
    await audit(ctx, { wsId: board.wsId, actorId: me.userId, action: "share_link.created", targetId: board.cid, targetName: board.name, meta: { expiresInDays, showPeople, showGuide: !!showGuide } });
    return { id, token };
  },
});

export const revoke = mutation({
  args: { id: v.id("shareLinks") },
  handler: async (ctx, { id }) => {
    const link = await ctx.db.get(id);
    if (!link) return null;
    const { me, board } = await requireSharer(ctx, link.boardId);
    if (!link.revokedAt) {
      await ctx.db.patch(id, { revokedAt: Date.now() });
      await audit(ctx, { wsId: board.wsId, actorId: me.userId, action: "share_link.revoked", targetId: board.cid, targetName: board.name });
    }
    return null;
  },
});

export const expire = internalMutation({
  args: { id: v.id("shareLinks") },
  handler: async (ctx, { id }) => {
    const link = await ctx.db.get(id);
    if (link && link.expiresAt !== null && !link.expired) await ctx.db.patch(id, { expired: true });
    return null;
  },
});

/* ───────── the public page ───────── */

type Unavailable = { status: "expired" | "unavailable" };

/** The link for a token, if it still works. Revoked and expired links say "expired". */
async function liveLink(ctx: QueryCtx, token: string): Promise<{ link: Doc<"shareLinks">; board: Doc<"boards"> } | Unavailable> {
  if (!/^[0-9a-f]{20,128}$/.test(token)) return { status: "unavailable" };
  const hash = await sha256Hex(token);
  const link = await ctx.db.query("shareLinks").withIndex("by_hash", (q) => q.eq("tokenHash", hash)).unique();
  if (!link) return { status: "unavailable" };
  if (link.revokedAt || link.expired) return { status: "expired" };
  const board = await ctx.db.query("boards").withIndex("by_cid", (q) => q.eq("cid", link.boardId)).unique();
  // Private, archived, or deleted boards are never shown, whatever the link says.
  if (!board || board.visibility === "private" || board.archived) return { status: "unavailable" };
  const ws = await workspaceByCid(ctx, board.wsId);
  if (!ws || !planFor(ws).features.shareLinks) return { status: "unavailable" };
  return { link, board };
}

const firstName = (u: Doc<"users"> | null) => (!u || u.deleted ? "" : (u.name || "").trim().split(/\s+/)[0] || "");

/** Public: no sign-in. Returns only what a client may see. */
export const publicBoard = query({
  args: { token: v.string() },
  handler: async (ctx, { token }) => {
    const found = await liveLink(ctx, token);
    if ("status" in found) return found;
    const { link, board } = found;
    const lists = (await ctx.db.query("lists").withIndex("by_board", (q) => q.eq("boardId", board.cid)).take(500)).filter((l) => !l.archived);
    const listById = new Map(lists.map((l) => [l.cid, l]));
    const ordered = board.listOrder.map((id) => listById.get(id)).filter((l): l is Doc<"lists"> => !!l);
    const shownLists = new Set(ordered.map((l) => l.cid));
    const rows = (await ctx.db.query("tasks").withIndex("by_board", (q) => q.eq("boardId", board.cid)).take(MAX_TASKS))
      .filter((t) => !t.deletedAt && !t.archived && shownLists.has(t.listId));
    // Subtasks show under their parent in the app, so they stay out of the columns here too.
    const ids = new Set(rows.map((t) => t.cid));
    const tasks = rows.filter((t) => !(t.parentId && ids.has(t.parentId))).sort((a, b) => a.order - b.order);
    const names = new Map<string, string>();
    if (link.showPeople) {
      for (const id of new Set(tasks.flatMap((t) => t.assigneeIds))) {
        if (names.size >= 200) break;
        const userId = ctx.db.normalizeId("users", id);
        names.set(id, firstName(userId ? await ctx.db.get(userId) : null));
      }
    }
    const labels = new Map(board.labels.map((l) => [l.id, { name: l.name, tone: l.tone }]));
    // The board guide and its legend, only when the link was made with "Show the board guide".
    const guideText = link.showGuide ? (board.guide ?? "").trim() : "";
    const guide = guideText ? { text: guideText, legend: guideLegend(board, ordered.map((l) => ({ id: l.cid, name: l.name, wipLimit: l.wipLimit ?? null, staleDays: l.staleDays ?? null }))) } : null;
    return {
      status: "ok" as const,
      board: { name: board.name, icon: board.icon ?? null },
      guide,
      showPeople: link.showPeople,
      lists: ordered.map((l) => ({ id: l.cid, name: l.name })),
      tasks: tasks.map((t) => {
        const items = t.checklists.flatMap((c) => c.items);
        return {
          id: t.cid,
          listId: t.listId,
          title: t.title,
          done: t.done,
          dueDate: t.dueDate ?? null,
          labels: t.labelIds.map((id) => labels.get(id)).filter((l): l is { name: string; tone: string } => !!l),
          checklist: items.length ? { done: items.filter((i) => i.done).length, total: items.length } : null,
          assignees: link.showPeople ? t.assigneeIds.map((id) => names.get(id) || "").filter(Boolean) : [],
        };
      }),
    };
  },
});

/** Counts a view: once per visitor session (the page sends a random id it keeps per tab session), with a ceiling per link. */
export const recordView = mutation({
  args: { token: v.string(), visitor: v.string() },
  handler: async (ctx, { token, visitor }) => {
    if (!/^[A-Za-z0-9_-]{8,64}$/.test(visitor)) return null;
    const found = await liveLink(ctx, token);
    if ("status" in found) return null;
    const { link } = found;
    const once = await limits.limit(ctx, "shareViewVisitor", { key: `${link._id}:${visitor}` });
    if (!once.ok) return null;
    const ceiling = await limits.limit(ctx, "shareViewLink", { key: link._id });
    if (!ceiling.ok) return null;
    await ctx.db.patch(link._id, { views: link.views + 1 });
    return null;
  },
});
