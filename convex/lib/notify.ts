import type { MutationCtx, QueryCtx } from "../_generated/server";
import { readPrefs } from "./prefs";
import type { Doc, Id } from "../_generated/dataModel";
import { internal } from "../_generated/api";

type NotificationDoc = Omit<Doc<"notifications">, "_id" | "_creationTime">;

/** Which notification kinds each email/push preference covers. */
export const NOTIFY_PREF: Record<string, string> = { mention: "mentions", comment: "comments", assigned: "assigned", deadline: "deadlines" };

export type UserPrefs = {
  notify?: Record<string, boolean>;
  email?: "instant" | "daily" | "off";
  push?: boolean;
};

/** A person's notification preferences (lib/prefs.ts). */
export async function prefsOf(ctx: QueryCtx, user: Doc<"users"> | null): Promise<UserPrefs> {
  if (!user) return {};
  return (await readPrefs(ctx, user._id, user)) as UserPrefs;
}

/**
 * The one way notifications are created. Besides the inbox row it fans out to the person's other
 * channels: a push to their browsers and iOS/Mac apps, and an email when they chose "email me each one"
 * (sent two minutes later, and skipped if they've read it in the app by then).
 */
export async function insertNotification(ctx: MutationCtx, doc: NotificationDoc) {
  await ctx.db.insert("notifications", doc);
  if (doc.read) return;
  const user = await ctx.db.get(doc.userId as Id<"users">);
  if (!user || user.deleted) return;
  const prefs = await prefsOf(ctx, user);
  const subs = await ctx.db.query("pushSubscriptions").withIndex("by_user", (q) => q.eq("userId", user._id)).take(1);
  const apple = subs.length ? [] : await ctx.db.query("apnsDevices").withIndex("by_user", (q) => q.eq("userId", user._id)).take(1);
  if ((subs.length || apple.length) && prefs.push !== false) await ctx.scheduler.runAfter(0, internal.pushNode.send, { cid: doc.cid });
  if (prefs.email === "instant" && doc.taskId) await ctx.scheduler.runAfter(2 * 60_000, internal.emails.sendNotification, { cid: doc.cid });
}
