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

  test("new and renamed labels can't be named like a task field or another label; old names still save", async () => {
    const { t, owner } = await setup();
    const get = () => t.run((ctx) => ctx.db.query("boards").withIndex("by_cid", (q) => q.eq("cid", "b_a")).unique());
    // A board from before the rule, with a "Priority" label.
    const b = await get();
    await t.run((ctx) => ctx.db.patch(b!._id, { labels: [{ id: "lb_p", name: "Priority", tone: "orange" }] }));
    const keep = { id: "lb_p", name: "Priority", tone: "orange" };
    await apply(owner, [{ c: "boards", id: "b_a", op: "put", f: { labels: [keep, { id: "lb_bug", name: "Bug", tone: "blue" }] } }]);
    expect((await get())?.labels.map((l) => l.name)).toEqual(["Priority", "Bug"]);
    await expect(apply(owner, [{ c: "boards", id: "b_a", op: "put", f: { labels: [keep, { id: "lb_bug", name: "Bug", tone: "blue" }, { id: "lb_d", name: " due date ", tone: "teal" }] } }])).rejects.toThrow(/is already a task field/);
    await expect(apply(owner, [{ c: "boards", id: "b_a", op: "put", f: { labels: [keep, { id: "lb_bug", name: "Status", tone: "blue" }] } }])).rejects.toThrow(/is already a task field/);
    await expect(apply(owner, [{ c: "boards", id: "b_a", op: "put", f: { labels: [keep, { id: "lb_bug", name: "Bug", tone: "blue" }, { id: "lb_b2", name: "bug", tone: "teal" }] } }])).rejects.toThrow(/This board has that label/);
    expect((await get())?.labels.map((l) => l.name)).toEqual(["Priority", "Bug"]);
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

describe("sidebar: categories and stars", () => {
  const board = (id: string, extra: Record<string, unknown> = {}): Op => ({
    c: "boards", id, op: "put", f: { wsId: "ws_a", name: "Board " + id, visibility: "workspace", labels: [], listOrder: [], ...extra },
  });
  const category = (id: string, name: string, order?: number): Op => ({ c: "categories", id, op: "put", f: { wsId: "ws_a", name, ...(order != null ? { order } : {}) } });

  test("members manage categories; guests see them but can't change them or move boards", async () => {
    const { t, owner } = await setup();
    const member = await person(t, "Priya");
    const guest = await person(t, "Gus");
    await addMember(t, member.userId);
    await addMember(t, guest.userId, "guest");
    await apply(member, [category("cat_1", "Marketing")]);
    await apply(owner, [{ c: "boards", id: "b_a", op: "put", f: { memberIds: [owner.userId, guest.userId] } }]);
    const seen = await guest.as.query(api.app.workspaceCore, { wsId: "ws_a" });
    expect(seen?.categories.map((c) => c.name)).toEqual(["Marketing"]);
    await expect(apply(guest, [category("cat_2", "Mine")])).rejects.toThrow(/Guests/);
    await expect(apply(guest, [{ c: "categories", id: "cat_1", op: "put", f: { name: "Renamed" } }])).rejects.toThrow(/Guests/);
    await expect(apply(guest, [{ c: "categories", id: "cat_1", op: "del" }])).rejects.toThrow(/Guests/);
    await expect(apply(guest, [{ c: "boards", id: "b_a", op: "put", f: { categoryId: "cat_1" } }])).rejects.toThrow(/Guests/);
    await expect(apply(guest, [{ c: "boards", id: "b_a", op: "put", f: { sidebarOrder: 5 } }])).rejects.toThrow(/Guests/);
    // …but a guest can star a board they're on.
    await apply(guest, [{ c: "stars", id: "b_a", op: "put", f: { order: 1 } }]);
    expect((await guest.as.query(api.app.workspaceCore, { wsId: "ws_a" }))?.stars).toEqual([{ id: "b_a", order: 1 }]);
    const cats = await t.run((ctx) => ctx.db.query("boardCategories").collect());
    expect(cats.map((c) => [c.name, c.createdBy])).toEqual([["Marketing", member.userId]]);
  });

  test("a board goes into one category, and only one that exists in its workspace", async () => {
    const { t, owner } = await setup();
    await apply(owner, [category("cat_1", "Marketing"), { c: "boards", id: "b_a", op: "put", f: { categoryId: "cat_1", sidebarOrder: 1024 } }]);
    const core = await owner.as.query(api.app.workspaceCore, { wsId: "ws_a" });
    expect(core?.boards[0]).toMatchObject({ id: "b_a", categoryId: "cat_1", sidebarOrder: 1024 });
    await expect(apply(owner, [{ c: "boards", id: "b_a", op: "put", f: { categoryId: "cat_nope" } }])).rejects.toThrow(/category/);
    // Another workspace's category is refused too.
    await t.run((ctx) => ctx.db.insert("boardCategories", { cid: "cat_other", wsId: "ws_b", name: "Theirs", order: 1, createdBy: "x", createdAt: 0 }));
    await expect(apply(owner, [{ c: "boards", id: "b_a", op: "put", f: { categoryId: "cat_other" } }])).rejects.toThrow(/category/);
    await apply(owner, [{ c: "boards", id: "b_a", op: "put", f: { categoryId: null } }]);
    expect((await t.run((ctx) => ctx.db.query("boards").collect()))[0].categoryId).toBeNull();
  });

  test("deleting a category returns its boards to Boards, private ones included", async () => {
    const { t, owner } = await setup();
    const member = await person(t, "Priya");
    await addMember(t, member.userId);
    await apply(owner, [
      category("cat_1", "Hiring"),
      board("b_secret", { visibility: "private", memberIds: [owner.userId], categoryId: "cat_1" }),
      { c: "boards", id: "b_a", op: "put", f: { categoryId: "cat_1" } },
    ]);
    // The member can't see b_secret, but deleting the category still frees it.
    await apply(member, [{ c: "categories", id: "cat_1", op: "del" }]);
    const rows = await t.run((ctx) => ctx.db.query("boards").collect());
    expect(rows.map((b) => [b.cid, b.categoryId])).toEqual([["b_a", null], ["b_secret", null]]);
    expect(await t.run((ctx) => ctx.db.query("boardCategories").collect())).toHaveLength(0);
  });

  test("stars are per person, need access to the board, and keep their order", async () => {
    const { t, owner } = await setup();
    const member = await person(t, "Priya");
    await addMember(t, member.userId);
    await apply(owner, [board("b_b"), board("b_secret", { visibility: "private", memberIds: [owner.userId] })]);
    await apply(owner, [{ c: "stars", id: "b_b", op: "put", f: { order: 2048 } }, { c: "stars", id: "b_a", op: "put", f: { order: 1024 } }]);
    await apply(member, [{ c: "stars", id: "b_b", op: "put", f: { order: 5 } }]);
    await expect(apply(member, [{ c: "stars", id: "b_secret", op: "put", f: { order: 1 } }])).rejects.toThrow(/access/);
    const mine = (await owner.as.query(api.app.workspaceCore, { wsId: "ws_a" }))?.stars;
    const theirs = (await member.as.query(api.app.workspaceCore, { wsId: "ws_a" }))?.stars;
    expect(mine?.slice().sort((x, y) => x.order - y.order)).toEqual([{ id: "b_a", order: 1024 }, { id: "b_b", order: 2048 }]);
    expect(theirs).toEqual([{ id: "b_b", order: 5 }]);
    // Re-ordering is an update, unstarring removes only my row.
    await apply(owner, [{ c: "stars", id: "b_a", op: "put", f: { order: 4096 } }, { c: "stars", id: "b_b", op: "del" }]);
    expect((await owner.as.query(api.app.workspaceCore, { wsId: "ws_a" }))?.stars).toEqual([{ id: "b_a", order: 4096 }]);
    expect((await member.as.query(api.app.workspaceCore, { wsId: "ws_a" }))?.stars).toEqual([{ id: "b_b", order: 5 }]);
  });

  test("category order and board order persist", async () => {
    const { owner } = await setup();
    await apply(owner, [category("cat_1", "One", 1024), category("cat_2", "Two", 2048), board("b_b", { sidebarOrder: 1024 })]);
    await apply(owner, [{ c: "categories", id: "cat_2", op: "put", f: { order: 512 } }, { c: "boards", id: "b_a", op: "put", f: { sidebarOrder: 512 } }]);
    const core = await owner.as.query(api.app.workspaceCore, { wsId: "ws_a" });
    expect(core?.categories.slice().sort((x, y) => x.order - y.order).map((c) => c.name)).toEqual(["Two", "One"]);
    expect(Object.fromEntries((core?.boards ?? []).map((b) => [b.id, b.sidebarOrder]))).toEqual({ b_a: 512, b_b: 1024 });
  });

  test("deleting a board, leaving, or deleting the workspace cleans up stars and categories", async () => {
    const { t, owner } = await setup();
    const member = await person(t, "Priya");
    await addMember(t, member.userId);
    await apply(owner, [category("cat_1", "One"), board("b_b"), { c: "stars", id: "b_b", op: "put", f: { order: 1 } }, { c: "stars", id: "b_a", op: "put", f: { order: 2 } }]);
    await apply(member, [{ c: "stars", id: "b_b", op: "put", f: { order: 1 } }, { c: "stars", id: "b_a", op: "put", f: { order: 2 } }]);
    await apply(owner, [{ c: "boards", id: "b_b", op: "del" }]);
    expect((await t.run((ctx) => ctx.db.query("boardStars").collect())).map((s) => s.boardId)).toEqual(["b_a", "b_a"]);
    await apply(member, [{ c: "members", id: "ws_a:" + member.userId, op: "del" }]);
    expect((await t.run((ctx) => ctx.db.query("boardStars").collect())).map((s) => s.userId)).toEqual([owner.userId]);
    await apply(owner, [{ c: "workspaces", id: "ws_a", op: "del" }]);
    expect(await t.run((ctx) => ctx.db.query("boardStars").collect())).toHaveLength(0);
    expect(await t.run((ctx) => ctx.db.query("boardCategories").collect())).toHaveLength(0);
  });

  test("the star migration stars a starred board for everyone who can see it, once", async () => {
    const { t, owner } = await setup();
    const member = await person(t, "Priya");
    const guest = await person(t, "Gus");
    await addMember(t, member.userId);
    await addMember(t, guest.userId, "guest");
    await apply(owner, [board("b_secret", { visibility: "private", memberIds: [owner.userId] })]);
    await t.run(async (ctx) => {
      for (const b of await ctx.db.query("boards").collect()) await ctx.db.patch(b._id, { starred: b.cid === "b_a" ? true : false });
    });
    await t.mutation(internal.migrations.migrateBoardStars, {});
    const stars = await t.run((ctx) => ctx.db.query("boardStars").collect());
    // b_a is workspace-visible: owner and member (the guest isn't on it); b_secret wasn't starred.
    expect(stars.map((s) => s.userId).sort()).toEqual([owner.userId, member.userId].sort());
    expect(stars.every((s) => s.boardId === "b_a" && s.wsId === "ws_a")).toBe(true);
    expect((await t.run((ctx) => ctx.db.query("boards").collect())).every((b) => b.starred === undefined)).toBe(true);
    // Rerunning changes nothing, even after someone unstarred.
    await apply(member, [{ c: "stars", id: "b_a", op: "del" }]);
    await t.mutation(internal.migrations.migrateBoardStars, {});
    expect(await t.run((ctx) => ctx.db.query("boardStars").collect())).toHaveLength(1);
  });
});

describe("resent batches (offline outbox)", () => {
  test("a batch sent again after a later one is skipped, so it can't undo the later edit", async () => {
    const { t, owner } = await setup();
    await apply(owner, [task("t_1")]);
    const rename = (title: string, batchId: string) => owner.as.mutation(api.sync.apply, { ops: [{ c: "tasks", id: "t_1", op: "put", f: { title } }] as never, batchId });
    expect(await rename("One", "sb_one_000001")).toEqual({ generated: 0 });
    await rename("Two", "sb_two_000002");
    // The device never heard back about the first batch and sends it again.
    expect(await rename("One", "sb_one_000001")).toEqual({ generated: 0, duplicate: true });
    const row = await t.run((ctx) => ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", "t_1")).unique());
    expect(row!.title).toBe("Two");
    expect(await t.run((ctx) => ctx.db.query("syncBatches").collect())).toHaveLength(2);
  });

  test("batch ids are per person and checked", async () => {
    const { t, owner } = await setup();
    const member = await person(t, "Priya");
    await addMember(t, member.userId);
    await apply(owner, [task("t_1")]);
    const op = [{ c: "tasks", id: "t_1", op: "put", f: { title: "Mine" } }] as never;
    await owner.as.mutation(api.sync.apply, { ops: op, batchId: "sb_same_00001" });
    expect(await member.as.mutation(api.sync.apply, { ops: op, batchId: "sb_same_00001" })).toEqual({ generated: 0 });
    await expect(owner.as.mutation(api.sync.apply, { ops: op, batchId: "bad id!" })).rejects.toThrow(/batch id/);
  });

  test("old batch ids are pruned after 30 days", async () => {
    const { t, owner } = await setup();
    await owner.as.mutation(api.sync.apply, { ops: [], batchId: "sb_old_000001" });
    await t.run(async (ctx) => { for (const b of await ctx.db.query("syncBatches").collect()) await ctx.db.patch(b._id, { at: Date.now() - 31 * 86400e3 }); });
    await t.mutation(internal.sync.pruneSyncBatches, {});
    expect(await t.run((ctx) => ctx.db.query("syncBatches").collect())).toHaveLength(0);
  });
});
