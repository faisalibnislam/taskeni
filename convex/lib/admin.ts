import { ConvexError } from "convex/values";
import { env, type MutationCtx, type QueryCtx } from "../_generated/server";
import { getViewer, type Viewer } from "./viewer";

/*
 * Who may use the admin panel (/admin): people whose email is in ADMIN_EMAILS (comma-separated),
 * signed in with two-step verification on and passed for this session. Everything an admin
 * changes goes through `audit`, so the log shows who did what and when.
 */

type Ctx = QueryCtx | MutationCtx;

export function adminEmails() {
  return (env.ADMIN_EMAILS || "")
    .split(",")
    .map((e) => e.trim().toLowerCase())
    .filter(Boolean);
}

export type AdminAccess =
  | { ok: true; viewer: Viewer; email: string }
  | { ok: false; reason: "signed-out" | "not-admin" | "needs-2fa" | "needs-2fa-code" };

/** Whether the signed-in person may use the admin panel, and if not, why (for the panel's gate). */
export async function adminAccess(ctx: Ctx): Promise<AdminAccess> {
  const viewer = await getViewer(ctx);
  if (!viewer) return { ok: false, reason: "signed-out" };
  const email = (viewer.user.email || "").toLowerCase();
  if (!email || !adminEmails().includes(email) || viewer.user.suspendedAt) return { ok: false, reason: "not-admin" };
  const secrets = await ctx.db.query("userSecrets").withIndex("by_user", (q) => q.eq("userId", viewer.userId)).first();
  if (!secrets?.totpSecret || !secrets.totpEnabledAt) return { ok: false, reason: "needs-2fa" };
  if (viewer.mfaLocked) return { ok: false, reason: "needs-2fa-code" };
  return { ok: true, viewer, email };
}

/** The admin making this call; throws (without saying more) for anyone else. */
export async function requireAdmin(ctx: Ctx) {
  const a = await adminAccess(ctx);
  if (!a.ok) throw new ConvexError(a.reason === "needs-2fa" ? "Turn on two-step verification to use the admin panel." : "Not found.");
  return a;
}

/** Records an admin action. Call in the same mutation that makes the change. */
export async function audit(ctx: MutationCtx, admin: { viewer: Viewer; email: string }, action: string, target?: string, detail?: string) {
  await ctx.db.insert("adminAudit", {
    at: Date.now(),
    adminId: admin.viewer.userId,
    adminEmail: admin.email,
    action,
    target,
    detail: detail?.slice(0, 500),
  });
}
