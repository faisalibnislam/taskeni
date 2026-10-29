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
