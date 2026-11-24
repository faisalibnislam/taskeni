// @vitest-environment edge-runtime
/// <reference types="vite/client" />
/*
 * The apps' Inbox in pages (convex/mobile.ts → notifications): `pageSize` rows after the cursor
 * `before`, with `next` for the page after; the unread count covers every row, and a request
 * without paging is the older apps' one-shot list. Pages are read from the index down, not cut from
 * the whole Inbox, and "Mark all read" reaches every unread row and says which ones it changed.
 */
import { convexTest } from "convex-test";
import { describe, expect, test } from "vitest";
import rateLimiterTest from "@convex-dev/rate-limiter/test";
import mcpTest from "@convex-dev/mcp/test";
import presenceTest from "@convex-dev/presence/test";
import { internal } from "./_generated/api";
import schema from "./schema";

const modules = import.meta.glob("./**/*.ts");

async function setup(count: number) {
  const t = convexTest(schema, modules);
  rateLimiterTest.register(t);
  mcpTest.register(t);
  presenceTest.register(t);
  const userId = await t.run(async (ctx) => {
    const me = await ctx.db.insert("users", { name: "Dana Fisk", email: "dana@taskeni.test", prefs: { email: "off" } });
    await ctx.db.insert("workspaces", { cid: "ws_a", name: "Team", ownerId: me, taskSeq: 0 });
    await ctx.db.insert("members", { wsId: "ws_a", userId: me, role: "owner", joinedAt: 0 });
    await ctx.db.insert("boards", { cid: "b_a", wsId: "ws_a", name: "Web app", visibility: "workspace", memberIds: [], labels: [], listOrder: ["l_a"], createdAt: 0, creatorId: me });
    await ctx.db.insert("tasks", {
      cid: "t1", wsId: "ws_a", boardId: "b_a", listId: "l_a", order: 1, key: "TSK-1", title: "Ship the inbox",
      assigneeIds: [], labelIds: [], checklists: [], attachments: [], followers: [], dueDate: null, done: false, completedAt: null, createdAt: 0, updatedAt: 0,
    });
    // n0 is the oldest; every third one is read.
    for (let i = 0; i < count; i++) {
      await ctx.db.insert("notifications", { cid: `n${i}`, userId: me, wsId: "ws_a", kind: "assigned", taskId: "t1", boardId: "b_a", text: "assigned you to", at: i, read: i % 3 === 0 });
    }
    // Not in the Inbox: another workspace's update, between the others.
    await ctx.db.insert("notifications", { cid: "elsewhere", userId: me, wsId: "ws_b", kind: "system", text: "elsewhere", at: count, read: false });
    return me;
  });
  return { t, args: { userId, tokenWs: "ws_a" } };
}

async function creationOf(t: Awaited<ReturnType<typeof setup>>["t"], cid: string) {
  return (await t.run((ctx) => ctx.db.query("notifications").withIndex("by_cid", (q) => q.eq("cid", cid)).unique()))!._creationTime;
}

describe("the apps' Inbox in pages", () => {
  test("pages run newest first with no gaps or repeats, and stop with next null", async () => {
    const { t, args } = await setup(25);
    const seen: string[] = [];
    let before: number | undefined;
    for (let page = 0; page < 10; page++) {
      const box = await t.query(internal.mobile.notifications, { ...args, pageSize: 10, before });
      expect(box.unread).toBe(16); // all 25 rows, not this page: 25 - 9 read
      seen.push(...box.items.map((i) => i.id));
      if (box.next === null) break;
      before = box.next;
    }
    expect(seen).toEqual(Array.from({ length: 25 }, (_, i) => `n${24 - i}`));
  });

  test("the default page is 60 rows and pages are at most 200", async () => {
    const { t, args } = await setup(205);
    const first = await t.query(internal.mobile.notifications, { ...args, pageSize: 60 });
    expect(first.items).toHaveLength(60);
    expect(first.next).not.toBeNull();
    const cursorOnly = await t.query(internal.mobile.notifications, { ...args, before: first.next! });
    expect(cursorOnly.items).toHaveLength(60);
    expect(cursorOnly.items[0].id).toBe("n144");
    const big = await t.query(internal.mobile.notifications, { ...args, pageSize: 1000 });
    expect(big.items).toHaveLength(200);
  });

  test("a page reads only about its own rows, however long the Inbox is", async () => {
    const { t, args } = await setup(900);
    // The old code read the newest 600 notifications for every page; the first page now reads its
    // own 10 (plus the other workspace's row in between), and a deep page starts at its cursor.
    const first = await t.query(internal.mobile.notifications, { ...args, pageSize: 10 });
    expect(first.items.map((i) => i.id)).toEqual(Array.from({ length: 10 }, (_, i) => `n${899 - i}`));
    expect(first.unread).toBe(599); // the newest 600 unread rows, less the other workspace's
    const deep = await t.query(internal.mobile.notifications, { ...args, pageSize: 5, before: await creationOf(t, "n100") });
    expect(deep.items.map((i) => i.id)).toEqual(["n99", "n98", "n97", "n96", "n95"]);
  });

  test("mark all read reaches unread rows past the first pages and returns their ids for undo", async () => {
    const { t, args } = await setup(30);
    const res = await t.mutation(internal.mobile.setInboxFlag, { ...args, all: true, field: "read", value: true });
    expect(res.changed).toBe(20); // 30 rows, every third already read
    expect(new Set(res.ids)).toEqual(new Set(Array.from({ length: 30 }, (_, i) => i).filter((i) => i % 3 !== 0).map((i) => `n${i}`)));
    expect((await t.query(internal.mobile.notifications, { ...args, pageSize: 5 })).unread).toBe(0);
    // Undo: the same ids back to unread, loaded in the app or not.
    await t.mutation(internal.mobile.setInboxFlag, { ...args, ids: res.ids, field: "read", value: false });
    expect((await t.query(internal.mobile.notifications, { ...args, pageSize: 5 })).unread).toBe(20);
  });

  test("without paging it's the older apps' list: the first `limit` rows, 400 by default", async () => {
    const { t, args } = await setup(12);
    const old = await t.query(internal.mobile.notifications, { ...args, limit: 5 });
    expect(old.items.map((i) => i.id)).toEqual(["n11", "n10", "n9", "n8", "n7"]);
    expect(old.unread).toBe(8);
    const all = await t.query(internal.mobile.notifications, args);
    expect(all.items).toHaveLength(12);
    expect(all.next).toBeNull();
  });
});
