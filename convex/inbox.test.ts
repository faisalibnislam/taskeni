// @vitest-environment edge-runtime
/// <reference types="vite/client" />
/*
 * The Inbox: archive and bookmark are saved on my own notifications only, and "Remind me" brings a
 * task back as a reminder notification at the chosen time (one pending reminder per task).
 */
import { convexTest } from "convex-test";
import { describe, expect, test, vi } from "vitest";
import rateLimiterTest from "@convex-dev/rate-limiter/test";
import mcpTest from "@convex-dev/mcp/test";
import presenceTest from "@convex-dev/presence/test";
import { api, internal } from "./_generated/api";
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
    const userId = await ctx.db.insert("users", { name, email: name.toLowerCase().replace(/\s+/g, ".") + "@taskeni.test", prefs: { email: "off" } });
    const sessionId = await ctx.db.insert("authSessions", { userId, expirationTime: Date.now() + 86400e3 });
    return { userId, sessionId };
  });
  return { userId, as: t.withIdentity({ subject: `${userId}|${sessionId}` }) };
}

async function setup() {
  const t = makeT();
  const me = await person(t, "Dana Fisk");
  const other = await person(t, "Mei Lin");
  const outsider = await person(t, "Sam Hill");
  await t.run(async (ctx) => {
    await ctx.db.insert("workspaces", { cid: "ws_a", name: "Team", ownerId: me.userId, taskSeq: 0 });
    await ctx.db.insert("members", { wsId: "ws_a", userId: me.userId, role: "owner", joinedAt: 0 });
    await ctx.db.insert("members", { wsId: "ws_a", userId: other.userId, role: "member", joinedAt: 0 });
    await ctx.db.insert("boards", { cid: "b_a", wsId: "ws_a", name: "Web app", visibility: "workspace", memberIds: [], labels: [], listOrder: ["l_a"], createdAt: 0, creatorId: me.userId });
    await ctx.db.insert("tasks", {
      cid: "t1", wsId: "ws_a", boardId: "b_a", listId: "l_a", order: 1, key: "TSK-1", title: "Ship the inbox",
      assigneeIds: [], labelIds: [], checklists: [], attachments: [], followers: [], dueDate: null, done: false, completedAt: null, createdAt: 0, updatedAt: 0,
    });
    await ctx.db.insert("notifications", { cid: "n1", userId: me.userId, wsId: "ws_a", kind: "comment", taskId: "t1", boardId: "b_a", actorId: other.userId, text: "commented on", at: 1, read: false });
  });
  return { t, me, other, outsider };
}
const note = (t: T, cid: string) => t.run((ctx) => ctx.db.query("notifications").withIndex("by_cid", (q) => q.eq("cid", cid)).unique());

describe("archive and bookmark", () => {
  test("saved on my notifications; nobody else can change them", async () => {
    const { t, me, other } = await setup();
    await me.as.mutation(api.sync.apply, { ops: [{ c: "notifications", id: "n1", op: "put", f: { archived: true, read: true, bookmarked: true } }] });
    expect(await note(t, "n1")).toMatchObject({ archived: true, read: true, bookmarked: true });
    await other.as.mutation(api.sync.apply, { ops: [{ c: "notifications", id: "n1", op: "put", f: { archived: false } }] });
    expect((await note(t, "n1"))!.archived).toBe(true);
  });
});

describe("remind me", () => {
  test("a reminder lands as a notification at its time; a new one replaces the old", async () => {
    vi.useFakeTimers();
    const { t, me } = await setup();
    const now = Date.now();
    await me.as.mutation(api.inbox.setReminder, { taskId: "t1", at: now + 3 * 3600e3 });
    await me.as.mutation(api.inbox.setReminder, { taskId: "t1", at: now + 3600e3 });
    const pending = await me.as.query(api.inbox.reminders, {});
    expect(pending).toHaveLength(1);
    expect(pending[0].at).toBe(now + 3600e3);
    vi.advanceTimersByTime(3600e3 + 1000);
    await t.finishInProgressScheduledFunctions();
    const reminders = await t.run((ctx) => ctx.db.query("notifications").withIndex("by_user", (q) => q.eq("userId", me.userId)).collect());
    expect(reminders.filter((n) => n.kind === "reminder")).toMatchObject([{ taskId: "t1", text: "reminded you about", read: false }]);
    expect(await me.as.query(api.inbox.reminders, {})).toEqual([]);
    // The replaced one never fires.
    vi.advanceTimersByTime(3 * 3600e3);
    await t.finishInProgressScheduledFunctions();
    const after = await t.run((ctx) => ctx.db.query("notifications").withIndex("by_user", (q) => q.eq("userId", me.userId)).collect());
    expect(after.filter((n) => n.kind === "reminder")).toHaveLength(1);
    vi.useRealTimers();
  });

  test("cancel, past times, and tasks I can't see", async () => {
    const { me, outsider } = await setup();
    const id = await me.as.mutation(api.inbox.setReminder, { taskId: "t1", at: Date.now() + 86400e3 });
    await me.as.mutation(api.inbox.clearReminder, { id });
    expect(await me.as.query(api.inbox.reminders, {})).toEqual([]);
    await expect(me.as.mutation(api.inbox.setReminder, { taskId: "t1", at: Date.now() - 3600e3 })).rejects.toThrow(/next year/);
    await expect(outsider.as.mutation(api.inbox.setReminder, { taskId: "t1", at: Date.now() + 3600e3 })).rejects.toThrow(/access/);
  });
});

