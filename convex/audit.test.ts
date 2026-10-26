// @vitest-environment edge-runtime
/// <reference types="vite/client" />
/*
 * Workspace audit log: what gets recorded (on every plan), who can read it (owners and admins on
 * Business), filters, naming people at read time, and the one-year prune.
 */
import { convexTest } from "convex-test";
import { describe, expect, test } from "vitest";
import rateLimiterTest from "@convex-dev/rate-limiter/test";
import mcpTest from "@convex-dev/mcp/test";
import presenceTest from "@convex-dev/presence/test";
import { api, internal } from "./_generated/api";
import schema from "./schema";
import { describeAudit } from "../src/shared/audit";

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
    const userId = await ctx.db.insert("users", { name, email: name.toLowerCase().replace(/\s+/g, ".") + "@taskeni.test" });
    const sessionId = await ctx.db.insert("authSessions", { userId, expirationTime: Date.now() + 86400e3 });
    return { userId, sessionId };
  });
  return { userId, as: t.withIdentity({ subject: `${userId}|${sessionId}` }) };
}
type Person = Awaited<ReturnType<typeof person>>;
type Op = { c: string; id: string; op: "put" | "del"; f?: Record<string, unknown> };
const apply = (who: Person, ops: Op[]) => who.as.mutation(api.sync.apply, { ops: ops as never });
const page = { numItems: 100, cursor: null };

async function setup(plan: "free" | "pro" | "business" = "business") {
  const t = makeT();
  const owner = await person(t, "Dana Reyes");
  const member = await person(t, "Priya Shah");
  await apply(owner, [
    { c: "workspaces", id: "ws_a", op: "put", f: { name: "Team", timezone: "UTC" } },
    { c: "boards", id: "b_a", op: "put", f: { wsId: "ws_a", name: "Sprint", visibility: "workspace", memberIds: [owner.userId], labels: [], listOrder: ["l_todo"] } },
    { c: "lists", id: "l_todo", op: "put", f: { boardId: "b_a", name: "To do", order: 0 } },
  ]);
  await t.run(async (ctx) => {
    await ctx.db.insert("members", { wsId: "ws_a", userId: member.userId, role: "member", joinedAt: Date.now() });
    const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", "ws_a")).unique();
    await ctx.db.patch(ws!._id, { plan });
  });
  return { t, owner, member };
}

const rows = (t: T) => t.run((ctx) => ctx.db.query("auditLog").withIndex("by_ws_and_at", (q) => q.eq("wsId", "ws_a")).collect());
const actions = async (t: T) => (await rows(t)).map((r) => r.action);

describe("recording", () => {
  test("workspace, board, member, invitation and task changes each leave one entry", async () => {
    const { t, owner, member } = await setup("free");
    await apply(owner, [
      { c: "workspaces", id: "ws_a", op: "put", f: { name: "Team HQ" } },
      { c: "boards", id: "b_a", op: "put", f: { name: "Sprint 12" } },
      { c: "boards", id: "b_a", op: "put", f: { visibility: "private", memberIds: [owner.userId, member.userId] } },
      { c: "members", id: `ws_a:${member.userId}`, op: "put", f: { role: "admin" } },
      { c: "invitations", id: "inv_1", op: "put", f: { wsId: "ws_a", email: "Lena@Example.com", role: "guest" } },
      { c: "invitations", id: "inv_1", op: "put", f: { status: "revoked" } },
      { c: "tasks", id: "t_1", op: "put", f: { boardId: "b_a", listId: "l_todo", order: 0, title: "Ship it", assigneeIds: [], labelIds: [], checklists: [], attachments: [], followers: [], done: false } },
      { c: "tasks", id: "t_1", op: "del" },
    ]);
    expect(await actions(t)).toEqual([
      "workspace.created", "board.created", "workspace.settings_changed", "board.renamed", "board.visibility_changed", "board.access_changed",
      "member.role_changed", "invitation.sent", "invitation.revoked", "task.trashed",
    ]);
    const all = await rows(t);
    const role = all.find((r) => r.action === "member.role_changed")!;
    expect(role).toMatchObject({ actorId: owner.userId, targetId: member.userId, area: "members", source: "app", meta: { from: "member", to: "admin" } });
    expect(all.find((r) => r.action === "board.access_changed")!.meta).toEqual({ added: [member.userId], removed: [] });
    expect(all.find((r) => r.action === "invitation.sent")!.targetName).toBe("lena@example.com");
    expect(all.find((r) => r.action === "workspace.settings_changed")!.meta).toEqual({ changes: [{ field: "name", from: "Team", to: "Team HQ" }] });
  });

  test("saving a field to the value it already has records nothing", async () => {
    const { t, owner } = await setup();
    const before = (await rows(t)).length;
    await apply(owner, [{ c: "boards", id: "b_a", op: "put", f: { name: "Sprint", archived: false, listOrder: ["l_todo"] } }]);
    expect((await rows(t)).length).toBe(before);
  });

  test("removing, leaving, and ownership transfer", async () => {
    const { t, owner, member } = await setup();
    const third = await person(t, "Omar Haddad");
    await t.run((ctx) => ctx.db.insert("members", { wsId: "ws_a", userId: third.userId, role: "member", joinedAt: Date.now() }));
    await apply(third, [{ c: "members", id: `ws_a:${third.userId}`, op: "del" }]);
    await apply(owner, [{ c: "workspaces", id: "ws_a", op: "put", f: { ownerId: member.userId } }]);
    await apply(member, [{ c: "members", id: `ws_a:${owner.userId}`, op: "del" }]);
    const all = await rows(t);
    expect(all.find((r) => r.action === "member.left")).toMatchObject({ actorId: third.userId, targetId: third.userId });
    expect(all.find((r) => r.action === "workspace.ownership_transferred")).toMatchObject({ actorId: owner.userId, targetId: member.userId });
    expect(all.find((r) => r.action === "member.removed")).toMatchObject({ actorId: member.userId, targetId: owner.userId, meta: { role: "admin" } });
  });

  test("API tokens and webhooks", async () => {
    const { t, owner } = await setup();
    await owner.as.mutation(api.rest.createToken, { wsId: "ws_a", name: "Zapier", scope: "write" });
    const tok = await t.run((ctx) => ctx.db.query("apiTokens").withIndex("by_user", (q) => q.eq("userId", owner.userId)).first());
    await owner.as.mutation(api.rest.revokeToken, { id: tok!._id });
    const { id } = await owner.as.mutation(api.webhooks.create, { wsId: "ws_a", url: "https://hooks.example.com/x", events: ["task.created"] });
    await owner.as.mutation(api.webhooks.update, { id, active: false });
    await owner.as.mutation(api.webhooks.remove, { id });
    const all = (await rows(t)).filter((r) => r.area === "integrations");
    expect(all.map((r) => r.action)).toEqual(["api_token.created", "api_token.revoked", "webhook.created", "webhook.updated", "webhook.deleted"]);
    expect(all[0]).toMatchObject({ targetName: "Zapier", meta: { scope: "write" } });
    expect(all[3].meta).toEqual({ active: false });
  });

  test("plan changes made by Taskeni have no person", async () => {
    const { t } = await setup("free");
    await t.mutation(internal.plans.setPlan, { wsId: "ws_a", plan: "business" });
    const row = (await rows(t)).find((r) => r.action === "plan.changed")!;
    expect(row).toMatchObject({ actorId: null, source: "operator", area: "billing", meta: { from: "free", to: "business" } });
  });

  test("deleting the workspace deletes its log", async () => {
    const { t, owner } = await setup();
    await apply(owner, [{ c: "workspaces", id: "ws_a", op: "del" }]);
    expect(await rows(t)).toEqual([]);
  });
});

