// @vitest-environment edge-runtime
/// <reference types="vite/client" />
import { convexTest } from "convex-test";
import { describe, expect, test } from "vitest";
import { api, internal } from "./_generated/api";
import schema from "./schema";
import type { Id } from "./_generated/dataModel";

const modules = import.meta.glob("./**/*.ts");

/** A signed-in person: a users row, a session, and an identity in Convex Auth's "user|session" form. */
async function person(t: ReturnType<typeof convexTest>, name: string) {
  const { userId, sessionId } = await t.run(async (ctx) => {
    const userId = await ctx.db.insert("users", { name, email: name.toLowerCase() + "@taskeni.test" });
    const sessionId = await ctx.db.insert("authSessions", { userId, expirationTime: Date.now() + 86400e3 });
    return { userId, sessionId };
  });
  return { userId, as: t.withIdentity({ subject: `${userId}|${sessionId}` }) };
}

type Op = { c: string; id: string; op: "put" | "del"; f?: Record<string, unknown> };
const apply = (who: { as: ReturnType<ReturnType<typeof convexTest>["withIdentity"]> }, ops: Op[]) =>
  who.as.mutation(api.sync.apply, { ops: ops as never });

/** Owner with a workspace, one board, one list. */
async function setup() {
  const t = convexTest(schema, modules);
  const owner = await person(t, "Dana");
  await apply(owner, [
    { c: "workspaces", id: "ws_a", op: "put", f: { name: "Team", timezone: "UTC" } },
    { c: "boards", id: "b_a", op: "put", f: { wsId: "ws_a", name: "Sprint", visibility: "workspace", memberIds: [owner.userId], labels: [], listOrder: ["l_a"] } },
    { c: "lists", id: "l_a", op: "put", f: { boardId: "b_a", name: "To do", order: 0 } },
  ]);
  return { t, owner };
}

async function addMember(t: ReturnType<typeof convexTest>, userId: Id<"users">, role: "admin" | "member" | "guest" = "member") {
  await t.run((ctx) => ctx.db.insert("members", { wsId: "ws_a", userId, role, joinedAt: Date.now() }));
}

const task = (id: string, extra: Record<string, unknown> = {}): Op => ({
  c: "tasks", id, op: "put",
  f: { boardId: "b_a", listId: "l_a", order: 0, title: "Task " + id, assigneeIds: [], labelIds: [], checklists: [], attachments: [], followers: [], done: false, ...extra },
});

describe("workspaces and tasks", () => {
  test("creating a workspace makes the creator its owner", async () => {
    const { t, owner } = await setup();
    const members = await t.run((ctx) => ctx.db.query("members").collect());
    expect(members).toHaveLength(1);
    expect(members[0]).toMatchObject({ wsId: "ws_a", userId: owner.userId, role: "owner" });
  });

  test("the server assigns sequential task keys and the creator", async () => {
    const { t, owner } = await setup();
    await apply(owner, [task("t_1", { key: "TSK-999", createdBy: "someone-else" }), task("t_2")]);
    const rows = await t.run((ctx) => ctx.db.query("tasks").collect());
    expect(rows.map((r) => r.key).sort()).toEqual(["TSK-1", "TSK-2"]);
    expect(rows.every((r) => r.createdBy === owner.userId)).toBe(true);
  });

  test("people outside the workspace can't write to its boards", async () => {
    const { t } = await setup();
    const stranger = await person(t, "Eve");
    await expect(apply(stranger, [task("t_x")])).rejects.toThrow(/access|member/i);
    expect(await t.run((ctx) => ctx.db.query("tasks").collect())).toHaveLength(0);
  });

  test("private boards are hidden from members who weren't added", async () => {
    const { t, owner } = await setup();
    const member = await person(t, "Priya");
    await addMember(t, member.userId);
    await apply(owner, [
      { c: "boards", id: "b_secret", op: "put", f: { wsId: "ws_a", name: "Hiring", visibility: "private", memberIds: [owner.userId], labels: [], listOrder: [] } },
    ]);
    const seen = await member.as.query(api.app.workspaceCore, { wsId: "ws_a" });
    expect(seen?.boards.map((b) => b.id)).toEqual(["b_a"]);
    await expect(apply(member, [{ c: "lists", id: "l_s", op: "put", f: { boardId: "b_secret", name: "Applied" } }])).rejects.toThrow(/access/i);
  });

});

