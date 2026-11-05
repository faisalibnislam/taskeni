// @vitest-environment edge-runtime
/// <reference types="vite/client" />
/*
 * Files belong to a workspace (convex/lib/uploads.ts): a task can only point at a file of its own
 * workspace, however the storage id reached the client. Copies within a workspace, request forms,
 * exports (no storage ids) and imports back into the same workspace keep working, and the daily
 * clean-up never deletes a file something still points at.
 */
import { convexTest } from "convex-test";
import { afterEach, describe, expect, test, vi } from "vitest";
import rateLimiterTest from "@convex-dev/rate-limiter/test";
import mcpTest from "@convex-dev/mcp/test";
import presenceTest from "@convex-dev/presence/test";
import { api, internal } from "./_generated/api";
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
    const userId = await ctx.db.insert("users", { name, email: name.toLowerCase().replace(/\s+/g, ".") + "@taskeni.test" });
    const sessionId = await ctx.db.insert("authSessions", { userId, expirationTime: Date.now() + 86400e3 });
    return { userId, sessionId };
  });
  return { userId, as: t.withIdentity({ subject: `${userId}|${sessionId}` }) };
}
type Person = Awaited<ReturnType<typeof person>>;
type Op = { c: string; id: string; op: "put" | "del"; f?: Record<string, unknown> };
const apply = (who: Person, ops: Op[]) => who.as.mutation(api.sync.apply, { ops: ops as never });
const task = (id: string, boardId: string, listId: string, extra: Record<string, unknown> = {}): Op => ({
  c: "tasks", id, op: "put",
  f: { boardId, listId, order: 0, title: "Task " + id, assigneeIds: [], labelIds: [], checklists: [], attachments: [], followers: [], done: false, ...extra },
});
const file = (id: string, storageId: Id<"_storage">, extra: Record<string, unknown> = {}) => ({ id, name: id + ".pdf", mime: "application/pdf", size: 3, storageId, ...extra });

async function setup() {
  const t = makeT();
  const ana = await person(t, "Ana Owner");
  const mo = await person(t, "Mo Member");
  const eve = await person(t, "Eve Elsewhere");
  await apply(ana, [
    { c: "workspaces", id: "ws_a", op: "put", f: { name: "Team", timezone: "UTC" } },
    { c: "boards", id: "b_a", op: "put", f: { wsId: "ws_a", name: "Roadmap", visibility: "workspace", memberIds: [ana.userId], labels: [], listOrder: ["l_a"] } },
    { c: "lists", id: "l_a", op: "put", f: { boardId: "b_a", name: "To do", order: 0 } },
    { c: "boards", id: "b_priv", op: "put", f: { wsId: "ws_a", name: "Private", visibility: "private", memberIds: [ana.userId], labels: [], listOrder: ["l_p"] } },
    { c: "lists", id: "l_p", op: "put", f: { boardId: "b_priv", name: "Mine", order: 0 } },
  ]);
  await apply(eve, [
    { c: "workspaces", id: "ws_b", op: "put", f: { name: "Other", timezone: "UTC" } },
    { c: "boards", id: "b_b", op: "put", f: { wsId: "ws_b", name: "Theirs", visibility: "workspace", memberIds: [eve.userId], labels: [], listOrder: ["l_b"] } },
    { c: "lists", id: "l_b", op: "put", f: { boardId: "b_b", name: "To do", order: 0 } },
  ]);
  await t.run((ctx) => ctx.db.insert("members", { wsId: "ws_a", userId: mo.userId, role: "member", joinedAt: Date.now() }));
  return { t, ana, mo, eve };
}