describe("the apps' Inbox (convex/mobile.ts)", () => {
  const as = (userId: unknown) => ({ userId: userId as never, tokenWs: "ws_a" });

  test("lists what the Inbox shows, with the comment it's about, and counts only unread, unarchived rows", async () => {
    const { t, me, other } = await setup();
    await t.run(async (ctx) => {
      await ctx.db.insert("comments", { cid: "c1", wsId: "ws_a", boardId: "b_a", taskId: "t1", authorId: other.userId, body: "Can you check the copy?", createdAt: 2, editedAt: null, reactions: {} });
      await ctx.db.insert("notifications", { cid: "n2", userId: me.userId, wsId: "ws_a", kind: "assigned", taskId: "t1", boardId: "b_a", actorId: other.userId, text: "assigned you to", at: 3, read: false, archived: true });
      // Hidden: a task that's gone, and a kind I turned off.
      await ctx.db.insert("notifications", { cid: "n3", userId: me.userId, wsId: "ws_a", kind: "comment", taskId: "t_gone", boardId: "b_a", actorId: other.userId, text: "commented on", at: 4, read: false });
    });
    const box = await t.query(internal.mobile.notifications, as(me.userId));
    expect(box.items.map((i) => i.id)).toEqual(["n2", "n1"]);
    expect(box.unread).toBe(1);
    expect(box.items[1]).toMatchObject({ archived: false, comment: { id: "c1", body: "Can you check the copy?", likes: 0, liked: false }, task: { key: "TSK-1", board: "Web app" } });
    const home = await t.query(internal.mobile.home, { ...as(me.userId), now: Date.now() });
    expect(home.unread).toBe(1);
    await t.run(async (ctx) => {
      const u = await ctx.db.get(me.userId);
      await ctx.db.patch(me.userId, { prefs: { ...(u!.prefs as object), notify: { comments: false } } });
    });
    expect((await t.query(internal.mobile.notifications, as(me.userId))).items.map((i) => i.id)).toEqual(["n2"]);
  });

  test("archive marks read, move back, bookmark, and likes on a comment", async () => {
    const { t, me, other } = await setup();
    await t.mutation(internal.mobile.setInboxFlag, { ...as(me.userId), ids: ["n1"], field: "archived", value: true });
    expect(await note(t, "n1")).toMatchObject({ archived: true, read: true });
    await t.mutation(internal.mobile.setInboxFlag, { ...as(me.userId), all: true, field: "archived", value: false });
    expect((await note(t, "n1"))!.archived).toBe(false);
    await t.mutation(internal.mobile.setInboxFlag, { ...as(me.userId), ids: ["n1"], field: "bookmarked", value: true });
    expect((await note(t, "n1"))!.bookmarked).toBe(true);
    // Someone else's ids change nothing.
    expect(await t.mutation(internal.mobile.setInboxFlag, { ...as(other.userId), ids: ["n1"], field: "read", value: false })).toEqual({ changed: 0, ids: [] });

    await t.run((ctx) => ctx.db.insert("comments", { cid: "c1", wsId: "ws_a", boardId: "b_a", taskId: "t1", authorId: other.userId, body: "Done?", createdAt: 1, editedAt: null, reactions: { agree: [other.userId] } }));
    expect(await t.mutation(internal.mobile.likeComment, { ...as(me.userId), comment: "c1" })).toEqual({ liked: true, likes: 1 });
    const c = await t.run((ctx) => ctx.db.query("comments").withIndex("by_cid", (q) => q.eq("cid", "c1")).unique());
    expect(c!.reactions).toEqual({ agree: [other.userId], like: [me.userId] });
    expect(await t.mutation(internal.mobile.likeComment, { ...as(me.userId), comment: "c1" })).toEqual({ liked: false, likes: 0 });
  });

  test("reminders through the apps", async () => {
    const { t, me } = await setup();
    const at = Date.now() + 86400e3;
    const r = await t.mutation(internal.mobile.setReminder, { ...as(me.userId), task: "TSK-1", at });
    expect(r).toMatchObject({ task_id: "t1", at });
    expect((await t.query(internal.mobile.notifications, as(me.userId))).reminders).toEqual([{ id: r.id, task_id: "t1", at }]);
    await t.mutation(internal.mobile.clearReminder, { ...as(me.userId), id: r.id });
    expect((await t.query(internal.mobile.notifications, as(me.userId))).reminders).toEqual([]);
  });
});

