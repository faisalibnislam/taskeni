// @vitest-environment edge-runtime
/// <reference types="vite/client" />
/*
 * The Team page: who sees whose track record, 1:1 notes that only their writer can read, and the
 * hourly sweep (alerts when a board turns At risk or someone reaches High load, and the Monday digest).
 */
import { convexTest } from "convex-test";
import { describe, expect, test } from "vitest";
import rateLimiterTest from "@convex-dev/rate-limiter/test";
import mcpTest from "@convex-dev/mcp/test";
import presenceTest from "@convex-dev/presence/test";
import { api, internal } from "./_generated/api";
import schema from "./schema";
import { settledAtOf } from "./lib/settled";

const modules = import.meta.glob("./**/*.ts");
const DAY = 86400e3;
// Thursday 29 October 2026, 15:00 UTC (08:00 in Los Angeles).
const NOW = Date.parse("2026-10-29T15:00:00Z");
const iso = (ms: number) => new Date(ms).toISOString().slice(0, 10);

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

/** Owner, admin, two members; a shared board and a private board only the owner is on. */
async function setup() {
  const t = makeT();
  const owner = await person(t, "Dana Fisk");
  const admin = await person(t, "Sam Okonkwo");
  const member = await person(t, "Oliver Hughes");
  const other = await person(t, "Mei Lin");
  await t.run(async (ctx) => {
    await ctx.db.insert("workspaces", { cid: "ws_a", name: "Team", ownerId: owner.userId, taskSeq: 0, timezone: "America/Los_Angeles" });
    for (const [p, role] of [[owner, "owner"], [admin, "admin"], [member, "member"], [other, "member"]] as const) {
      await ctx.db.insert("members", { wsId: "ws_a", userId: p.userId, role, joinedAt: 0 });
    }
    await ctx.db.insert("boards", { cid: "b_a", wsId: "ws_a", name: "Web app", visibility: "workspace", memberIds: [], labels: [], listOrder: ["l_a"], createdAt: 0, creatorId: owner.userId });
    await ctx.db.insert("boards", { cid: "b_p", wsId: "ws_a", name: "Hiring", visibility: "private", memberIds: [owner.userId], labels: [], listOrder: ["l_p"], createdAt: 0, creatorId: owner.userId });
  });
  return { t, owner, admin, member, other };
}

let seq = 0;
/** A task on `board` for `who`, due `dueAgo` days before NOW, finished `doneAgo` days before (null = open). */
async function addTask(t: T, who: string[], dueAgo: number | null, doneAgo: number | null, board = "b_a") {
  await t.run(async (ctx) => {
    const n = ++seq;
    const doc = {
      cid: "t" + n, wsId: "ws_a", boardId: board, listId: board === "b_a" ? "l_a" : "l_p", order: n, key: "TSK-" + n, title: "Task " + n,
      assigneeIds: who, labelIds: [], checklists: [], attachments: [], followers: [],
      dueDate: dueAgo === null ? null : iso(NOW - dueAgo * DAY), done: doneAgo !== null, completedAt: doneAgo === null ? null : NOW - doneAgo * DAY,
      createdAt: NOW - 90 * DAY, updatedAt: NOW - 90 * DAY,
    };
    await ctx.db.insert("tasks", { ...doc, settledAt: settledAtOf(doc) });
  });
}
const teamNotes = (t: T, userId: string) => t.run(async (ctx) => (await ctx.db.query("notifications").withIndex("by_user", (q) => q.eq("userId", userId)).take(50)).filter((n) => n.kind === "team"));

describe("ranking", () => {
  test("owners and admins see everyone; members only themselves; private boards stay private", async () => {
    const { t, owner, admin, member } = await setup();
    for (let i = 0; i < 6; i++) await addTask(t, [member.userId], 3 + i, 4 + i); // on time
    await addTask(t, [member.userId], 5, null, "b_p"); // overdue on the private board
    const args = { wsId: "ws_a", days: 30 as const, now: NOW, boardIds: null };
    const asOwner = await owner.as.query(api.team.ranking, args);
    expect(asOwner.manager).toBe(true);
    expect(asOwner.records).toHaveLength(4);
    expect(asOwner.records.find((r) => r.userId === member.userId)).toMatchObject({ due: 7, onTime: 6, overdueNow: 1, band: "track" });
    // The admin isn't on the private board, so that task isn't counted for them.
    const asAdmin = await admin.as.query(api.team.ranking, args);
    expect(asAdmin.records.find((r) => r.userId === member.userId)).toMatchObject({ due: 6, overdueNow: 0, band: "great" });
    const asMember = await member.as.query(api.team.ranking, args);
    expect(asMember.manager).toBe(false);
    expect(asMember.records.map((r) => r.userId)).toEqual([member.userId]);
  });
});

