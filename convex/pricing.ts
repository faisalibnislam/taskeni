import { query } from "./_generated/server";
import { loadCatalog, publicCatalog } from "./lib/catalog";
import { getAnnouncement } from "./lib/settings";
import { v } from "convex/values";

/*
 * Public, signed-out reads: the live price list (pricing page, app billing) and the announcement
 * banner. Nothing here is private: it's what the website shows.
 */

export const current = query({
  args: {},
  handler: async (ctx) => publicCatalog(await loadCatalog(ctx)),
});

export const announcement = query({
  args: { now: v.number() },
  handler: async (ctx, { now }) => await getAnnouncement(ctx, now),
});
