// @vitest-environment edge-runtime
/// <reference types="vite/client" />
import { convexTest } from "convex-test";
import { afterEach, beforeEach, describe, expect, test, vi } from "vitest";
import rateLimiterTest from "@convex-dev/rate-limiter/test";
import mcpTest from "@convex-dev/mcp/test";
import presenceTest from "@convex-dev/presence/test";
import { api } from "./_generated/api";
import type { Id } from "./_generated/dataModel";
import schema from "./schema";

const modules = import.meta.glob("./**/*.ts");

function makeT() {
  const t = convexTest(schema, modules);
  rateLimiterTest.register(t);
  mcpTest.register(t);
  presenceTest.register(t);
  return t;
}
type T = ReturnType<typeof makeT>;

async function person(t: T, name: string) {
  const { userId, sessionId } = await t.run(async (ctx) => {
    const userId = await ctx.db.insert("users", { name, email: name.toLowerCase() + "@taskeni.test" });
    const sessionId = await ctx.db.insert("authSessions", { userId, expirationTime: Date.now() + 86400e3 });
    await ctx.db.insert("authRefreshTokens", { sessionId, expirationTime: Date.now() + 86400e3 });
    return { userId, sessionId };
  });
  return { userId, sessionId, as: t.withIdentity({ subject: `${userId}|${sessionId}` }) };
}

/** An admin: on ADMIN_EMAILS, with two-step verification on and passed for this session. */
async function admin(t: T) {
  const a = await person(t, "Admin");
  await t.run(async (ctx) => {
    await ctx.db.insert("userSecrets", { userId: a.userId, totpSecret: "JBSWY3DPEHPK3PXP", totpEnabledAt: Date.now(), backupCodes: ["secret-hash"] });
    await ctx.db.insert("sessionMfa", { sessionId: a.sessionId, verifiedAt: Date.now() });
  });
  return a;
}

/** Admin, plus Dana who owns ws_a with Priya (member) and Sam (guest). */
async function setup() {
  const t = makeT();
  const boss = await admin(t);
  const owner = await person(t, "Dana");
  const member = await person(t, "Priya");
  const guest = await person(t, "Sam");
  await owner.as.mutation(api.sync.apply, { ops: [{ c: "workspaces", id: "ws_a", op: "put", f: { name: "Team", timezone: "UTC" } }] as never });
  await t.run(async (ctx) => {
    await ctx.db.insert("members", { wsId: "ws_a", userId: member.userId, role: "member", joinedAt: Date.now() });
    await ctx.db.insert("members", { wsId: "ws_a", userId: guest.userId, role: "guest", joinedAt: Date.now() });
  });
  return { t, boss, owner, member, guest };
}

