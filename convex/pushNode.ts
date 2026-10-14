"use node";
import webpush from "web-push";
import { v } from "convex/values";
import { env, internalAction } from "./_generated/server";
import { internal } from "./_generated/api";

/** Sends one notification to every browser the person allowed. Gone subscriptions are removed. */
export const send = internalAction({
  args: { cid: v.string() },
  handler: async (ctx, { cid }) => {
    if (!env.VAPID_PUBLIC_KEY || !env.VAPID_PRIVATE_KEY) return null;
    const d = await ctx.runQuery(internal.push.payloadFor, { cid });
    if (!d) return null;
    webpush.setVapidDetails(env.VAPID_SUBJECT || "mailto:hello@taskeni.app", env.VAPID_PUBLIC_KEY, env.VAPID_PRIVATE_KEY);
    const body = JSON.stringify(d.payload);
    for (const s of d.subs) {
      try {
        await webpush.sendNotification({ endpoint: s.endpoint, keys: s.keys }, body, { TTL: 3600, urgency: "normal" });
      } catch (e) {
        const code = (e as { statusCode?: number }).statusCode;
        if (code === 404 || code === 410) await ctx.runMutation(internal.push.dropSubscription, { id: s.id });
        else console.warn("push failed", code);
      }
    }
    return null;
  },
});