describe("comments", () => {
  test("authors are set by the server and only the author edits the text", async () => {
    const { t, owner } = await setup();
    const member = await person(t, "Priya");
    await addMember(t, member.userId);
    await apply(owner, [task("t_1")]);
    await apply(member, [{ c: "comments", id: "c_1", op: "put", f: { taskId: "t_1", body: "Looks good", authorId: owner.userId } }]);
    const c = await t.run((ctx) => ctx.db.query("comments").first());
    expect(c?.authorId).toBe(member.userId);

    await expect(apply(owner, [{ c: "comments", id: "c_1", op: "put", f: { body: "Rewritten" } }])).rejects.toThrow(/own comments/i);
    // Anyone on the board can react.
    await apply(owner, [{ c: "comments", id: "c_1", op: "put", f: { reactions: { agree: [owner.userId] } } }]);
    const after = await t.run((ctx) => ctx.db.query("comments").first());
    expect(after).toMatchObject({ body: "Looks good", reactions: { agree: [owner.userId] } });
  });
});

describe("roles and invitations", () => {
  test("only owners and admins invite, and the server mints the token", async () => {
    const { t, owner } = await setup();
    const member = await person(t, "Priya");
    await addMember(t, member.userId);
    const invite: Op = { c: "invitations", id: "inv_1", op: "put", f: { wsId: "ws_a", email: "Sam@Example.com", role: "member", token: "chosen-by-client" } };
    await expect(apply(member, [invite])).rejects.toThrow(/owner or an admin/i);
    await apply(owner, [invite]);
    const inv = await t.run((ctx) => ctx.db.query("invitations").first());
    expect(inv?.email).toBe("sam@example.com");
    expect(inv?.token).not.toBe("chosen-by-client");
    expect(inv?.token).toMatch(/^[0-9a-f]{48}$/);
  });

  test("members can't change roles; owners can", async () => {
    const { t, owner } = await setup();
    const member = await person(t, "Priya");
    const other = await person(t, "Lena");
    await addMember(t, member.userId);
    await addMember(t, other.userId);
    const promote: Op = { c: "members", id: `ws_a:${other.userId}`, op: "put", f: { role: "admin" } };
    await expect(apply(member, [promote])).rejects.toThrow(/owner or an admin/i);
    await apply(owner, [promote]);
    const row = await t.run((ctx) => ctx.db.query("members").withIndex("by_ws_and_user", (q) => q.eq("wsId", "ws_a").eq("userId", other.userId)).unique());
    expect(row?.role).toBe("admin");
  });

  test("the owner can't be removed", async () => {
    const { owner } = await setup();
    await expect(apply(owner, [{ c: "members", id: `ws_a:${owner.userId}`, op: "del" }])).rejects.toThrow(/Transfer ownership/i);
  });

  test("an invite link adds the person to the workspace once", async () => {
    const { t, owner } = await setup();
    await apply(owner, [{ c: "invitations", id: "inv_1", op: "put", f: { wsId: "ws_a", email: "priya@taskeni.test", role: "member" } }]);
    const token = (await t.run((ctx) => ctx.db.query("invitations").first()))!.token;
    const priya = await person(t, "Priya");
    expect(await t.query(api.account.invitationPreview, { token })).toMatchObject({ workspaceName: "Team", status: "pending" });
    await priya.as.mutation(api.account.acceptInvitation, { token });
    await priya.as.mutation(api.account.acceptInvitation, { token });
    const rows = await t.run((ctx) => ctx.db.query("members").withIndex("by_ws", (q) => q.eq("wsId", "ws_a")).collect());
    expect(rows.filter((r) => r.userId === priya.userId)).toHaveLength(1);
  });
});

describe("two-step verification", () => {
  test("a session that hasn't passed the second step can't read or write", async () => {
    const { t, owner } = await setup();
    await t.run((ctx) => ctx.db.insert("userSecrets", { userId: owner.userId, totpSecret: "JBSWY3DPEHPK3PXP", backupCodes: [] }));
    await expect(apply(owner, [task("t_1")])).rejects.toThrow(/authenticator/i);
    const boot = await owner.as.query(api.app.bootstrap, {});
    expect(boot).toMatchObject({ signedIn: true, mfaRequired: true });
    await expect(owner.as.query(api.app.workspaceTasks, { wsId: "ws_a" })).rejects.toThrow(/authenticator/i);
  });
});

