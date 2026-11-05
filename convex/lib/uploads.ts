import type { MutationCtx, QueryCtx } from "../_generated/server";
import type { Doc, Id } from "../_generated/dataModel";
import { canSeeBoardWith } from "../../src/shared/core";
import { boardByCid, roleIn } from "./viewer";

/*
 * Which workspace a stored file belongs to (the `uploads` table), so a task can only point at a
 * file of its own workspace. Without this, anyone who learned a storage id (an old export file, a
 * former teammate) could attach another workspace's file to their own task and get a link to it.
 *
 *  - The app uploads with account.generateUploadUrl and then saves the attachment. The first
 *    workspace to attach a fresh upload (made in the last CLAIM_WINDOW) claims it; files older
 *    than that can only be attached in the workspace that already owns them.
 *  - Files the server stores or accepts itself (request forms, email-to-task) are recorded with
 *    recordUpload as they arrive.
 *  - Copies (duplicate, templates, copy to another board) reuse the storage id within the same
 *    workspace, so they pass. A Taskeni export never carries storage ids: importing one back into
 *    the same workspace names the original task and attachment (`from`), and the server looks the
 *    file up there (resolveFrom), checking the importer can see that task's board.
 *  - migrations.backfillUploads records files attached before this table existed.
 */

export const CLAIM_WINDOW = 3600e3;

export type CleanAttachment = Omit<Doc<"tasks">["attachments"][number], "storageId"> & {
  storageId?: Id<"_storage">;
  from?: { taskId: string; attachmentId: string };
};

export const uploadOf = (ctx: QueryCtx, storageId: Id<"_storage">) =>
  ctx.db.query("uploads").withIndex("by_storageId", (q) => q.eq("storageId", storageId)).unique();

/** Records a file as this workspace's (server-side arrivals, backfill). Never moves one between workspaces. */
export async function recordUpload(ctx: MutationCtx, storageId: Id<"_storage">, wsId: string, uploaderId?: string) {
  const row = await uploadOf(ctx, storageId);
  if (row) return row.wsId === wsId;
  await ctx.db.insert("uploads", { storageId, wsId, uploaderId, at: Date.now() });
  return true;
}

/**
 * May a task in `wsId` point at this file? Yes when the workspace owns it, or when it's a fresh
 * upload nobody has claimed (then this workspace claims it).
 */
export async function claimUpload(ctx: MutationCtx, storageId: Id<"_storage">, wsId: string, uploaderId?: string) {
  const row = await uploadOf(ctx, storageId);
  if (row) return row.wsId === wsId;
  const meta = await ctx.db.system.get("_storage", storageId);
  if (!meta || Date.now() - meta._creationTime > CLAIM_WINDOW) return false;
  await ctx.db.insert("uploads", { storageId, wsId, uploaderId, at: Date.now() });
  return true;
}

/** An attachment imported from an export of this workspace: the file of the original attachment, if the importer may see it. */
async function resolveFrom(ctx: MutationCtx, wsId: string, userId: Id<"users">, from: { taskId: string; attachmentId: string }) {
  const src = await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", from.taskId)).unique();
  if (!src || src.wsId !== wsId) return null;
  const att = src.attachments.find((a) => a.id === from.attachmentId);
  if (!att?.storageId) return null;
  const board = await boardByCid(ctx, src.boardId);
  if (!board || !canSeeBoardWith(board, await roleIn(ctx, wsId, userId), userId)) return null;
  // It's on a task of this workspace, so it's this workspace's (a file attached before `uploads` existed too).
  if (!(await recordUpload(ctx, att.storageId, wsId))) return null;
  return att.storageId;
}

/**
 * The attachments a task in `wsId` may keep: ones it already had, files this workspace owns or
 * claims, and imported ones whose original it can find. Anything else is dropped.
 */
export async function vetAttachments(ctx: MutationCtx, wsId: string, userId: Id<"users">, before: Doc<"tasks">["attachments"], next: CleanAttachment[]) {
  const had = new Set(before.map((a) => a.storageId).filter(Boolean));
  const out: Doc<"tasks">["attachments"] = [];
  for (const a of next) {
    const { from, ...rest } = a;
    let storageId = rest.storageId;
    if (!storageId && from) storageId = (await resolveFrom(ctx, wsId, userId, from)) ?? undefined;
    else if (storageId && !had.has(storageId) && !(await claimUpload(ctx, storageId, wsId, userId))) storageId = undefined;
    if (storageId) out.push({ ...rest, storageId });
  }
  return out;
}

/** Every storage id inside a value (board and series templates keep attachments as plain JSON). */
export function storageIdsIn(x: unknown, out = new Set<string>()): Set<string> {
  if (Array.isArray(x)) for (const y of x) storageIdsIn(y, out);
  else if (x && typeof x === "object") {
    for (const [k, y] of Object.entries(x as Record<string, unknown>)) {
      if (k === "storageId" && typeof y === "string") out.add(y);
      else storageIdsIn(y, out);
    }
  }
  return out;
}
