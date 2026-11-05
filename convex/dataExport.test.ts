// @vitest-environment edge-runtime
/// <reference types="vite/client" />
/*
 * Full export and nightly backups: who can export what, what the file holds (and leaves out),
 * and the Business backups (made nightly, kept 30 days, listed for owners and admins only).
 */
import { convexTest } from "convex-test";
import { afterEach, beforeEach, describe, expect, test, vi } from "vitest";
import rateLimiterTest from "@convex-dev/rate-limiter/test";
import mcpTest from "@convex-dev/mcp/test";
import presenceTest from "@convex-dev/presence/test";
import { api, internal } from "./_generated/api";
import schema from "./schema";
import { addVote } from "./lib/votes";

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

// Under 24 days: convex-test runs scheduled jobs on real timers, which overflow beyond that.
const SOON = new Date(Date.now() + 10 * 86400e3).toISOString().slice(0, 10);

async function setup(plan: "free" | "pro" | "business" = "business") {
  const t = makeT();
  const owner = await person(t, "Dana Reyes");
  const member = await person(t, "Priya Shah");
  const guest = await person(t, "Gus Client");
  await apply(owner, [
    { c: "workspaces", id: "ws_a", op: "put", f: { name: "Team", timezone: "UTC" } },
    { c: "boards", id: "b_a", op: "put", f: { wsId: "ws_a", name: "Roadmap", visibility: "workspace", memberIds: [owner.userId], labels: [{ id: "lb1", name: "Bug", tone: "danger" }], listOrder: ["l_in", "l_done"], completionListId: "l_done", guide: "# Rules", listTotals: { source: "estimate", op: "sum" }, votes: true } },
    { c: "lists", id: "l_in", op: "put", f: { boardId: "b_a", name: "Ideas", order: 0, staleDays: 5 } },
    { c: "lists", id: "l_done", op: "put", f: { boardId: "b_a", name: "Done", order: 1 } },
    { c: "boards", id: "b_priv", op: "put", f: { wsId: "ws_a", name: "Owner only", visibility: "private", memberIds: [owner.userId], labels: [], listOrder: ["l_p"] } },
    { c: "lists", id: "l_p", op: "put", f: { boardId: "b_priv", name: "Mine", order: 0 } },
    task("t1", { labelIds: ["lb1"], estimate: 60, timeLogs: [{ id: "tl1", userId: owner.userId, minutes: 15, at: 1, billable: true }] }),
    task("t2", { order: 1, parentId: "t1", blockedBy: ["t1"] }),
    task("t3", { listId: "l_in", order: 2, snoozedUntil: SOON }),
    { c: "tasks", id: "tp", op: "put", f: { boardId: "b_priv", listId: "l_p", order: 0, title: "Secret plan", assigneeIds: [], labelIds: [], checklists: [], attachments: [], followers: [], done: false } },
    { c: "comments", id: "c1", op: "put", f: { taskId: "t1", body: "First!" } },
    { c: "comments", id: "cp", op: "put", f: { taskId: "tp", body: "Private note" } },
    { c: "tasks", id: "t1", op: "put", f: { listId: "l_done", order: 0 } },
  ]);
  await t.run(async (ctx) => {
    await ctx.db.insert("members", { wsId: "ws_a", userId: member.userId, role: "member", joinedAt: Date.now() });
    await ctx.db.insert("members", { wsId: "ws_a", userId: guest.userId, role: "guest", joinedAt: Date.now() });
    const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", "ws_a")).unique();
    await ctx.db.patch(ws!._id, { plan });
    const b = await ctx.db.query("boards").withIndex("by_cid", (q) => q.eq("cid", "b_a")).unique();
    await ctx.db.patch(b!._id, { inboundToken: "inbound-secret-123" });
    await ctx.db.insert("forms", { wsId: "ws_a", boardId: "b_a", token: "form-token-xyz", enabled: true, title: "Ideas", intro: "", listId: "l_in", fieldIds: [], createdBy: owner.userId });
    await ctx.db.insert("shareLinks", { wsId: "ws_a", boardId: "b_a", tokenHash: "share-hash-abc", prefix: "abc", createdBy: owner.userId, createdAt: 1, expiresAt: null, showPeople: false, views: 0, revokedAt: null });
    await addVote(ctx, { wsId: "ws_a", boardId: "b_a", taskId: "t3", voterKind: "public", voterId: "h", email: "visitor@else.test", createdAt: 1 });
    await addVote(ctx, { wsId: "ws_a", boardId: "b_a", taskId: "t3", voterKind: "member", voterId: member.userId, createdAt: 1 });
  });
  return { t, owner, member, guest };
}

