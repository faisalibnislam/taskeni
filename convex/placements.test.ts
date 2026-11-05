// @vitest-environment edge-runtime
/// <reference types="vite/client" />
/*
 * One task on several boards ("Also show on…", Pro): who may place a task where, what the read side
 * sends (a private home board stays private), moving a placed card, completion, cleanup, export.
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
  f: { boardId: "b_home", listId: "l_h1", order: 0, title: "Task " + id, assigneeIds: [], labelIds: [], checklists: [], attachments: [], followers: [], done: false, ...extra },
});
const place = (id: string, taskId: string, boardId = "b_b", listId = "l_b1", order = 0): Op => ({ c: "placements", id, op: "put", f: { taskId, boardId, listId, order } });

/*
 * Home board "Design" is private to the owner and Mo (a member). "Engineering" (b_b) is open to the
 * workspace; Pat (a member) sees it but not Design. Gus (a guest) is on both boards. "Secret" (b_s)
 * is private to the owner only.
 */
async function setup(plan: "free" | "pro" = "pro") {
  const t = makeT();
  const owner = await person(t, "Dana Reyes");
  const mo = await person(t, "Mo Lee");
  const pat = await person(t, "Pat Kim");
  const gus = await person(t, "Gus Client");
  await apply(owner, [
    { c: "workspaces", id: "ws_a", op: "put", f: { name: "Team", timezone: "UTC" } },
    { c: "boards", id: "b_home", op: "put", f: { wsId: "ws_a", name: "Design", visibility: "private", memberIds: [owner.userId], labels: [{ id: "lb1", name: "UI", tone: "blue" }], listOrder: ["l_h1", "l_h2"] } },
    { c: "lists", id: "l_h1", op: "put", f: { boardId: "b_home", name: "Sketching", order: 0 } },
    { c: "lists", id: "l_h2", op: "put", f: { boardId: "b_home", name: "Polish", order: 1 } },
    { c: "boards", id: "b_b", op: "put", f: { wsId: "ws_a", name: "Engineering", visibility: "workspace", memberIds: [owner.userId], labels: [], listOrder: ["l_b1", "l_b2", "l_bdone"], completionListId: "l_bdone" } },
    { c: "lists", id: "l_b1", op: "put", f: { boardId: "b_b", name: "Backlog", order: 0 } },
    { c: "lists", id: "l_b2", op: "put", f: { boardId: "b_b", name: "Building", order: 1 } },
    { c: "lists", id: "l_bdone", op: "put", f: { boardId: "b_b", name: "Shipped", order: 2 } },
    { c: "boards", id: "b_s", op: "put", f: { wsId: "ws_a", name: "Secret", visibility: "private", memberIds: [owner.userId], labels: [], listOrder: ["l_s"] } },
    { c: "lists", id: "l_s", op: "put", f: { boardId: "b_s", name: "Only me", order: 0 } },
    task("t1", { labelIds: ["lb1"] }), task("t2", { order: 1 }), task("t_sub", { order: 2, parentId: "t1" }),
    { c: "comments", id: "c1", op: "put", f: { taskId: "t1", body: "Mockups attached" } },
  ]);
  await t.run(async (ctx) => {
    for (const [p, role] of [[mo, "member"], [pat, "member"], [gus, "guest"]] as const) await ctx.db.insert("members", { wsId: "ws_a", userId: p.userId, role, joinedAt: Date.now() });
    const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", "ws_a")).unique();
    await ctx.db.patch(ws!._id, { plan });
    const home = await ctx.db.query("boards").withIndex("by_cid", (q) => q.eq("cid", "b_home")).unique();
    await ctx.db.patch(home!._id, { memberIds: [owner.userId, mo.userId, gus.userId] });
    const b = await ctx.db.query("boards").withIndex("by_cid", (q) => q.eq("cid", "b_b")).unique();
    await ctx.db.patch(b!._id, { memberIds: [owner.userId, gus.userId] });
  });
  return { t, owner, mo, pat, gus };
}
const rows = (t: T) => t.run((ctx) => ctx.db.query("placements").collect());
const taskRow = (t: T, cid: string) => t.run((ctx) => ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", cid)).unique());

describe("placing a task on another board", () => {
  test("anyone but guests who can see both boards, on Pro; never the home board, once per board", async () => {
    const { t, owner, mo, pat, gus } = await setup();
    await expect(apply(gus, [place("p_g", "t1")])).rejects.toThrow(/Guests can't/);
    await expect(apply(pat, [place("p_p", "t1")])).rejects.toThrow(/access/); // can't see Design
    await expect(apply(mo, [place("p_m", "t1", "b_s", "l_s")])).rejects.toThrow(/access/); // can't see Secret
    await expect(apply(owner, [place("p_h", "t1", "b_home", "l_h2")])).rejects.toThrow(/home board/);
    await expect(apply(owner, [place("p_x", "t1", "b_b", "l_h2")])).rejects.toThrow(/column on that board/);
    await expect(apply(owner, [place("p_sub", "t_sub")])).rejects.toThrow(/Subtasks/);
    await apply(mo, [place("p1", "t1")]);
    await expect(apply(owner, [place("p2", "t1", "b_b", "l_b2")])).rejects.toThrow(/already shows/);
    const [p] = await rows(t);
    expect(p).toMatchObject({ cid: "p1", wsId: "ws_a", taskId: "t1", boardId: "b_b", listId: "l_b1", createdBy: mo.userId });
    expect(typeof p.listEnteredAt).toBe("number");
  });

  test("free workspaces can't add placements but keep, move and remove the ones they have", async () => {
    const { t, owner } = await setup("free");
    await expect(apply(owner, [place("p1", "t1")])).rejects.toThrow(/Pro plan/);
    await t.run(async (ctx) => { await ctx.db.insert("placements", { cid: "p1", wsId: "ws_a", taskId: "t1", boardId: "b_b", listId: "l_b1", order: 0, createdBy: owner.userId, createdAt: 1 }); });
    await apply(owner, [{ c: "placements", id: "p1", op: "put", f: { listId: "l_b2" } }]);
    expect((await rows(t))[0].listId).toBe("l_b2");
    await apply(owner, [{ c: "placements", id: "p1", op: "del" }]);
    expect(await rows(t)).toHaveLength(0);
  });
});

describe("what each person sees", () => {
  test("someone who sees the other board but not the home board gets the task masked, with its comments", async () => {
    const { owner, pat } = await setup();
    await apply(owner, [{ c: "tasks", id: "t1", op: "put", f: { custom: { cf_secret: "budget 40k" }, blockedBy: ["t2"], listId: "l_h2" } }]);
    await apply(owner, [place("p1", "t1")]);
    const core = await pat.as.query(api.app.workspaceCore, { wsId: "ws_a" });
    expect(core!.boards.map((b) => b.id)).not.toContain("b_home");
    expect(core!.lists.map((l) => l.id)).not.toContain("l_h1");
    const tasks = await pat.as.query(api.app.workspaceTasks, { wsId: "ws_a" });
    expect(tasks!.map((x) => x.id)).toEqual(["t1"]); // t2 isn't placed, so it stays private
    expect(tasks![0]).toMatchObject({ title: "Task t1", listId: "", homeHidden: true, listTime: {} });
    expect(JSON.stringify(tasks)).not.toMatch(/Design|Sketching|Polish/);
    // Nothing else of the home board either: its labels, fields, blockers, schedule, when work started.
    expect(tasks![0]).toMatchObject({ labelIds: [], custom: {}, blockedBy: [], seriesId: null, occurrenceDate: null, archivedWithList: null, startedAt: null, listEnteredAt: null });
    expect(JSON.stringify(tasks)).not.toMatch(/lb1|cf_secret|t2/);
    const placements = await pat.as.query(api.app.workspacePlacements, { wsId: "ws_a" });
    expect(placements).toEqual([expect.objectContaining({ id: "p1", taskId: "t1", boardId: "b_b", listId: "l_b1" })]);
    const comments = await pat.as.query(api.app.workspaceComments, { wsId: "ws_a" });
    expect(comments!.map((c) => c.id)).toEqual(["c1"]);
    // History stays with the home board (its lines name the home board's columns).
    const activity = await pat.as.query(api.app.workspaceActivity, { wsId: "ws_a" });
    expect(activity!.filter((a) => a.taskId === "t1")).toHaveLength(0);
  });

  test("people on the home board get the task as it is, once; placements on boards they can't see stay hidden", async () => {
    const { owner, mo } = await setup();
    await apply(owner, [place("p1", "t1"), place("p2", "t1", "b_s", "l_s")]);
    const tasks = await mo.as.query(api.app.workspaceTasks, { wsId: "ws_a" });
    expect(tasks!.filter((x) => x.id === "t1")).toEqual([expect.objectContaining({ listId: "l_h1" })]);
    expect(tasks!.find((x) => x.id === "t1")).not.toHaveProperty("homeHidden");
    const placements = await mo.as.query(api.app.workspacePlacements, { wsId: "ws_a" });
    expect(placements!.map((p) => p.boardId)).toEqual(["b_b"]); // Secret is private to the owner
  });

  test("an archived board's placements are hidden and grant nothing", async () => {
    const { owner, pat } = await setup();
    await apply(owner, [place("p1", "t1"), { c: "boards", id: "b_b", op: "put", f: { archived: true } }]);
    expect(await pat.as.query(api.app.workspacePlacements, { wsId: "ws_a" })).toEqual([]);
    expect(await pat.as.query(api.app.workspaceTasks, { wsId: "ws_a" })).toEqual([]);
    await expect(apply(pat, [{ c: "comments", id: "c2", op: "put", f: { taskId: "t1", body: "hi" } }])).rejects.toThrow(/access/);
  });

  test("reports for the other board count the placed task in its column there; workspace-wide counts it once", async () => {
    const { owner, pat } = await setup();
    await apply(owner, [place("p1", "t1"), { c: "placements", id: "p1", op: "put", f: { listId: "l_bdone" } }]);
    const now = Date.now() + 60_000;
    const onB = await pat.as.query(api.reports.data, { wsId: "ws_a", weeks: 4, now, boardId: "b_b", assigneeId: null, label: null });
    expect(onB.tasks).toBe(1);
    const all = await owner.as.query(api.reports.data, { wsId: "ws_a", weeks: 4, now, boardId: null, assigneeId: null, label: null });
    expect(all.tasks).toBe(3); // t1, t2, t_sub: t1 isn't counted twice
    const designForPat = await pat.as.query(api.reports.data, { wsId: "ws_a", weeks: 4, now, boardId: "b_home", assigneeId: null, label: null });
    expect(designForPat.tasks).toBe(0);
  });
});

describe("working on a placed task", () => {
  test("someone who sees it only on the other board edits and comments, but can't move its home", async () => {
    const { t, owner, pat } = await setup();
    await apply(owner, [place("p1", "t1")]);
    await apply(owner, [{ c: "tasks", id: "t1", op: "put", f: { blockedBy: ["t2"] } }]);
    // Saving back the masked blanks (no column, labels, fields or blockers) changes nothing at home.
    await apply(pat, [{ c: "tasks", id: "t1", op: "put", f: { title: "Task t1 (API ready)", listId: "", labelIds: [], custom: {}, blockedBy: [], seriesId: null } }]);
    expect((await taskRow(t, "t1"))!).toMatchObject({ labelIds: ["lb1"], blockedBy: ["t2"], listId: "l_h1" });
    await expect(apply(pat, [{ c: "tasks", id: "t1", op: "put", f: { blockedBy: ["t_sub"] } }])).rejects.toThrow(/private to you/);
    await apply(pat, [{ c: "comments", id: "c2", op: "put", f: { taskId: "t1", body: "Endpoint is live" } }]);
    expect((await taskRow(t, "t1"))!.title).toBe("Task t1 (API ready)");
    await expect(apply(pat, [{ c: "tasks", id: "t1", op: "put", f: { listId: "l_h2" } }])).rejects.toThrow(/private to you/);
    await expect(apply(pat, [{ c: "tasks", id: "t1", op: "del" }])).rejects.toThrow(/access/);
    await expect(apply(pat, [{ c: "tasks", id: "t2", op: "put", f: { title: "nope" } }])).rejects.toThrow(/access/);
  });

  test("moving the card on the other board moves the placement, not the home column; its completion list completes the task", async () => {
    const { t, owner, pat } = await setup();
    await apply(owner, [place("p1", "t1")]);
    await apply(pat, [{ c: "placements", id: "p1", op: "put", f: { listId: "l_b2", order: 3 } }]);
    let home = await taskRow(t, "t1");
    expect(home).toMatchObject({ listId: "l_h1", done: false });
    expect((await rows(t))[0]).toMatchObject({ listId: "l_b2", order: 3 });
    await expect(apply(pat, [{ c: "placements", id: "p1", op: "put", f: { listId: "l_h2" } }])).rejects.toThrow(/column on Engineering/);
    await apply(pat, [{ c: "placements", id: "p1", op: "put", f: { listId: "l_bdone" } }]);
    home = await taskRow(t, "t1");
    expect(home).toMatchObject({ listId: "l_h1", done: true });
    expect(typeof home!.completedAt).toBe("number");
  });

  test("a rule on the other board runs when the card moves there, and moves the card, not the task", async () => {
    const { t, owner } = await setup();
    await owner.as.mutation(api.automations.save, { boardId: "b_b", name: "Building → assign me", enabled: true, trigger: { type: "moved_to_list", listId: "l_b2" }, actions: [{ type: "assign", userId: owner.userId }, { type: "move_to_list", listId: "l_bdone" }] });
    await apply(owner, [place("p1", "t1"), { c: "placements", id: "p1", op: "put", f: { listId: "l_b2" } }]);
    const home = await taskRow(t, "t1");
    expect(home!.assigneeIds).toContain(owner.userId);
    expect(home).toMatchObject({ listId: "l_h1", done: true }); // moved into Shipped, which completes
    expect((await rows(t))[0].listId).toBe("l_bdone");
  });

  test("webhooks hear a placed card's move with where it moved, and nothing when it's placed", async () => {
    const { t, owner } = await setup();
    await t.run(async (ctx) => { await ctx.db.insert("webhooks", { wsId: "ws_a", url: "https://hooks.example.test/x", secret: "s", events: ["task.created", "task.moved"], active: true, createdBy: owner.userId, createdAt: 1 } as never); });
    await apply(owner, [place("p1", "t1")]);
    const deliveries = () => t.run((ctx) => ctx.db.query("webhookDeliveries").collect());
    expect(await deliveries()).toHaveLength(0);
    await apply(owner, [{ c: "placements", id: "p1", op: "put", f: { listId: "l_b2" } }]);
    const [d] = await deliveries();
    const body = JSON.parse(d.payload);
    expect(body.type).toBe("task.moved");
    expect(body.data.task.list.id).toBe("l_h1"); // the task's own column is unchanged
    expect(body.data.details).toMatchObject({ placement: "p1", from: "l_b1", to: "l_b2", homeBoard: "b_home" });
  });
});

describe("cleanup", () => {
  test("Trash hides the placed task everywhere; purging it deletes its placements", async () => {
    const { t, owner, pat } = await setup();
    await apply(owner, [place("p1", "t1"), { c: "tasks", id: "t1", op: "del" }]);
    expect(await pat.as.query(api.app.workspaceTasks, { wsId: "ws_a" })).toEqual([]);
    await owner.as.mutation(api.platform.deleteForever, { taskId: "t1" });
    expect(await rows(t)).toHaveLength(0);
  });

  test("deleting the other board, its column, or the home board removes the placements", async () => {
    const { t, owner } = await setup();
    await apply(owner, [place("p1", "t1"), place("p2", "t2", "b_b", "l_b2"), place("p3", "t2", "b_s", "l_s")]);
    await apply(owner, [{ c: "lists", id: "l_b2", op: "del" }]);
    expect((await rows(t)).map((p) => p.cid).sort()).toEqual(["p1", "p3"]);
    await apply(owner, [{ c: "boards", id: "b_b", op: "del" }]);
    expect((await rows(t)).map((p) => p.cid)).toEqual(["p3"]);
    await apply(owner, [{ c: "boards", id: "b_home", op: "del" }]);
    expect(await rows(t)).toHaveLength(0);
  });

  test("moving the task home onto a board it was placed on leaves it there once", async () => {
    const { t, owner } = await setup();
    await apply(owner, [place("p1", "t1"), { c: "tasks", id: "t1", op: "put", f: { boardId: "b_b", listId: "l_b2", labelIds: [] } }]);
    expect(await rows(t)).toHaveLength(0);
  });
});

describe("MCP/REST and export", () => {
  test("task output lists also_on, only boards the caller can see", async () => {
    const { t, owner, mo } = await setup();
    await apply(owner, [place("p1", "t1"), place("p2", "t1", "b_s", "l_s")]);
    const forMo = await t.run(async (ctx) => {
      const { scopeFor, taskSummary } = await import("./lib/reads");
      const task = await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", "t1")).unique();
      return taskSummary(ctx, await scopeFor(ctx, mo.userId, "ws_a"), task!);
    });
    expect(forMo.also_on).toEqual([{ board_id: "b_b", list_id: "l_b1" }]);
  });

  test("a board export lists placed tasks as references; a workspace export as placements to copy", async () => {
    const { owner } = await setup();
    await apply(owner, [place("p1", "t1"), { c: "boards", id: "b_s", op: "del" }]);
    const parse = (r: { json: string | null }) => JSON.parse(r.json!);
    const board = parse(await owner.as.action(api.dataExport.exportBoard, { boardId: "b_b" }));
    expect(board.tasks).toEqual([]);
    expect(board.placements).toEqual([expect.objectContaining({ id: "p1", taskId: "t1", boardId: "b_b", listId: "l_b1", task: { key: expect.any(String), title: "Task t1" } })]);
    const ws = parse(await owner.as.action(api.dataExport.exportWorkspace, { wsId: "ws_a" }));
    const p = ws.placements.find((x: { id: string }) => x.id === "p1");
    expect(p).toMatchObject({ taskId: "t1", boardId: "b_b", listId: "l_b1" });
    expect(p).not.toHaveProperty("task");
  });
});