describe("1:1 notes", () => {
  test("only the writer can read, change or delete them; members can't write them", async () => {
    const { owner, admin, member } = await setup();
    const id = await owner.as.mutation(api.team.addNote, { wsId: "ws_a", subjectId: member.userId, body: "  Talk about the backlog  " });
    expect(await owner.as.query(api.team.notes, { wsId: "ws_a", subjectId: member.userId })).toMatchObject([{ body: "Talk about the backlog" }]);
    expect(await admin.as.query(api.team.notes, { wsId: "ws_a", subjectId: member.userId })).toEqual([]);
    await expect(member.as.query(api.team.notes, { wsId: "ws_a", subjectId: member.userId })).rejects.toThrow(/owner or an admin/);
    await expect(member.as.mutation(api.team.addNote, { wsId: "ws_a", subjectId: member.userId, body: "x" })).rejects.toThrow(/owner or an admin/);
    await expect(admin.as.mutation(api.team.updateNote, { id, body: "mine now" })).rejects.toThrow(/gone/);
    await expect(admin.as.mutation(api.team.removeNote, { id })).rejects.toThrow(/gone/);
    await expect(owner.as.mutation(api.team.addNote, { wsId: "ws_a", subjectId: member.userId, body: "   " })).rejects.toThrow(/Write something/);
    await owner.as.mutation(api.team.updateNote, { id, body: "Backlog, and the API keys" });
    await owner.as.mutation(api.team.removeNote, { id });
    expect(await owner.as.query(api.team.notes, { wsId: "ws_a", subjectId: member.userId })).toEqual([]);
  });
});

describe("alerts and the weekly digest", () => {
  test("the first sweep only records; later, new problems reach owners and admins once", async () => {
    const { t, owner, admin, member } = await setup();
    await addTask(t, [member.userId], null, 1); // something done recently, so the board isn't at risk yet
    await t.mutation(internal.team.sweep, { now: NOW - 3600e3 });
    expect(await teamNotes(t, owner.userId)).toHaveLength(0);
    // Two of three open tasks on the board go overdue: At risk.
    await addTask(t, [member.userId], 2, null);
    await addTask(t, [member.userId], 3, null);
    await addTask(t, [member.userId], -5, null);
    await t.mutation(internal.team.sweep, { now: NOW - 1800e3 });
    const seen = await teamNotes(t, owner.userId);
    expect(seen.map((n) => n.text)).toContain("Web app is at risk: 2 of 3 open tasks are overdue");
    expect((await teamNotes(t, admin.userId)).length).toBeGreaterThan(0);
    expect(await teamNotes(t, member.userId)).toHaveLength(0);
    // Still at risk an hour later: no repeat.
    await t.mutation(internal.team.sweep, { now: NOW - 900e3 });
    expect((await teamNotes(t, owner.userId)).filter((n) => n.text.startsWith("Web app")).length).toBe(1);
  });

  test("private boards' alerts only reach people who can see them", async () => {
    const { t, owner, admin, member } = await setup();
    await t.mutation(internal.team.sweep, { now: NOW - 3600e3 });
    await addTask(t, [member.userId], 2, null, "b_p");
    await addTask(t, [member.userId], 3, null, "b_p");
    await t.mutation(internal.team.sweep, { now: NOW - 1800e3 });
    expect((await teamNotes(t, owner.userId)).some((n) => n.text.startsWith("Hiring"))).toBe(true);
    expect((await teamNotes(t, admin.userId)).some((n) => n.text.startsWith("Hiring"))).toBe(false);
  });

  test("the digest goes out on Monday at 8:00 in the workspace's time zone, once", async () => {
    const { t, owner, member } = await setup();
    await addTask(t, [member.userId], 2, null);
    const monday8 = Date.parse("2026-11-02T16:00:00Z"); // 08:00 in Los Angeles
    await t.mutation(internal.team.sweep, { now: Date.parse("2026-10-29T15:30:00Z") }); // Thursday: nothing
    expect((await teamNotes(t, owner.userId)).some((n) => n.text.startsWith("Your weekly team digest"))).toBe(false);
    await t.mutation(internal.team.sweep, { now: monday8 + 60e3 });
    await t.mutation(internal.team.sweep, { now: monday8 + 30 * 60e3 });
    const digests = (await teamNotes(t, owner.userId)).filter((n) => n.text.startsWith("Your weekly team digest"));
    expect(digests).toHaveLength(1);
    expect(digests[0].text).toMatch(/done last week/);
    expect((await teamNotes(t, member.userId)).length).toBe(0);
  });
});

