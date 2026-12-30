import type { MutationCtx, QueryCtx } from "../_generated/server";
import type { Doc, Id } from "../_generated/dataModel";
import { roleIn } from "./viewer";
import { liveGrant } from "./connectedApps";
import { canSeeBoardWith, type Role } from "../../src/shared/core";

/*
 * Webhooks an API token registered for itself (POST /api/v1/webhooks). Such a webhook can do no
 * more than the person behind the token: it hears only about boards that person can see, and it
 * goes quiet as soon as the token is revoked or the person stops being an owner or admin. The same
 * goes for one a connected app registered ("Connect, Allow"), whose grant stands in for the token.
 * Webhooks added in Settings have no token and behave as they always have.
 */

type Ctx = QueryCtx | MutationCtx;

export type HookOwner = { userId: Id<"users">; role: Role };

/** Owners and admins manage webhooks, in Settings and by key. */
export const managesWebhooks = (role: Role | null) => role === "owner" || role === "admin";

/** Who a webhook acts for: "workspace" when added in Settings, the token's person, or null when it must stay quiet. */
export async function hookOwner(ctx: Ctx, h: Doc<"webhooks">): Promise<HookOwner | "workspace" | null> {
  if (h.grantId) {
    const userId = ctx.db.normalizeId("users", h.createdBy);
    const grant = userId && (await liveGrant(ctx, userId, h.grantId));
    return grant && grant.wsId === h.wsId && grant.scope === "write" ? await personFor(ctx, h.wsId, userId) : null;
  }
  if (!h.tokenId) return "workspace";
  const token = await ctx.db.get(h.tokenId);
  if (!token || token.revokedAt || token.wsId !== h.wsId) return null;
  return await personFor(ctx, h.wsId, token.userId);
}

async function personFor(ctx: Ctx, wsId: string, userId: Id<"users">): Promise<HookOwner | null> {
  const user = await ctx.db.get(userId);
  if (!user || user.deleted || user.suspendedAt) return null;
  const role = await roleIn(ctx, wsId, userId);
  return managesWebhooks(role) ? { userId, role: role! } : null;
}

export const hookSees = (owner: HookOwner | "workspace", board: Pick<Doc<"boards">, "wsId" | "visibility" | "memberIds"> | null) =>
  owner === "workspace" || (!!board && canSeeBoardWith(board, owner.role, owner.userId));

export async function deleteWebhook(ctx: MutationCtx, id: Id<"webhooks">) {
  const rows = await ctx.db.query("webhookDeliveries").withIndex("by_webhook", (q) => q.eq("webhookId", id)).take(1000);
  for (const r of rows) await ctx.db.delete(r._id);
  await ctx.db.delete(id);
}

/** The webhooks a token registered go with it. */
export async function dropTokenWebhooks(ctx: MutationCtx, token: Doc<"apiTokens"> | null) {
  if (!token) return;
  for (const h of await ctx.db.query("webhooks").withIndex("by_tokenId", (q) => q.eq("tokenId", token._id)).take(20)) await deleteWebhook(ctx, h._id);
}