const ws = (t: T, cid = "ws_a") => t.run((ctx) => ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", cid)).unique());
const auditRows = (t: T) => t.run((ctx) => ctx.db.query("adminAudit").withIndex("by_at").order("desc").take(50));
const sessionsOf = (t: T, userId: Id<"users">) => t.run((ctx) => ctx.db.query("authSessions").withIndex("userId", (q) => q.eq("userId", userId)).take(10));
const page = { numItems: 25, cursor: null };

beforeEach(() => {
  vi.stubEnv("ADMIN_EMAILS", "admin@taskeni.test");
});
afterEach(() => {
  vi.unstubAllEnvs();
});

describe("who can use it", () => {
  test("people who aren't admins, admins without 2FA and admins who haven't passed 2FA this session are refused", async () => {
    const { t, member } = await setup();
    await expect(member.as.query(api.admin.users.list, { paginationOpts: page, filter: "all" })).rejects.toThrow(/Not found/);
    await expect(member.as.query(api.admin.workspaces.get, { cid: "ws_a", now: Date.now() })).rejects.toThrow(/Not found/);
    await expect(member.as.mutation(api.admin.workspaces.adjustCredits, { cid: "ws_a", amount: 100, reason: "x" })).rejects.toThrow(/Not found/);

    vi.stubEnv("ADMIN_EMAILS", "admin@taskeni.test,priya@taskeni.test");
    await expect(member.as.query(api.admin.users.list, { paginationOpts: page, filter: "all" })).rejects.toThrow(/two-step/);
    await t.run(async (ctx) => {
      await ctx.db.insert("userSecrets", { userId: member.userId, totpSecret: "JBSWY3DPEHPK3PXP", totpEnabledAt: Date.now() });
    });
    await expect(member.as.query(api.admin.users.list, { paginationOpts: page, filter: "all" })).rejects.toThrow(/Not found/);
  });

  test("an admin sees people and workspaces, without secrets or task contents", async () => {
    const { boss, owner } = await setup();
    await owner.as.mutation(api.sync.apply, {
      ops: [
        { c: "boards", id: "b_1", op: "put", f: { wsId: "ws_a", name: "Launch", visibility: "workspace", memberIds: [], labels: [], listOrder: ["l_1"] } },
        { c: "lists", id: "l_1", op: "put", f: { wsId: "ws_a", boardId: "b_1", name: "To do" } },
        { c: "tasks", id: "t_1", op: "put", f: { wsId: "ws_a", boardId: "b_1", listId: "l_1", order: 1, title: "Top secret plan", description: "Hidden words" } },
      ] as never,
    });
    const users = await boss.as.query(api.admin.users.list, { paginationOpts: page, filter: "all" });
    expect(users.page.map((u) => u.email)).toEqual(["sam@taskeni.test", "priya@taskeni.test", "dana@taskeni.test", "admin@taskeni.test"]);
    expect((await boss.as.query(api.admin.users.list, { paginationOpts: page, filter: "twoFactor" })).page.map((u) => u.email)).toEqual(["admin@taskeni.test"]);
    expect((await boss.as.query(api.admin.users.search, { text: "pri" })).map((u) => u.email)).toEqual(["priya@taskeni.test"]);
    expect((await boss.as.query(api.admin.users.search, { text: "dana@" })).map((u) => u.email)).toEqual(["dana@taskeni.test"]);

    const me = await boss.as.query(api.admin.users.get, { userId: boss.userId });
    expect(me?.isMe).toBe(true);
    expect(me?.twoFactorSince).not.toBeNull();
    expect(JSON.stringify(me)).not.toMatch(/JBSWY3DPEHPK3PXP|secret-hash/);
    expect(await boss.as.query(api.admin.users.get, { userId: "not-an-id" })).toBeNull();

    const detail = await boss.as.query(api.admin.workspaces.get, { cid: "ws_a", now: Date.now() });
    expect(detail?.counts).toMatchObject({ boards: 1, tasks: 1, members: 2, guests: 1 });
    expect(detail?.members.map((m) => m.role)).toEqual(["owner", "member", "guest"]);
    expect(JSON.stringify(detail)).not.toMatch(/Top secret|Hidden words/);
    const rows = await boss.as.query(api.admin.workspaces.list, { paginationOpts: page });
    expect(rows.page[0]).toMatchObject({ name: "Team", ownerEmail: "dana@taskeni.test", members: 2, guests: 1, plan: "free" });
  });
});

describe("users", () => {
  test("suspending signs them out everywhere, revokes tokens and blocks them until lifted", async () => {
    const { t, boss, member } = await setup();
    const tokenId = await t.run((ctx) => ctx.db.insert("apiTokens", { userId: member.userId, wsId: "ws_a", name: "CLI", hash: "h", prefix: "tk_abc", scope: "write", createdAt: Date.now() }));
    expect(await member.as.query(api.billing.status, { wsId: "ws_a" })).toBeTruthy();

    await expect(boss.as.mutation(api.admin.users.suspend, { userId: member.userId, reason: "  " })).rejects.toThrow(/reason/);
    await boss.as.mutation(api.admin.users.suspend, { userId: member.userId, reason: "Spam" });

    expect(await sessionsOf(t, member.userId)).toHaveLength(0);
    expect(await t.run((ctx) => ctx.db.query("authRefreshTokens").withIndex("sessionId", (q) => q.eq("sessionId", member.sessionId)).take(5))).toHaveLength(0);
    expect((await t.run((ctx) => ctx.db.get(tokenId)))?.revokedAt).toBeTruthy();
    await expect(member.as.query(api.billing.status, { wsId: "ws_a" })).rejects.toThrow(/Sign in/);
    const detail = await boss.as.query(api.admin.users.get, { userId: member.userId });
    expect(detail).toMatchObject({ status: "suspended", suspendedReason: "Spam", sessions: 0 });
    expect((await auditRows(t))[0]).toMatchObject({ action: "user.suspend", target: member.userId, adminEmail: "admin@taskeni.test" });
    expect((await boss.as.query(api.admin.users.list, { paginationOpts: page, filter: "suspended" })).page.map((u) => u.email)).toEqual(["priya@taskeni.test"]);

    await boss.as.mutation(api.admin.users.unsuspend, { userId: member.userId });
    // Their old sessions were ended; after unsuspending they sign in again with a new one.
    await expect(member.as.query(api.billing.status, { wsId: "ws_a" })).rejects.toThrow(/Sign in/);
    const fresh = await t.run((ctx) => ctx.db.insert("authSessions", { userId: member.userId, expirationTime: Date.now() + 86400e3 }));
    expect(await t.withIdentity({ subject: `${member.userId}|${fresh}` }).query(api.billing.status, { wsId: "ws_a" })).toBeTruthy();
    expect((await auditRows(t))[0].action).toBe("user.unsuspend");
  });

  test("an admin can't suspend, sign out or delete themselves", async () => {
    const { t, boss } = await setup();
    await expect(boss.as.mutation(api.admin.users.suspend, { userId: boss.userId, reason: "oops" })).rejects.toThrow(/your own account/);
    await expect(boss.as.mutation(api.admin.users.deleteUser, { userId: boss.userId, confirm: "admin@taskeni.test" })).rejects.toThrow(/your own account/);
    await expect(boss.as.mutation(api.admin.users.signOutEverywhere, { userId: boss.userId })).rejects.toThrow(/your own account/);
    expect(await sessionsOf(t, boss.userId)).toHaveLength(1);
    expect(await auditRows(t)).toHaveLength(0);
  });

  test("deleting refuses an owner whose workspace has other people, and removes a lone person with their workspace", async () => {
    const { t, boss, owner } = await setup();
    await expect(boss.as.mutation(api.admin.users.deleteUser, { userId: owner.userId, confirm: "dana@taskeni.test" })).rejects.toThrow(/They own Team/);
    expect((await boss.as.query(api.admin.users.get, { userId: owner.userId }))?.blockingWorkspaces).toEqual([{ cid: "ws_a", name: "Team" }]);

    const solo = await person(t, "Lee");
    await solo.as.mutation(api.sync.apply, { ops: [{ c: "workspaces", id: "ws_lee", op: "put", f: { name: "Lee's", timezone: "UTC" } }] as never });
    await expect(boss.as.mutation(api.admin.users.deleteUser, { userId: solo.userId, confirm: "someone@else" })).rejects.toThrow(/doesn't match/);
    await boss.as.mutation(api.admin.users.deleteUser, { userId: solo.userId, confirm: "LEE@taskeni.test" });
    expect(await ws(t, "ws_lee")).toBeNull();
    expect(await sessionsOf(t, solo.userId)).toHaveLength(0);
    expect(await t.run((ctx) => ctx.db.get(solo.userId))).toMatchObject({ name: "Deleted user", deleted: true });
    expect((await auditRows(t))[0]).toMatchObject({ action: "user.delete", target: solo.userId });
    expect((await boss.as.query(api.admin.users.get, { userId: solo.userId }))?.status).toBe("deleted");
  });

  test("marking an email verified and revoking tokens are audit-logged", async () => {
    const { t, boss, member } = await setup();
    await boss.as.mutation(api.admin.users.markEmailVerified, { userId: member.userId });
    expect((await t.run((ctx) => ctx.db.get(member.userId)))?.emailVerificationTime).toBeTruthy();
    await t.run((ctx) => ctx.db.insert("apiTokens", { userId: member.userId, wsId: "ws_a", name: "Phone", hash: "h2", prefix: "tk_def", scope: "write", createdAt: Date.now(), deviceId: "device-1234", platform: "ios" }));
    expect(await boss.as.mutation(api.admin.users.revokeTokens, { userId: member.userId })).toBe(1);
    const actions = (await auditRows(t)).map((r) => r.action);
    expect(actions).toEqual(["user.tokens.revoke", "user.verify"]);
    const detail = await boss.as.query(api.admin.users.get, { userId: member.userId });
    expect(detail?.tokens[0]).toMatchObject({ platform: "ios", deviceId: "device-1234" });
    expect(detail?.tokens[0].revokedAt).toBeTruthy();
    expect(JSON.stringify(detail)).not.toMatch(/"h2"|tk_def/);
  });
});

describe("workspaces", () => {
  test("a complimentary plan is refused while a Polar subscription is live", async () => {
    const { t, boss } = await setup();
    await boss.as.mutation(api.admin.workspaces.setPlan, { cid: "ws_a", plan: "pro" });
    expect((await ws(t))?.plan).toBe("pro");
    expect((await auditRows(t))[0]).toMatchObject({ action: "workspace.plan", target: "ws_a" });

    const w = (await ws(t))!;
    await t.run((ctx) => ctx.db.patch(w._id, { plan: "business", billing: { subscriptionId: "sub_1", status: "active", plan: "business", interval: "month" } }));
    await expect(boss.as.mutation(api.admin.workspaces.setPlan, { cid: "ws_a", plan: "free" })).rejects.toThrow(/Billing instead/);
    expect((await ws(t))?.plan).toBe("business");
    expect((await boss.as.query(api.admin.workspaces.list, { paginationOpts: page, paying: true })).page.map((r) => r.cid)).toEqual(["ws_a"]);
    expect((await boss.as.query(api.admin.workspaces.list, { paginationOpts: page, plan: "free" })).page).toHaveLength(0);

    await boss.as.mutation(api.admin.workspaces.cancelSubscription, { cid: "ws_a" });
    const scheduled = await t.run((ctx) => ctx.db.system.query("_scheduled_functions").take(20));
    expect(scheduled.some((s) => s.name.includes("billing") && s.name.includes("revoke"))).toBe(true);
    expect((await auditRows(t))[0].action).toBe("workspace.subscription.cancel");
  });

  test("granting and removing credits is audited and never goes below zero", async () => {
    const { t, boss } = await setup();
    await expect(boss.as.mutation(api.admin.workspaces.adjustCredits, { cid: "ws_a", amount: 500, reason: "" })).rejects.toThrow(/reason/);
    await expect(boss.as.mutation(api.admin.workspaces.adjustCredits, { cid: "ws_a", amount: 1.5, reason: "x" })).rejects.toThrow(/whole number/);
    expect(await boss.as.mutation(api.admin.workspaces.adjustCredits, { cid: "ws_a", amount: 1000, reason: "Outage goodwill" })).toBe(1000);
    expect((await ws(t))?.aiTopupCredits).toBe(1000);
    const [grant] = await auditRows(t);
    expect(grant).toMatchObject({ action: "workspace.credits.grant", target: "ws_a", adminEmail: "admin@taskeni.test" });
    expect(grant.detail).toContain("Outage goodwill");
    expect(await boss.as.mutation(api.admin.workspaces.adjustCredits, { cid: "ws_a", amount: -5000, reason: "Mistake" })).toBe(0);
    expect((await auditRows(t))[0].action).toBe("workspace.credits.remove");
    expect((await boss.as.query(api.admin.workspaces.get, { cid: "ws_a", now: Date.now() }))?.ai.topup).toBe(0);
  });

  test("deleting needs the exact name and removes the workspace and memberships", async () => {
    const { t, boss, member } = await setup();
    await expect(boss.as.mutation(api.admin.workspaces.remove, { cid: "ws_a", confirmName: "team" })).rejects.toThrow(/doesn't match/);
    await boss.as.mutation(api.admin.workspaces.remove, { cid: "ws_a", confirmName: "Team" });
    expect(await ws(t)).toBeNull();
    expect(await t.run((ctx) => ctx.db.query("members").withIndex("by_ws", (q) => q.eq("wsId", "ws_a")).take(5))).toHaveLength(0);
    expect((await boss.as.query(api.admin.users.get, { userId: member.userId }))?.workspaces).toHaveLength(0);
    expect((await auditRows(t))[0]).toMatchObject({ action: "workspace.delete", target: "ws_a" });
  });
});