const store = (t: T, text = "pdf") => t.run((ctx) => ctx.storage.store(new Blob([text])));
const taskRow = (t: T, cid: string) => t.run((ctx) => ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", cid)).unique());
const files = async (t: T, cid: string) => ((await taskRow(t, cid))?.attachments ?? []).map((a) => a.storageId);

afterEach(() => { vi.useRealTimers(); });

/** Moves the clock past the window in which a fresh upload can be claimed. */
function later(hours = 2) {
  vi.useFakeTimers({ toFake: ["Date"] });
  vi.setSystemTime(Date.now() + hours * 3600e3);
}

describe("which files a task may point at", () => {
  test("a fresh upload belongs to the first workspace that attaches it; nobody else can use it", async () => {
    const { t, ana, eve } = await setup();
    const sid = await store(t);
    await apply(ana, [task("t1", "b_a", "l_a", { attachments: [file("f1", sid)] })]);
    expect(await files(t, "t1")).toEqual([sid]);
    expect(await t.run((ctx) => ctx.db.query("uploads").collect())).toEqual([expect.objectContaining({ storageId: sid, wsId: "ws_a", uploaderId: ana.userId })]);
    // Someone in another workspace who learned the id gets nothing: not on a new task, not on an existing one.
    await apply(eve, [task("e1", "b_b", "l_b", { attachments: [file("x1", sid)] })]);
    expect(await files(t, "e1")).toEqual([]);
    await apply(eve, [{ c: "tasks", id: "e1", op: "put", f: { attachments: [file("x2", sid)] } }]);
    expect(await files(t, "e1")).toEqual([]);
    expect(JSON.stringify(await eve.as.query(api.app.workspaceTasks, { wsId: "ws_b" }))).not.toContain(sid);
  });

  test("an older file nobody recorded can't be claimed; copies inside its workspace work once it's recorded", async () => {
    const { t, ana, eve } = await setup();
    const sid = await store(t);
    // A task from before `uploads` existed.
    await apply(ana, [task("t1", "b_a", "l_a")]);
    await t.run(async (ctx) => {
      const row = await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", "t1")).unique();
      await ctx.db.patch(row!._id, { attachments: [file("f1", sid)] });
    });
    later();
    await apply(eve, [task("e1", "b_b", "l_b", { attachments: [file("x1", sid)] })]);
    expect(await files(t, "e1")).toEqual([]);
    // The task that has it keeps it through edits.
    await apply(ana, [{ c: "tasks", id: "t1", op: "put", f: { title: "Renamed", attachments: [file("f1", sid), ] } }]);
    expect(await files(t, "t1")).toEqual([sid]);
    // After the backfill, a duplicate in the same workspace keeps the file; the other workspace still can't.
    await t.mutation(internal.migrations.backfillUploads, {});
    await apply(ana, [task("t2", "b_a", "l_a", { attachments: [file("f2", sid)] })]);
    expect(await files(t, "t2")).toEqual([sid]);
    await apply(eve, [task("e2", "b_b", "l_b", { attachments: [file("x2", sid)] })]);
    expect(await files(t, "e2")).toEqual([]);
  });

  test("request forms take only a file uploaded just now, never a workspace's file", async () => {
    const { t, ana, eve } = await setup();
    const { token } = await ana.as.mutation(api.forms.save, { boardId: "b_a", enabled: true, title: "Requests", intro: "", listId: "l_a", fieldIds: [] });
    const fresh = await store(t, "screenshot");
    const r = await t.mutation(api.forms.submit, { token, email: "v@example.com", title: "Broken", details: "", file: { storageId: fresh, name: "shot.png" }, elapsedMs: 5000 });
    const made = await t.run((ctx) => ctx.db.query("tasks").withIndex("by_ws_and_key", (q) => q.eq("wsId", "ws_a").eq("key", r.key!)).unique());
    expect(made!.attachments.map((a) => a.storageId)).toEqual([fresh]);
    // Another workspace's file can't be slipped in through the form.
    const theirs = await store(t, "their file");
    await apply(eve, [task("e1", "b_b", "l_b", { attachments: [file("x1", theirs)] })]);
    await expect(t.mutation(api.forms.submit, { token, email: "v2@example.com", title: "Sneaky", details: "", file: { storageId: theirs, name: "x.pdf" }, elapsedMs: 5000 })).rejects.toThrow(/Pick it again/);
  });
});

describe("export and import", () => {
  test("exports carry no storage ids; importing back into the same workspace finds the files on the server", async () => {
    const { t, ana, mo, eve } = await setup();
    const sid = await store(t);
    const priv = await store(t, "private");
    await apply(ana, [
      task("t1", "b_a", "l_a", { attachments: [file("f1", sid)] }),
      task("tp", "b_priv", "l_p", { attachments: [file("fp", priv)] }),
    ]);
    const r = await ana.as.action(api.dataExport.exportBoard, { boardId: "b_a" });
    expect(r.json).not.toContain("storageId");
    expect(r.json).not.toContain(sid);
    expect(JSON.parse(r.json!).tasks[0].attachments[0]).toMatchObject({ id: "f1", name: "f1.pdf", url: expect.any(String) });
    // The importer names the original attachment; the server looks the file up there.
    const imported = (id: string) => ({ id, name: "f1.pdf", from: { taskId: "t1", attachmentId: "f1" } });
    await apply(mo, [task("t1_copy", "b_a", "l_a", { attachments: [imported("n1")] })]);
    expect(await files(t, "t1_copy")).toEqual([sid]);
    // Not across workspaces, and not from a board the importer can't see.
    await apply(eve, [task("e1", "b_b", "l_b", { attachments: [imported("n2")] })]);
    expect(await files(t, "e1")).toEqual([]);
    await apply(mo, [task("t2", "b_a", "l_a", { attachments: [{ id: "n3", name: "p.pdf", from: { taskId: "tp", attachmentId: "fp" } }] })]);
    expect(await files(t, "t2")).toEqual([]);
  });
});

describe("the daily file clean-up", () => {
  test("a file goes only when nothing in its workspace still points at it", async () => {
    const { t, ana } = await setup();
    const shared = await store(t, "shared");
    const templated = await store(t, "templated");
    const alone = await store(t, "alone");
    await apply(ana, [
      task("t1", "b_a", "l_a", { attachments: [file("f1", shared), file("f2", templated), file("f3", alone)] }),
      task("t2", "b_a", "l_a", { attachments: [file("g1", shared)] }), // a duplicate
      { c: "boards", id: "b_a", op: "put", f: { templates: [{ id: "tpl", name: "Bug", attachments: [file("h1", templated)] }] } },
    ]);
    await apply(ana, [{ c: "tasks", id: "t1", op: "put", f: { attachments: [] } }]);
    later(31 * 24);
    await t.mutation(internal.platform.purge, {});
    const exists = (id: Id<"_storage">) => t.run(async (ctx) => !!(await ctx.db.system.get("_storage", id)));
    expect(await exists(shared)).toBe(true); // still on t2
    expect(await exists(templated)).toBe(true); // still in a board template
    expect(await exists(alone)).toBe(false);
    expect((await t.run((ctx) => ctx.db.query("uploads").collect())).map((u) => u.storageId).sort()).toEqual([shared, templated].sort());
  });
});