describe("reading", () => {
  test("only Business workspaces can read it", async () => {
    for (const plan of ["free", "pro"] as const) {
      const { owner } = await setup(plan);
      await expect(owner.as.query(api.audit.list, { wsId: "ws_a", paginationOpts: page })).rejects.toThrow(/part of the Business plan/);
    }
  });

  test("only owners and admins can read it", async () => {
    const { member } = await setup();
    await expect(member.as.query(api.audit.list, { wsId: "ws_a", paginationOpts: page })).rejects.toThrow();
  });

  test("newest first, filtered by area and person, with people named", async () => {
    const { t, owner, member } = await setup();
    await apply(owner, [{ c: "members", id: `ws_a:${member.userId}`, op: "put", f: { role: "admin" } }]);
    await apply(member, [{ c: "boards", id: "b_b", op: "put", f: { wsId: "ws_a", name: "Launch", visibility: "workspace", memberIds: [member.userId], labels: [], listOrder: [] } }]);
    const all = await owner.as.query(api.audit.list, { wsId: "ws_a", paginationOpts: page });
    expect(all.page[0].action).toBe("board.created");
    const people = await owner.as.query(api.audit.list, { wsId: "ws_a", area: "members", paginationOpts: page });
    expect(people.page.map((r) => r.action)).toEqual(["member.role_changed"]);
    expect(describeAudit(people.page[0], (id) => (id ? people.page[0].names[id] : "") ?? "")).toBe("changed Priya Shah’s role from Member to Admin");
    const byPriya = await owner.as.query(api.audit.list, { wsId: "ws_a", actorId: member.userId, paginationOpts: page });
    expect(byPriya.page.map((r) => r.action)).toEqual(["board.created"]);
    const both = await owner.as.query(api.audit.list, { wsId: "ws_a", actorId: owner.userId, area: "members", paginationOpts: page });
    expect(both.page.map((r) => r.action)).toEqual(["member.role_changed"]);
    expect((await owner.as.query(api.audit.exportRows, { wsId: "ws_a" })).length).toBe(all.page.length);
  });

  test("an erased account reads as Deleted user", async () => {
    const { t, owner, member } = await setup();
    await apply(member, [{ c: "boards", id: "b_b", op: "put", f: { wsId: "ws_a", name: "Launch", visibility: "workspace", memberIds: [member.userId], labels: [], listOrder: [] } }]);
    await t.run((ctx) => ctx.db.replace(member.userId, { name: "Deleted user", deleted: true, color: "gray" }));
    const res = await owner.as.query(api.audit.list, { wsId: "ws_a", actorId: member.userId, paginationOpts: page });
    expect(res.page[0].names[member.userId]).toBe("Deleted user");
  });
});

test("entries older than a year are pruned", async () => {
  const { t } = await setup();
  await t.run((ctx) => ctx.db.insert("auditLog", { wsId: "ws_a", at: Date.now() - 400 * 86400e3, actorId: null, action: "plan.changed", area: "billing", meta: { from: "free", to: "pro" } }));
  const before = (await rows(t)).length;
  await t.mutation(internal.audit.prune, {});
  const after = await rows(t);
  expect(after.length).toBe(before - 1);
  expect(after.every((r) => r.at > Date.now() - 365 * 86400e3)).toBe(true);
});
