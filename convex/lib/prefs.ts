import type { Doc, Id } from "../_generated/dataModel";
import type { MutationCtx, QueryCtx } from "../_generated/server";

/*
 * A person's preferences (theme, sidebar, notification choices, and which tasks they've seen) used
 * to live on their `users` document. Every query that checks who is signed in reads that document,
 * so opening a task (which records it as seen) re-ran and re-sent every workspace subscription, and
 * every teammate's bootstrap. They live in `userPrefs` now; `users.prefs` is the fallback for people
 * who haven't changed a preference since. It is left as it was on the first write (not cleared):
 * clearing it would rewrite the user document once more, and an app version from before the move,
 * still open somewhere, reads its preferences from there and would otherwise see none and save
 * that back.
 */
export type Prefs = Record<string, unknown>;

async function prefsRow(ctx: QueryCtx, userId: Id<"users">) {
  return await ctx.db.query("userPrefs").withIndex("by_user", (q) => q.eq("userId", userId)).unique();
}

/** The person's preferences ({} when they have none). Pass `user` when it's already loaded. */
export async function readPrefs(ctx: QueryCtx, userId: Id<"users">, user?: Doc<"users"> | null): Promise<Prefs> {
  const row = await prefsRow(ctx, userId);
  if (row) return (row.prefs ?? {}) as Prefs;
  const u = user === undefined ? await ctx.db.get(userId) : user;
  return ((u?.prefs as Prefs | undefined) ?? {}) as Prefs;
}

export async function writePrefs(ctx: MutationCtx, userId: Id<"users">, prefs: Prefs): Promise<void> {
  const row = await prefsRow(ctx, userId);
  if (row) await ctx.db.patch(row._id, { prefs });
  else await ctx.db.insert("userPrefs", { userId, prefs });
}
