import type { QueryCtx } from "../_generated/server";

/*
 * Switches and the announcement banner, set in the admin panel (appSettings). Missing rows mean
 * the defaults below, so a fresh deployment behaves normally.
 */

export const FLAG_DEFAULTS = {
  signups: true, // new accounts can be created
  ai: true, // AI helpers, the assistant and smart search can call the model (workspaces still opt in)
  emailToTask: true, // mail to board addresses becomes tasks
  checkout: true, // new checkouts and credit packs can be bought (existing plans keep working)
};
export type Flags = typeof FLAG_DEFAULTS;
export type FlagKey = keyof Flags;

export const FLAG_INFO: Record<FlagKey, { label: string; description: string }> = {
  signups: { label: "Sign-ups", description: "New people can create an account. Invitations still work for existing accounts." },
  ai: { label: "Keni AI", description: "Keni AI (the panel, helpers and Keni AI search) can call the model. Off stops every Keni AI call at once." },
  emailToTask: { label: "Email to task", description: "Mail sent to board addresses becomes tasks. Off drops new mail." },
  checkout: { label: "Checkout", description: "People can start new plans and buy Keni AI credits. Existing subscriptions keep working." },
};

export async function getFlags(ctx: QueryCtx): Promise<Flags> {
  const row = await ctx.db.query("appSettings").withIndex("by_key", (q) => q.eq("key", "flags")).unique();
  const saved = (row?.value ?? {}) as Partial<Record<string, unknown>>;
  const out = { ...FLAG_DEFAULTS };
  for (const k of Object.keys(FLAG_DEFAULTS) as FlagKey[]) if (typeof saved[k] === "boolean") out[k] = saved[k] as boolean;
  return out;
}

export type Announcement = { text: string; tone: "info" | "warning"; link?: string; until?: number } | null;

export async function getAnnouncement(ctx: QueryCtx, now: number): Promise<Announcement> {
  const row = await ctx.db.query("appSettings").withIndex("by_key", (q) => q.eq("key", "announcement")).unique();
  const a = row?.value as Announcement;
  if (!a || !a.text) return null;
  if (a.until && a.until < now) return null;
  return a;
}