const parse = (r: { json: string | null }) => JSON.parse(r.json!);

/** The file behind a storage link (convex-test's links end in the file's sha256). */
async function fetchStored(t: T, url: string) {
  const sha = url.slice(url.indexOf("/api/storage/") + "/api/storage/".length);
  const text = await t.run(async (ctx) => {
    const meta = (await ctx.db.system.query("_storage").collect()).find((m) => m.sha256 === sha);
    return await (await ctx.storage.get(meta!._id))!.text();
  });
  return { text: async () => text };
}

describe("export", () => {
  test("owners export the workspace: every field, the boards they can see, no secrets", async () => {
    const { t, owner, member } = await setup();
    const r = await owner.as.action(api.dataExport.exportWorkspace, { wsId: "ws_a" });
    expect(r.name).toMatch(/^Team \d{4}-\d{2}-\d{2}\.json$/);
    const doc = parse(r);
    expect(doc).toMatchObject({ format: "taskeni-export", version: 1, scope: "workspace", workspace: { id: "ws_a", name: "Team", plan: "business" } });
    expect(doc.boards.map((b: { id: string }) => b.id).sort()).toEqual(["b_a", "b_priv"]);
    const t1 = doc.tasks.find((x: { id: string }) => x.id === "t1");
    expect(t1).toMatchObject({ key: expect.any(String), estimate: 60, labelIds: ["lb1"], listId: "l_done" });
    expect(t1.timeLogs[0].billable).toBe(true);
    expect(t1.listTime).toEqual({ l_in: expect.any(Number) }); // time in columns (server-owned) comes along
    expect(t1.listEnteredAt).toEqual(expect.any(Number));
    expect(doc.tasks.find((x: { id: string }) => x.id === "t3").votes).toEqual({ team: 1, visitors: 1 });
    expect(doc.tasks.find((x: { id: string }) => x.id === "t3").snoozedUntil).toBe(SOON);
    expect(doc.tasks.find((x: { id: string }) => x.id === "t2")).toMatchObject({ parentId: "t1", blockedBy: ["t1"] });
    const board = doc.boards.find((b: { id: string }) => b.id === "b_a");
    expect(board).toMatchObject({ guide: "# Rules", listTotals: { source: "estimate", op: "sum" }, votes: true });
    expect(doc.lists.find((l: { id: string }) => l.id === "l_in").staleDays).toBe(5);
    expect(doc.comments.map((c: { body: string }) => c.body).sort()).toEqual(["First!", "Private note"]);
    expect(doc.forms).toEqual([{ boardId: "b_a", enabled: true, title: "Ideas", intro: "", listId: "l_in", fieldIds: [] }]);
    expect(doc.people.map((p: { email: string }) => p.email).sort()).toEqual(["dana.reyes@taskeni.test", "gus.client@taskeni.test", "priya.shah@taskeni.test"]);
    expect(doc.counts).toMatchObject({ boards: 2, tasks: 4, comments: 2 });
    for (const secret of ["inbound-secret-123", "form-token-xyz", "share-hash-abc", "visitor@else.test", "inboundToken"]) expect(r.json).not.toContain(secret);
    // Members can't export the whole workspace.
    await expect(member.as.action(api.dataExport.exportWorkspace, { wsId: "ws_a" })).rejects.toThrow(/owner or an admin/);
    // An admin who isn't on a private board doesn't get it.
    await t.run(async (ctx) => {
      const m = await ctx.db.query("members").withIndex("by_ws_and_user", (q) => q.eq("wsId", "ws_a").eq("userId", member.userId)).unique();
      await ctx.db.patch(m!._id, { role: "admin" });
    });
    const admin = parse(await member.as.action(api.dataExport.exportWorkspace, { wsId: "ws_a" }));
    expect(admin.boards.map((b: { id: string }) => b.id)).toEqual(["b_a"]);
    expect(admin.comments.map((c: { body: string }) => c.body)).toEqual(["First!"]);
    expect(admin.tasks.some((x: { title: string }) => x.title === "Secret plan")).toBe(false);
  });

  test("anyone who can see a board exports it; others can't", async () => {
    const { owner, member, guest } = await setup("free");
    const doc = parse(await member.as.action(api.dataExport.exportBoard, { boardId: "b_a" }));
    expect(doc.scope).toBe("board");
    expect(doc.boards.map((b: { id: string }) => b.id)).toEqual(["b_a"]);
    expect(doc.tasks).toHaveLength(3);
    expect(doc.comments).toHaveLength(1);
    await expect(member.as.action(api.dataExport.exportBoard, { boardId: "b_priv" })).rejects.toThrow(/access/);
    await expect(guest.as.action(api.dataExport.exportBoard, { boardId: "b_a" })).rejects.toThrow(/access/);
    expect(parse(await owner.as.action(api.dataExport.exportBoard, { boardId: "b_priv" })).tasks[0].title).toBe("Secret plan");
  });

  test("tasks in Trash stay out", async () => {
    const { owner } = await setup();
    await apply(owner, [{ c: "tasks", id: "t3", op: "del" }]);
    const doc = parse(await owner.as.action(api.dataExport.exportBoard, { boardId: "b_a" }));
    expect(doc.tasks.map((x: { id: string }) => x.id).sort()).toEqual(["t1", "t2"]);
  });
});

