// @vitest-environment edge-runtime
/// <reference types="vite/client" />
/*
 * Votes and the request board: team votes through the write path, the read side's counts, the
 * board settings' rules, and visitors voting on the public request page (Pro) with one done email.
 */
import { convexTest } from "convex-test";
import { describe, expect, test } from "vitest";
import rateLimiterTest from "@convex-dev/rate-limiter/test";
import mcpTest from "@convex-dev/mcp/test";
import presenceTest from "@convex-dev/presence/test";
import { api } from "./_generated/api";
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
    const userId = await ctx.db.insert("users", { name, email: name.toLowerCase().replace(/\s+/g, ".") + "@taskeni.test" });
    const sessionId = await ctx.db.insert("authSessions", { userId, expirationTime: Date.now() + 86400e3 });
    return { userId, sessionId };
  });
  return { userId, as: t.withIdentity({ subject: `${userId}|${sessionId}` }) };
}
type Person = Awaited<ReturnType<typeof person>>;
type Op = { c: string; id: string; op: "put" | "del"; f?: Record<string, unknown> };
const apply = (who: Person, ops: Op[]) => who.as.mutation(api.sync.apply, { ops: ops as never });
const task = (id: string, extra: Record<string, unknown> = {}): Op => ({
  c: "tasks", id, op: "put",
  f: { boardId: "b_a", listId: "l_in", order: 0, title: "Task " + id, assigneeIds: [], labelIds: [], checklists: [], attachments: [], followers: [], done: false, ...extra },
});

async function setup(plan: "free" | "pro" = "pro") {
  const t = makeT();
  const owner = await person(t, "Dana Reyes");
  const member = await person(t, "Priya Shah");
  const guest = await person(t, "Gus Client");
  await apply(owner, [
    { c: "workspaces", id: "ws_a", op: "put", f: { name: "Team", timezone: "UTC" } },
    { c: "boards", id: "b_a", op: "put", f: { wsId: "ws_a", name: "Roadmap", visibility: "workspace", memberIds: [owner.userId], labels: [], listOrder: ["l_in", "l_doing", "l_done"], completionListId: "l_done" } },
    { c: "lists", id: "l_in", op: "put", f: { boardId: "b_a", name: "Ideas", order: 0 } },
    { c: "lists", id: "l_doing", op: "put", f: { boardId: "b_a", name: "Doing", order: 1 } },
    { c: "lists", id: "l_done", op: "put", f: { boardId: "b_a", name: "Done", order: 2 } },
    { c: "boards", id: "b_b", op: "put", f: { wsId: "ws_a", name: "Other", visibility: "workspace", memberIds: [owner.userId], labels: [], listOrder: ["l_b"] } },
    { c: "lists", id: "l_b", op: "put", f: { boardId: "b_b", name: "To do", order: 0 } },
    task("t1"), task("t2", { order: 1 }), task("t3", { order: 2, listId: "l_doing" }),
  ]);
  await t.run(async (ctx) => {
    await ctx.db.insert("members", { wsId: "ws_a", userId: member.userId, role: "member", joinedAt: Date.now() });
    await ctx.db.insert("members", { wsId: "ws_a", userId: guest.userId, role: "guest", joinedAt: Date.now() });
    const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", "ws_a")).unique();
    await ctx.db.patch(ws!._id, { plan });
    const b = await ctx.db.query("boards").withIndex("by_cid", (q) => q.eq("cid", "b_a")).unique();
    await ctx.db.patch(b!._id, { memberIds: [owner.userId, guest.userId] }); // the guest is on Roadmap, not on Other
  });
  return { t, owner, member, guest };
}

const votesOn = (who: Person, on = true) => apply(who, [{ c: "boards", id: "b_a", op: "put", f: { votes: on } }]);
const voteRows = (t: T) => t.run((ctx) => ctx.db.query("votes").collect());

describe("team votes", () => {
  test("only on boards with Votes on; one vote per person, taken back with a delete", async () => {
    const { t, owner, member, guest } = await setup();
    await expect(apply(member, [{ c: "votes", id: "t1", op: "put" }])).rejects.toThrow(/Votes are off/);
    await votesOn(owner);
    await apply(member, [{ c: "votes", id: "t1", op: "put" }, { c: "votes", id: "t1", op: "put" }]);
    await apply(guest, [{ c: "votes", id: "t1", op: "put" }]);
    await apply(owner, [{ c: "votes", id: "t2", op: "put" }]);
    expect(await voteRows(t)).toHaveLength(3);
    const counts = await owner.as.query(api.app.workspaceVotes, { wsId: "ws_a" });
    expect(counts).toEqual(expect.arrayContaining([{ id: "t1", ids: [member.userId, guest.userId], pub: 0 }, { id: "t2", ids: [owner.userId], pub: 0 }]));
    await apply(member, [{ c: "votes", id: "t1", op: "del" }]);
    expect((await voteRows(t)).filter((r) => r.taskId === "t1").map((r) => r.voterId)).toEqual([guest.userId]);
  });

  test("guests vote only where they can see the board, and can't change the setting", async () => {
    const { t, owner, guest } = await setup();
    await apply(owner, [task("t_b", { boardId: "b_b", listId: "l_b" }), { c: "boards", id: "b_b", op: "put", f: { votes: true } }]);
    await expect(apply(guest, [{ c: "votes", id: "t_b", op: "put" }])).rejects.toThrow();
    await expect(votesOn(guest)).rejects.toThrow(/Guests/);
    expect(await voteRows(t)).toHaveLength(0);
  });

  test("votes follow a task to another board and leave with the board", async () => {
    const { t, owner, member } = await setup();
    await votesOn(owner);
    await apply(member, [{ c: "votes", id: "t1", op: "put" }]);
    await apply(owner, [{ c: "tasks", id: "t1", op: "put", f: { boardId: "b_b", listId: "l_b" } }]);
    expect((await voteRows(t)).map((r) => r.boardId)).toEqual(["b_b"]);
    await apply(owner, [{ c: "boards", id: "b_b", op: "del" }]);
    expect(await voteRows(t)).toHaveLength(0);
  });

  test("visitor voting needs share links (Pro)", async () => {
    const free = await setup("free");
    await votesOn(free.owner);
    await expect(apply(free.owner, [{ c: "boards", id: "b_a", op: "put", f: { publicVotes: true } }])).rejects.toThrow(/Pro plan/);
    const pro = await setup("pro");
    await apply(pro.owner, [{ c: "boards", id: "b_a", op: "put", f: { votes: true, publicVotes: true } }]);
    const b = await pro.t.run((ctx) => ctx.db.query("boards").withIndex("by_cid", (q) => q.eq("cid", "b_a")).unique());
    expect(b?.publicVotes).toBe(true);
  });
});

