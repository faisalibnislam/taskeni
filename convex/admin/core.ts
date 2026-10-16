import { v } from "convex/values";
import { paginationOptsValidator } from "convex/server";
import { query } from "../_generated/server";
import { adminAccess, requireAdmin } from "../lib/admin";

/*
 * The admin panel's gate and audit log. Every other admin module calls requireAdmin first.
 */

/** Whether I can open the admin panel, and why not (signed out, not on the list, 2FA). */
export const access = query({
  args: {},
  handler: async (ctx) => {
    const a = await adminAccess(ctx);
    return a.ok ? { ok: true as const, email: a.email, name: a.viewer.user.name ?? null } : { ok: false as const, reason: a.reason };
  },
});

/** Admin actions, newest first, optionally only one admin's or one target's. */
export const auditLog = query({
  args: { paginationOpts: paginationOptsValidator, target: v.optional(v.string()) },
  handler: async (ctx, { paginationOpts, target }) => {
    await requireAdmin(ctx);
    const page = await ctx.db.query("adminAudit").withIndex("by_at").order("desc").paginate(paginationOpts);
    return target ? { ...page, page: page.page.filter((r) => r.target === target) } : page;
  },
});