describe("recurring series", () => {
  test("saving a series generates this week's occurrences on the server", async () => {
    const { t, owner } = await setup();
    const today = new Date().toISOString().slice(0, 10);
    const res = await apply(owner, [{
      c: "series", id: "s_1", op: "put",
      f: { boardId: "b_a", listId: "l_a", rule: { freq: "daily", interval: 1, startDate: today, end: { type: "never" } }, template: { title: "Stand-up notes" } },
    }]);
    expect(res.generated).toBeGreaterThanOrEqual(7);
    const tasks = await t.run((ctx) => ctx.db.query("tasks").collect());
    expect(new Set(tasks.map((x) => x.occurrenceDate)).size).toBe(tasks.length);
    // Saving again doesn't duplicate anything.
    const again = await apply(owner, [{ c: "series", id: "s_1", op: "put", f: { paused: false } }]);
    expect(again.generated).toBe(0);
  });
});

describe("board colours", () => {
  test("a board that arrives without a colour or icon gets both, without repeating the workspace's", async () => {
    const { t, owner } = await setup();
    await t.run(async (ctx) => {
      const b = await ctx.db.query("boards").withIndex("by_cid", (q) => q.eq("cid", "b_a")).unique();
      await ctx.db.patch(b!._id, { color: "coral", icon: "rocket" });
    });
    await apply(owner, [{ c: "boards", id: "b_new", op: "put", f: { wsId: "ws_a", name: "Ops", visibility: "workspace", memberIds: [owner.userId], labels: [], listOrder: [] } }]);
    const made = await t.run((ctx) => ctx.db.query("boards").withIndex("by_cid", (q) => q.eq("cid", "b_new")).unique());
    expect(made?.color).toBeTruthy();
    expect(made?.color).not.toBe("coral");
    expect(made?.icon).toBeTruthy();
    expect(made?.icon).not.toBe("rocket");
  });

  test("the client's colour and icon are kept, unknown colours are refused, and clearing works", async () => {
    const { t, owner } = await setup();
    await apply(owner, [{ c: "boards", id: "b_a", op: "put", f: { color: "sky", icon: "rocket" } }]);
    const get = () => t.run((ctx) => ctx.db.query("boards").withIndex("by_cid", (q) => q.eq("cid", "b_a")).unique());
    expect(await get()).toMatchObject({ color: "sky", icon: "rocket" });
    await expect(apply(owner, [{ c: "boards", id: "b_a", op: "put", f: { color: "#FF0000" } }])).rejects.toThrow(/board colours/);
    await expect(apply(owner, [{ c: "boards", id: "b_x", op: "put", f: { wsId: "ws_a", name: "X", color: "yellow" } }])).rejects.toThrow(/board colours/);
    expect((await get())?.color).toBe("sky");
    await apply(owner, [{ c: "boards", id: "b_a", op: "put", f: { color: null } }]);
    expect((await get())?.color).toBeUndefined();
  });

  test("the backfill colours every board without one, no repeats within a workspace", async () => {
    const { t, owner } = await setup();
    const ops: Op[] = [];
    for (let i = 0; i < 5; i++) ops.push({ c: "boards", id: "b_" + i, op: "put", f: { wsId: "ws_a", name: "B" + i, color: "mint" } });
    await apply(owner, ops);
    await t.run(async (ctx) => {
      for (const b of await ctx.db.query("boards").collect()) await ctx.db.patch(b._id, { color: undefined });
      const keep = await ctx.db.query("boards").withIndex("by_cid", (q) => q.eq("cid", "b_0")).unique();
      await ctx.db.patch(keep!._id, { color: "coral" });
    });
    await t.mutation(internal.migrations.backfillBoardColors, {});
    const boards = await t.run((ctx) => ctx.db.query("boards").collect());
    expect(boards).toHaveLength(6);
    expect(boards.find((b) => b.cid === "b_0")?.color).toBe("coral");
    expect(new Set(boards.map((b) => b.color)).size).toBe(6);
    expect(boards.every((b) => b.icon)).toBe(true);
  });

  test("boards reach the app with their colour", async () => {
    const { owner } = await setup();
    await apply(owner, [{ c: "boards", id: "b_a", op: "put", f: { color: "lilac" } }]);
    const core = await owner.as.query(api.app.workspaceCore, { wsId: "ws_a" });
    expect(core?.boards[0]).toMatchObject({ id: "b_a", color: "lilac" });
  });
});