describe("Home's cards about my own work (convex/mobile.ts → myHome)", () => {
  test("week ahead, waiting on me, done lately and following", async () => {
    const { t, me, other } = await setup();
    const today = "2026-10-29";
    const now = Date.parse(today + "T12:00:00Z");
    const task = (cid: string, f: Record<string, unknown>) => ({
      cid, wsId: "ws_a", boardId: "b_a", listId: "l_a", order: 1, key: cid.toUpperCase(), title: "Task " + cid,
      assigneeIds: [] as string[], labelIds: [], checklists: [], attachments: [], followers: [] as string[], dueDate: null, done: false, completedAt: null, createdAt: 0, updatedAt: 0, ...f,
    });
    await t.run(async (ctx) => {
      await ctx.db.insert("lists", { cid: "l_r", wsId: "ws_a", boardId: "b_a", name: "In review", order: 2 } as never);
      await ctx.db.insert("tasks", task("m1", { assigneeIds: [me.userId], dueDate: "2026-10-30" }) as never);
      await ctx.db.insert("tasks", task("m2", { assigneeIds: [me.userId], dueDate: "2026-10-20" }) as never);
      await ctx.db.insert("tasks", task("m3", { assigneeIds: [me.userId], done: true, completedAt: now - 3600e3, settledAt: now - 3600e3 }) as never);
      await ctx.db.insert("tasks", task("o1", { assigneeIds: [other.userId], blockedBy: ["m1"] }) as never);
      await ctx.db.insert("tasks", task("o2", { assigneeIds: [other.userId], createdBy: me.userId, listId: "l_r" }) as never);
      await ctx.db.insert("tasks", task("f1", { assigneeIds: [other.userId], followers: [me.userId] }) as never);
      await ctx.db.insert("activity", { cid: "a1", wsId: "ws_a", boardId: "b_a", taskId: "f1", userId: other.userId, text: "moved this to Doing", at: now - 7200e3 });
    });
    const h = await t.query(internal.mobile.myHome, { userId: me.userId as never, tokenWs: "ws_a", now, today, offset: 0 });
    expect(h.week[1].tasks.map((x) => x.id)).toEqual(["m1"]);
    expect(h.overdue.map((x) => x.id)).toEqual(["m2"]);
    expect(h.blocking).toMatchObject([{ task: { id: "m1" }, waiting: [{ id: "o1" }] }]);
    expect(h.review.map((x) => x.id)).toEqual(["o2"]);
    expect(h.done.count).toBe(1);
    expect(h.following).toMatchObject([{ id: "a1", focus: "a-a1", text: "moved this to Doing", task: { id: "f1" } }]);
  });
});

describe("checklist items from the apps", () => {
  test("tick, rename and delete one item; empty text and outsiders are refused", async () => {
    const { t, me, outsider } = await setup();
    await t.run(async (ctx) => {
      const task = await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", "t1")).unique();
      await ctx.db.patch(task!._id, { checklists: [{ id: "cl1", title: "Checklist", items: [{ id: "i1", text: "Analysis", done: false }, { id: "i2", text: "Write up", done: false }] }] });
    });
    const as = (u: string) => ({ userId: u as never, tokenWs: "ws_a", task: "t1" });
    const items = async () => (await t.run((ctx) => ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", "t1")).unique()))!.checklists[0].items;
    await t.mutation(internal.mobile.setChecklistItem, { ...as(me.userId), item: "i1", done: true });
    await t.mutation(internal.mobile.setChecklistItem, { ...as(me.userId), item: "i1", text: "  Market analysis " });
    expect(await items()).toMatchObject([{ id: "i1", text: "Market analysis", done: true }, { id: "i2" }]);
    await expect(t.mutation(internal.mobile.setChecklistItem, { ...as(me.userId), item: "i1", text: "   " })).rejects.toThrow(/some text/);
    await t.mutation(internal.mobile.setChecklistItem, { ...as(me.userId), item: "i2", remove: true });
    expect((await items()).map((i) => i.id)).toEqual(["i1"]);
    await expect(t.mutation(internal.mobile.setChecklistItem, { ...as(outsider.userId), item: "i1", remove: true })).rejects.toThrow();
  });
});