describe("nightly backups", () => {
  beforeEach(() => { vi.useFakeTimers(); });
  afterEach(() => { vi.useRealTimers(); });

  test("Business workspaces get one a night with every board; others get none", async () => {
    const { t, owner, member } = await setup("business");
    // A second workspace on Free.
    await apply(member, [{ c: "workspaces", id: "ws_free", op: "put", f: { name: "Side", timezone: "UTC" } }]);
    await t.mutation(internal.dataExport.planBackups, {});
    await t.finishAllScheduledFunctions(vi.runAllTimers);
    const rows = await t.run((ctx) => ctx.db.query("backups").collect());
    expect(rows.map((r) => r.wsId)).toEqual(["ws_a"]);
    expect(rows[0].counts).toMatchObject({ boards: 2, tasks: 4, comments: 2 });
    expect(rows[0].boards!.map((b) => b.name).sort()).toEqual(["Owner only", "Roadmap"]);
    const file = await t.run(async (ctx) => (await ctx.storage.get(rows[0].storageId))!.text());
    expect(JSON.parse(file)).toMatchObject({ format: "taskeni-export", scope: "backup" });

    const list = await owner.as.query(api.dataExport.backups, { wsId: "ws_a" });
    expect(list).toMatchObject({ business: true, canManage: true });
    expect(list!.rows).toHaveLength(1);
    expect(list!.rows[0]).toMatchObject({ counts: { boards: 2, tasks: 4, comments: 2 }, size: expect.any(Number) });
    expect(list!.rows[0]).not.toHaveProperty("url"); // the stored file is never handed out
    // The owner sees every board, so their copy is the whole backup.
    const link = await owner.as.action(api.dataExport.backupFile, { backupId: list!.rows[0].id as never });
    const whole = JSON.parse(await (await fetchStored(t, link.url)).text());
    expect(whole.boards.map((b: { id: string }) => b.id).sort()).toEqual(["b_a", "b_priv"]);
    // Members see that backups exist but not the files (they hold private boards too).
    expect(await member.as.query(api.dataExport.backups, { wsId: "ws_a" })).toEqual({ business: true, canManage: false, rows: [] });
    await expect(member.as.action(api.dataExport.backupFile, { backupId: list!.rows[0].id as never })).rejects.toThrow(/owner or an admin/);
  });

  test("an admin who isn't on a private board never gets it from a backup: not in the list, not in the file", async () => {
    const { t, owner, member } = await setup("business");
    await t.run(async (ctx) => {
      const m = await ctx.db.query("members").withIndex("by_ws_and_user", (q) => q.eq("wsId", "ws_a").eq("userId", member.userId)).unique();
      await ctx.db.patch(m!._id, { role: "admin" });
    });
    // A task of the private board also shows on Roadmap: the admin sees it there, masked, as a reference.
    await t.run(async (ctx) => {
      await ctx.db.insert("placements", { cid: "p1", wsId: "ws_a", taskId: "tp", boardId: "b_a", listId: "l_in", order: 9, createdBy: owner.userId, createdAt: 1 });
    });
    await t.action(internal.dataExport.backupWorkspace, { wsId: "ws_a" });
    const list = await member.as.query(api.dataExport.backups, { wsId: "ws_a" });
    const row = list!.rows[0];
    expect(row.boards.map((b) => b.name)).toEqual(["Roadmap"]);
    expect(row.counts).toEqual({ boards: 1, tasks: 3, comments: 1 });
    expect(row.size).toBeNull();
    const link = await member.as.action(api.dataExport.backupFile, { backupId: row.id as never });
    const text = await (await fetchStored(t, link.url)).text();
    const doc = JSON.parse(text);
    expect(doc.boards.map((b: { id: string }) => b.id)).toEqual(["b_a"]);
    expect(doc.lists.map((l: { id: string }) => l.id).sort()).toEqual(["l_done", "l_in"]);
    expect(doc.tasks.map((x: { id: string }) => x.id).sort()).toEqual(["t1", "t2", "t3"]);
    expect(doc.comments.map((c: { body: string }) => c.body)).toEqual(["First!"]);
    expect(doc.placements).toEqual([expect.objectContaining({ id: "p1", taskId: "tp", task: { key: expect.any(String), title: "Secret plan" } })]);
    expect(doc.counts).toMatchObject({ boards: 1, tasks: 3, comments: 1 });
    for (const secret of ["Owner only", "Private note", "l_p", "storageId"]) expect(text).not.toContain(secret);
    // Deleted since: the backup still knows it was private, so it stays hidden.
    await apply(owner, [{ c: "boards", id: "b_priv", op: "del" }]);
    expect((await member.as.query(api.dataExport.backups, { wsId: "ws_a" }))!.rows[0].boards.map((b) => b.name)).toEqual(["Roadmap"]);
    expect(JSON.parse(await (await fetchStored(t, (await member.as.action(api.dataExport.backupFile, { backupId: row.id as never })).url)).text()).boards).toHaveLength(1);
    // A board made private since goes by how it is now.
    await apply(owner, [{ c: "boards", id: "b_a", op: "put", f: { visibility: "private", memberIds: [owner.userId] } }]);
    expect((await member.as.query(api.dataExport.backups, { wsId: "ws_a" }))!.rows[0].boards).toEqual([]);
  });

  test("backups older than 30 days are removed with their files", async () => {
    const { t, owner } = await setup("business");
    const oldId = await t.run(async (ctx) => {
      const storageId = await ctx.storage.store(new Blob(["{}"]));
      return await ctx.db.insert("backups", { wsId: "ws_a", storageId, createdAt: Date.now() - 31 * 86400e3, size: 2, counts: { boards: 0, lists: 0, tasks: 0, comments: 0, attachments: 0 } });
    });
    const recent = await t.run(async (ctx) => {
      const storageId = await ctx.storage.store(new Blob(["{}"]));
      return await ctx.db.insert("backups", { wsId: "ws_a", storageId, createdAt: Date.now() - 29 * 86400e3, size: 2, counts: { boards: 0, lists: 0, tasks: 0, comments: 0, attachments: 0 } });
    });
    const oldFile = (await t.run((ctx) => ctx.db.get(oldId)))!.storageId;
    await t.action(internal.dataExport.backupWorkspace, { wsId: "ws_a" });
    const left = await t.run((ctx) => ctx.db.query("backups").collect());
    expect(left.map((r) => r._id)).toContain(recent);
    expect(left.map((r) => r._id)).not.toContain(oldId);
    expect(left).toHaveLength(2);
    expect(await t.run((ctx) => ctx.storage.get(oldFile))).toBeNull();
    expect((await owner.as.query(api.dataExport.backups, { wsId: "ws_a" }))!.rows).toHaveLength(2);
  });

  test("the list says when the plan doesn't include backups", async () => {
    const { t, owner } = await setup("pro");
    await t.action(internal.dataExport.backupWorkspace, { wsId: "ws_a" }); // skipped: not Business
    expect(await t.run((ctx) => ctx.db.query("backups").collect())).toEqual([]);
    expect(await owner.as.query(api.dataExport.backups, { wsId: "ws_a" })).toEqual({ business: false, canManage: true, rows: [] });
  });
});