describe("the public request page", () => {
  async function withForm(plan: "free" | "pro" = "pro") {
    const s = await setup(plan);
    await s.t.run(async (ctx) => {
      const b = await ctx.db.query("boards").withIndex("by_cid", (q) => q.eq("cid", "b_a")).unique();
      await ctx.db.patch(b!._id, { votes: true, publicVotes: true });
    });
    const { token } = await s.owner.as.mutation(api.forms.save, { boardId: "b_a", enabled: true, title: "Feature requests", intro: "", listId: "l_in", fieldIds: [] });
    return { ...s, token };
  }

  test("lists open requests in the form's list, titles and counts only, most votes first", async () => {
    const { t, member, token } = await withForm();
    expect((await t.query(api.forms.publicForm, { token }))?.voting).toBe(true);
    await apply(member, [{ c: "votes", id: "t2", op: "put" }]);
    const list = await t.query(api.forms.publicRequests, { token });
    expect(list).toEqual([{ id: "t2", title: "Task t2", votes: 1 }, { id: "t1", title: "Task t1", votes: 0 }]); // t3 is in Doing
  });

  test("a visitor votes once per email, can take it back, and can't vote on closed requests", async () => {
    const { t, owner, token } = await withForm();
    await expect(t.mutation(api.forms.vote, { token, taskId: "t1", email: "nope" })).rejects.toThrow(/valid email/);
    expect(await t.mutation(api.forms.vote, { token, taskId: "t1", email: "Ana@Example.com " })).toEqual({ voted: true });
    expect(await t.mutation(api.forms.vote, { token, taskId: "t1", email: "ben@example.com" })).toEqual({ voted: true });
    expect((await t.query(api.forms.publicRequests, { token }))?.[0]).toEqual({ id: "t1", title: "Task t1", votes: 2 });
    expect(await t.mutation(api.forms.vote, { token, taskId: "t1", email: "ana@example.com" })).toEqual({ voted: false });
    const rows = await voteRows(t);
    expect(rows).toHaveLength(1);
    expect(rows[0].voterId).not.toContain("@"); // hashed
    await expect(t.mutation(api.forms.vote, { token, taskId: "t3", email: "ana@example.com" })).rejects.toThrow(/closed/);
    // Team members see visitor votes as a count, never who.
    expect(await owner.as.query(api.app.workspaceVotes, { wsId: "ws_a" })).toEqual([{ id: "t1", ids: [], pub: 1 }]);
  });

  test("closed when the board's setting is off or the plan lapses", async () => {
    const { t, owner, token } = await withForm();
    await apply(owner, [{ c: "boards", id: "b_a", op: "put", f: { publicVotes: false } }]);
    expect(await t.query(api.forms.publicRequests, { token })).toBeNull();
    await expect(t.mutation(api.forms.vote, { token, taskId: "t1", email: "ana@example.com" })).rejects.toThrow(/closed/);
    const lapsed = await withForm("pro");
    await lapsed.t.run(async (ctx) => {
      const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", "ws_a")).unique();
      await ctx.db.patch(ws!._id, { plan: "free" });
    });
    expect((await lapsed.t.query(api.forms.publicForm, { token: lapsed.token }))?.voting).toBe(false);
  });

  test("when it's done each visitor gets one email and their address is dropped", async () => {
    const { t, owner, token } = await withForm();
    await t.mutation(api.forms.vote, { token, taskId: "t1", email: "ana@example.com" });
    await t.mutation(api.forms.vote, { token, taskId: "t1", email: "ben@example.com" });
    await apply(owner, [{ c: "tasks", id: "t1", op: "put", f: { done: true, completedAt: Date.now() } }]);
    const sends = async () => (await t.run((ctx) => ctx.db.system.query("_scheduled_functions").collect())).filter((j) => j.name.includes("sendVoteDone"));
    expect((await sends()).map((j) => (j.args[0] as { to: string }).to).sort()).toEqual(["ana@example.com", "ben@example.com"]);
    const rows = await voteRows(t);
    expect(rows.every((r) => !r.email && r.notifiedAt)).toBe(true);
    // Reopened and done again: nothing more.
    await apply(owner, [{ c: "tasks", id: "t1", op: "put", f: { done: false } }]);
    await apply(owner, [{ c: "tasks", id: "t1", op: "put", f: { done: true } }]);
    expect(await sends()).toHaveLength(2);
  });
});
