// @vitest-environment edge-runtime
/// <reference types="vite/client" />
/*
 * Timesheets: the Reports query (Pro), board visibility, the billable flag through the write path,
 * and the weekly owner digest's "hours logged" line.
 */
import { convexTest } from "convex-test";
import { describe, expect, test } from "vitest";
import rateLimiterTest from "@convex-dev/rate-limiter/test";
import mcpTest from "@convex-dev/mcp/test";
import presenceTest from "@convex-dev/presence/test";
import { api, internal } from "./_generated/api";
import schema from "./schema";
import { timeLine } from "./team";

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

const DAY = 86400e3;
// Monday 2 November 2026, noon UTC.
const MON = Date.UTC(2026, 10, 2, 12);

async function setup(plan: "free" | "pro" = "pro") {
  const t = makeT();
  const owner = await person(t, "Dana Reyes");
  const member = await person(t, "Priya Shah");
  await apply(owner, [
    { c: "workspaces", id: "ws_a", op: "put", f: { name: "Agency", timezone: "UTC" } },
    { c: "boards", id: "b_a", op: "put", f: { wsId: "ws_a", name: "Client work", visibility: "workspace", memberIds: [owner.userId], labels: [], listOrder: ["l_a"] } },
    { c: "lists", id: "l_a", op: "put", f: { boardId: "b_a", name: "Doing", order: 0 } },
    { c: "boards", id: "b_secret", op: "put", f: { wsId: "ws_a", name: "Hiring", visibility: "private", memberIds: [owner.userId], labels: [], listOrder: ["l_s"] } },
    { c: "lists", id: "l_s", op: "put", f: { boardId: "b_secret", name: "Applied", order: 0 } },
  ]);
  await t.run(async (ctx) => {
    await ctx.db.insert("members", { wsId: "ws_a", userId: member.userId, role: "member", joinedAt: Date.now() });
    const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", "ws_a")).unique();
    await ctx.db.patch(ws!._id, { plan });
  });
  const owned = owner.userId as string;
  const priya = member.userId as string;
  await apply(owner, [
    task("t1", "b_a", "l_a", { estimate: 120, timeLogs: [
      { id: "l1", userId: owned, minutes: 90, at: MON, billable: true },
      { id: "l2", userId: priya, minutes: 60, at: MON + 2 * DAY },
      { id: "l0", userId: owned, minutes: 30, at: MON - 3 * DAY }, // the week before
    ] }),
    task("t2", "b_secret", "l_s", { timeLogs: [{ id: "l3", userId: owned, minutes: 45, at: MON + DAY }] }),
  ]);
  return { t, owner, member };
}

describe("Reports → Timesheet", () => {
  test("people × days on the boards the viewer can see, with billable and estimates", async () => {
    const { owner, member } = await setup();
    const mine = await owner.as.query(api.reports.timesheet, { wsId: "ws_a", start: "2026-11-02", boardId: null });
    expect([mine.total, mine.billable]).toEqual([195, 90]);
    const theirs = await member.as.query(api.reports.timesheet, { wsId: "ws_a", start: "2026-11-02", boardId: null });
    expect([theirs.total, theirs.billable]).toEqual([150, 90]); // Hiring is private
    expect(theirs.people.map((p) => [p.userId, p.minutes])).toEqual([
      [owner.userId, [90, 0, 0, 0, 0, 0, 0]],
      [member.userId, [0, 0, 60, 0, 0, 0, 0]],
    ]);
    expect(theirs.tasks).toEqual([{ id: "t1", key: expect.any(String), title: "Task t1", boardId: "b_a", estimate: 120, logged: 180, week: 150, billable: 90 }]);
    const board = await owner.as.query(api.reports.timesheet, { wsId: "ws_a", start: "2026-11-02", boardId: "b_secret" });
    expect(board.total).toBe(45);
    const before = await owner.as.query(api.reports.timesheet, { wsId: "ws_a", start: "2026-10-26", boardId: null });
    expect(before.total).toBe(30);
  });

  test("Pro only, and weeks start on Monday", async () => {
    const free = await setup("free");
    await expect(free.owner.as.query(api.reports.timesheet, { wsId: "ws_a", start: "2026-11-02", boardId: null })).rejects.toThrow(/Pro/);
    const pro = await setup();
    await expect(pro.owner.as.query(api.reports.timesheet, { wsId: "ws_a", start: "2026-11-03", boardId: null })).rejects.toThrow(/Monday/);
  });

  test("the write path keeps billable and other fields, and cleans the rest", async () => {
    const { t, owner } = await setup();
    await apply(owner, [{ c: "tasks", id: "t1", op: "put", f: { timeLogs: [
      { id: "a", userId: owner.userId, minutes: 30.6, at: MON, billable: true, note: "kick-off" },
      { id: "b", userId: owner.userId, minutes: "x", at: MON, billable: "yes" },
      "junk",
    ] } }]);
    const row = await t.run((ctx) => ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", "t1")).unique());
    expect(row?.timeLogs).toEqual([
      { id: "a", userId: owner.userId, minutes: 31, at: MON, billable: true, note: "kick-off" },
      { id: "b", userId: owner.userId, minutes: 0, at: MON },
    ]);
  });
});

describe("weekly owner digest", () => {
  test("adds the hours logged last week when there are any", async () => {
    expect(timeLine({ total: 0, billable: 0 })).toBe("");
    expect(timeLine({ total: 150, billable: 90 })).toBe("2.5 h logged last week (1.5 h billable)");
    const { t } = await setup();
    // The next Monday at 8:30 in the workspace's time zone (UTC).
    await t.mutation(internal.team.sweep, { now: Date.UTC(2026, 10, 9, 8, 30) });
    const jobs = (await t.run((ctx) => ctx.db.system.query("_scheduled_functions").collect())).filter((j) => j.name.includes("sendMail"));
    const digest = jobs.map((j) => j.args[0] as { kind: string; msg: { time?: string } }).find((a) => a.kind === "team-digest");
    expect(digest?.msg.time).toBe("3.3 h logged last week (1.5 h billable)"); // 90 + 60 + 45 minutes, the owner sees Hiring too
  });
});