describe("the apps' Team screen (convex/mobile.ts)", () => {
  const screen = (t: T, userId: string) =>
    t.query(internal.mobile.team, { userId: userId as never, tokenWs: "ws_a", days: 30, now: NOW, boards: null });

  test("managers get the whole screen; members only their own record", async () => {
    const { t, owner, member, other } = await setup();
    for (let i = 0; i < 6; i++) await addTask(t, [member.userId], 3 + i, 4 + i);
    await addTask(t, [other.userId], 2, null); // overdue
    await addTask(t, [], null, null); // nobody has it
    const asOwner = await screen(t, owner.userId);
    expect(asOwner.manager).toBe(true);
    expect(asOwner.people.map((p) => p.id).sort()).toEqual([owner.userId, member.userId, other.userId, (await setupIds(t)).admin].sort());
    expect(asOwner.records.find((r) => r.user_id === member.userId)).toMatchObject({ band: "great", on_time: 6, due: 6 });
    const otherRow = asOwner.standup.rows.find((r) => r.user_id === other.userId)!;
    expect(otherRow.overdue).toHaveLength(1);
    expect(asOwner.deadlines.overdue).toEqual(otherRow.overdue);
    expect(asOwner.missing.unassigned).toHaveLength(1);
    const ids = new Set(asOwner.tasks.map((x) => x.id));
    for (const id of [...otherRow.overdue, ...asOwner.missing.unassigned]) expect(ids.has(id)).toBe(true);
    expect(asOwner.boards.map((b) => b.id)).toEqual(expect.arrayContaining(["b_a", "b_p"]));

    const asMember = await screen(t, member.userId);
    expect(asMember.manager).toBe(false);
    expect(asMember.records.map((r) => r.user_id)).toEqual([member.userId]);
    expect(asMember.people.map((p) => p.id)).toEqual([member.userId]);
    expect(asMember.tasks).toEqual([]);
    expect(asMember.boards).toEqual([]);
  });

  test("an admin's screen leaves out private boards they aren't on", async () => {
    const { t, admin } = await setup();
    const s = await screen(t, admin.userId);
    expect(s.boards.map((b) => b.id)).toEqual(["b_a"]);
  });

  test("1:1 notes through the apps: only their writer reads or changes them", async () => {
    const { t, owner, admin, member } = await setup();
    const as = (u: string) => ({ userId: u as never, tokenWs: "ws_a" });
    const { id } = await t.mutation(internal.mobile.addTeamNote, { ...as(owner.userId), subject: member.userId, body: "  Talk about the launch  " });
    expect((await t.query(internal.mobile.teamNotes, { ...as(owner.userId), subject: member.userId })).notes.map((n) => n.body)).toEqual(["Talk about the launch"]);
    expect((await t.query(internal.mobile.teamNotes, { ...as(admin.userId), subject: member.userId })).notes).toEqual([]);
    await expect(t.query(internal.mobile.teamNotes, { ...as(member.userId), subject: member.userId })).rejects.toThrow();
    await expect(t.mutation(internal.mobile.updateTeamNote, { ...as(admin.userId), note: id, body: "mine now" })).rejects.toThrow("That note is gone.");
    await expect(t.mutation(internal.mobile.removeTeamNote, { ...as(admin.userId), note: id })).rejects.toThrow("That note is gone.");
    await t.mutation(internal.mobile.updateTeamNote, { ...as(owner.userId), note: id, body: "Launch went well" });
    expect((await t.query(internal.mobile.teamNotes, { ...as(owner.userId), subject: member.userId })).notes[0].body).toBe("Launch went well");
    await t.mutation(internal.mobile.removeTeamNote, { ...as(owner.userId), note: id });
    expect((await t.query(internal.mobile.teamNotes, { ...as(owner.userId), subject: member.userId })).notes).toEqual([]);
  });

  test("nudge notifies the assignees but not you; members can't nudge", async () => {
    const { t, owner, member, other } = await setup();
    await addTask(t, [owner.userId, member.userId], 1, null);
    const key = "TSK-" + seq;
    const r = await t.mutation(internal.mobile.nudge, { userId: owner.userId as never, tokenWs: "ws_a", task: key });
    expect(r.to).toEqual(["Oliver Hughes"]);
    const got = await t.run(async (ctx) => (await ctx.db.query("notifications").withIndex("by_user", (q) => q.eq("userId", member.userId)).take(10)).filter((n) => n.kind === "nudge"));
    expect(got).toHaveLength(1);
    expect(got[0].actorId).toBe(owner.userId);
    await expect(t.mutation(internal.mobile.nudge, { userId: other.userId as never, tokenWs: "ws_a", task: key })).rejects.toThrow("Only owners and admins");
  });

  test("briefing facts name the people and boards by id", async () => {
    const { t, owner, member } = await setup();
    for (let i = 0; i < 6; i++) await addTask(t, [member.userId], 3 + i, null); // all overdue
    const { briefingFacts } = await import("./mobile");
    const { facts, ids } = briefingFacts(await screen(t, owner.userId));
    expect(facts).toContain(`Needs support: Oliver Hughes.`);
    expect(facts).toContain(`[${member.userId}] Oliver Hughes`);
    expect(facts).toContain("[b_a] Board Web app: at risk");
    expect(ids).toEqual(expect.arrayContaining([member.userId, "b_a"]));
  });
});

const setupIds = (t: T) => t.run(async (ctx) => {
  const m = await ctx.db.query("members").withIndex("by_ws", (q) => q.eq("wsId", "ws_a")).take(10);
  return { admin: m.find((x) => x.role === "admin")!.userId };
});
