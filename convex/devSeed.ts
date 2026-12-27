/*
 * Load-test workspace for local development: ~1,000 people, ~300 boards and ~7,500 tasks (just
 * under the client's 8,000 hot-task cap), with activity, so Home's analytics can be checked at
 * scale. Internal only, and refused unless the deployment has DEV_SEED_ALLOWED=1 — set that on the
 * local backend only, never on production.
 *
 *   npx convex env set DEV_SEED_ALLOWED 1
 *   npx convex run devSeed:seedBig '{"ownerEmail":"dana@taskeni.test"}'
 *   npx convex run devSeed:wipeSeed '{"wsId":"ws_seed_big"}'
 *
 * And for connecting another service to a local backend (docs/API.md), a small workspace with a
 * write token, and a way to change its time so webhooks have something to say:
 *
 *   npx convex run devSeed:seedApi
 *   npx convex run devSeed:logTime '{"task":"<task id>","minutes":45}'     (0 removes the last entry)
 */
import { v } from "convex/values";
import { internalAction, internalMutation } from "./_generated/server";
import { internal } from "./_generated/api";
import type { Id } from "./_generated/dataModel";
import { currentTaskSeq, setTaskSeq } from "./lib/taskSeq";
import { settledAtOf } from "./lib/settled";
import { actorFor, applyOps } from "./lib/service";
import { uid } from "../src/shared/core";
import { randomToken, sha256Hex } from "./lib/random";
import { BOARD_COLOR_KEYS } from "../src/shared/boardColors";

const WS = "ws_seed_big";
const PEOPLE = 999; // plus the owner = 1,000, the bootstrap's member cap
const BOARDS = 300;
const TASKS_PER_BOARD = 25;
const DAY = 86400e3;
const STAGES = ["To do", "In progress", "Review", "Done"];

function guard() {
  if (process.env.DEV_SEED_ALLOWED !== "1") throw new Error("devSeed is disabled on this deployment (DEV_SEED_ALLOWED is not 1).");
}

// Small deterministic PRNG so every run builds the same workspace.
function rng(seed: number) {
  let s = seed >>> 0;
  return () => {
    s = (s + 0x6d2b79f5) >>> 0;
    let t = s;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const FIRST = ["Ava", "Ben", "Chloe", "Dev", "Ella", "Femi", "Grace", "Hugo", "Isla", "Jon", "Kai", "Lena", "Mo", "Nia", "Omar", "Pia", "Quinn", "Rosa", "Sam", "Tara", "Uma", "Vik", "Wen", "Xan", "Yara", "Zed"];
const LAST = ["Ahmed", "Brooks", "Chen", "Diaz", "Evans", "Fischer", "Garcia", "Hughes", "Ito", "Jones", "Khan", "Lopez", "Moreau", "Novak", "Okafor", "Patel", "Quist", "Rossi", "Silva", "Tanaka"];
const TITLES = ["Designer", "Engineer", "Product manager", "Marketer", "Support lead", "Analyst", "Writer", "Recruiter", "Sales lead"];
const COLORS = ["green", "teal", "orange", "purple", "pink", "blue", "yellow", "gray"];
const TEAMS = ["Growth", "Platform", "Mobile", "Brand", "Support", "Sales", "Hiring", "Finance", "Data", "Ops"];
const THINGS = ["Q4 plan", "onboarding flow", "release notes", "pricing page", "API docs", "churn report", "hiring loop", "ad campaign", "billing bug", "design review"];
const VERBS = ["Draft", "Review", "Ship", "Fix", "Plan", "Test", "Update", "Research", "Write", "Audit"];

export const seedStart = internalMutation({
  args: { ownerEmail: v.string() },
  returns: v.string(),
  handler: async (ctx, args) => {
    guard();
    const owner = await ctx.db.query("users").withIndex("email", (q) => q.eq("email", args.ownerEmail)).unique();
    if (!owner) throw new Error("No user with email " + args.ownerEmail);
    const existing = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", WS)).unique();
    if (existing) throw new Error("Seed workspace already exists; run devSeed:wipeSeed first.");
    await ctx.db.insert("workspaces", { cid: WS, name: "Load test (1,000 people)", ownerId: owner._id, taskSeq: 0, plan: "business" });
    await ctx.db.insert("members", { wsId: WS, userId: owner._id, role: "owner", joinedAt: Date.now() });
    return owner._id;
  },
});

export const seedPeople = internalMutation({
  args: { from: v.number(), count: v.number() },
  returns: v.null(),
  handler: async (ctx, args) => {
    guard();
    const r = rng(1000 + args.from);
    for (let i = args.from; i < args.from + args.count; i++) {
      const name = FIRST[i % FIRST.length] + " " + LAST[Math.floor(i / FIRST.length) % LAST.length] + " " + (i + 1);
      const userId = await ctx.db.insert("users", {
        name, email: "seed" + (i + 1) + "@taskeni.test", title: TITLES[Math.floor(r() * TITLES.length)], color: COLORS[i % COLORS.length],
      });
      await ctx.db.insert("members", { wsId: WS, userId, role: i < 8 ? "admin" : "member", joinedAt: Date.now() - Math.floor(r() * 300) * DAY });
    }
    return null;
  },
});

export const seedBoards = internalMutation({
  args: { from: v.number(), count: v.number() },
  returns: v.null(),
  handler: async (ctx, args) => {
    guard();
    for (let b = args.from; b < args.from + args.count; b++) {
      const boardId = "b_seed_" + b;
      const listIds = STAGES.map((_, i) => "l_seed_" + b + "_" + i);
      await ctx.db.insert("boards", {
        cid: boardId, wsId: WS, name: TEAMS[b % TEAMS.length] + " · " + THINGS[Math.floor(b / TEAMS.length) % THINGS.length] + " " + (b + 1),
        visibility: "workspace", memberIds: [], labels: [], listOrder: listIds, completionListId: listIds[3], createdAt: Date.now() - 90 * DAY,
        color: BOARD_COLOR_KEYS[b % BOARD_COLOR_KEYS.length],
      });
      for (let i = 0; i < STAGES.length; i++) await ctx.db.insert("lists", { cid: listIds[i], wsId: WS, boardId, name: STAGES[i], order: i });
    }
    return null;
  },
});

export const seedTasks = internalMutation({
  args: { fromBoard: v.number(), boards: v.number(), memberIds: v.array(v.string()), seqStart: v.number() },
  returns: v.number(),
  handler: async (ctx, args) => {
    guard();
    const now = Date.now();
    const iso = (ms: number) => new Date(ms).toISOString().slice(0, 10);
    let seq = args.seqStart;
    for (let b = args.fromBoard; b < args.fromBoard + args.boards; b++) {
      const r = rng(5000 + b);
      const boardId = "b_seed_" + b;
      // Each board has a small crew, so some people end up overloaded and some have room.
      const crew = Array.from({ length: 3 + Math.floor(r() * 6) }, () => args.memberIds[Math.floor(Math.pow(r(), 1.6) * args.memberIds.length)]);
      for (let k = 0; k < TASKS_PER_BOARD; k++) {
        const stage = r() < 0.32 ? 3 : r() < 0.4 ? 0 : r() < 0.6 ? 1 : 2;
        const done = stage === 3;
        const createdAt = now - Math.floor((2 + r() * 55) * DAY);
        const completedAt = done ? Math.min(now - 3600e3, createdAt + Math.floor((0.3 + r() * 20) * DAY)) : null;
        const due = r() < 0.8 ? iso(createdAt + Math.floor((3 + r() * 30) * DAY)) : null;
        const assignees = r() < 0.08 ? [] : [crew[Math.floor(r() * crew.length)]].concat(r() < 0.15 ? [crew[Math.floor(r() * crew.length)]] : []);
        const updatedAt = completedAt || now - Math.floor(r() * 12 * DAY);
        seq++;
        const cid = "t_seed_" + b + "_" + k;
        const priority = ["urgent", "high", "medium", "low", "none"][Math.floor(Math.pow(r(), 1.3) * 5)];
        const task = {
          cid, wsId: WS, boardId, listId: "l_seed_" + b + "_" + stage, order: k, key: "LT-" + seq,
          title: VERBS[Math.floor(r() * VERBS.length)] + " " + THINGS[Math.floor(r() * THINGS.length)] + " #" + seq,
          assigneeIds: Array.from(new Set(assignees)), priority, labelIds: [], dueDate: due, done, completedAt,
          checklists: [], attachments: [], followers: [], createdAt, updatedAt, createdBy: crew[0],
          startedAt: stage > 0 ? createdAt + Math.floor(r() * 3 * DAY) : null,
        };
        await ctx.db.insert("tasks", { ...task, settledAt: settledAtOf(task) });
        // A little history: moves into the current stage, completions, the odd reopen or reschedule.
        const who = task.assigneeIds[0] || crew[0];
        const act = (text: string, at: number) => ctx.db.insert("activity", { cid: "a_" + cid + "_" + text.length + "_" + at, wsId: WS, boardId, taskId: cid, userId: who, text, at });
        if (stage > 0 && stage < 3) await act("moved this to " + STAGES[stage], Math.min(now - 3600e3, (task.startedAt || createdAt) + Math.floor(r() * 4 * DAY)));
        if (done) await act("marked this complete", completedAt as number);
        if (due && r() < 0.12) { await act("set the due date to " + due, createdAt + 3600e3); await act("moved the due date to " + due, Math.min(now - 7200e3, createdAt + 4 * DAY)); }
        if (done && r() < 0.05) await act("reopened this task", (completedAt as number) - 3600e3);
      }
    }
    return seq;
  },
});

export const finishSeed = internalMutation({
  args: { taskSeq: v.number() },
  returns: v.null(),
  handler: async (ctx, args) => {
    guard();
    const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", WS)).unique();
    if (ws) await setTaskSeq(ctx, ws, args.taskSeq);
    return null;
  },
});

export const memberIdsOf = internalMutation({
  args: {},
  returns: v.array(v.string()),
  handler: async (ctx) => {
    guard();
    const rows = await ctx.db.query("members").withIndex("by_ws", (q) => q.eq("wsId", WS)).take(1100);
    return rows.map((m) => m.userId as string);
  },
});

export const seedBig = internalAction({
  args: { ownerEmail: v.string() },
  returns: v.string(),
  handler: async (ctx, args) => {
    guard();
    // The local backend caps writes per second, so batches are small and spaced out.
    const pause = () => new Promise((r) => setTimeout(r, 1200));
    await ctx.runMutation(internal.devSeed.seedStart, { ownerEmail: args.ownerEmail });
    for (let i = 0; i < PEOPLE; i += 100) { await ctx.runMutation(internal.devSeed.seedPeople, { from: i, count: Math.min(100, PEOPLE - i) }); await pause(); }
    for (let b = 0; b < BOARDS; b += 30) { await ctx.runMutation(internal.devSeed.seedBoards, { from: b, count: Math.min(30, BOARDS - b) }); await pause(); }
    const memberIds: string[] = await ctx.runMutation(internal.devSeed.memberIdsOf, {});
    let seq = 0;
    for (let b = 0; b < BOARDS; b += 4) { seq = await ctx.runMutation(internal.devSeed.seedTasks, { fromBoard: b, boards: Math.min(4, BOARDS - b), memberIds, seqStart: seq }); await pause(); }
    await ctx.runMutation(internal.devSeed.finishSeed, { taskSeq: seq });
    return WS + ": " + memberIds.length + " members, " + BOARDS + " boards, " + seq + " tasks";
  },
});

/** Removes the seed workspace and everything in it, a batch at a time. */
export const wipeBatch = internalMutation({
  args: { wsId: v.string() },
  returns: v.boolean(),
  handler: async (ctx, args) => {
    guard();
    if (!args.wsId.startsWith("ws_seed_")) throw new Error("Only seed workspaces can be wiped.");
    for (const table of ["activity", "tasks", "lists", "boards"] as const) {
      const rows = await ctx.db.query(table).withIndex("by_ws", (q) => q.eq("wsId", args.wsId)).take(600);
      if (rows.length) { for (const row of rows) await ctx.db.delete(row._id); return true; }
    }
    const members = await ctx.db.query("members").withIndex("by_ws", (q) => q.eq("wsId", args.wsId)).take(200);
    if (members.length) {
      for (const m of members) {
        const u = await ctx.db.get(m.userId as Id<"users">);
        if (u && (u.email || "").startsWith("seed") && (u.email || "").endsWith("@taskeni.test")) await ctx.db.delete(u._id);
        else if (u && u.currentWorkspaceId === args.wsId) await ctx.db.patch(u._id, { currentWorkspaceId: null });
      }
      return true;
    }
    const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", args.wsId)).unique();
    if (ws) await ctx.db.delete(ws._id);
    return false;
  },
});

export const wipeSeed = internalAction({
  args: { wsId: v.string() },
  returns: v.null(),
  handler: async (ctx, args) => {
    guard();
    while (await ctx.runMutation(internal.devSeed.wipeBatch, { wsId: args.wsId })) await new Promise((r) => setTimeout(r, 800));
    return null;
  },
});

/*
 * Showcase workspace for the landing page's screenshot of Home: a small, believable team with dates
 * relative to today. Same guard and wipe as the load test.
 *
 *   npx convex run devSeed:seedShow '{"ownerEmail":"dana@taskeni.test"}'
 *   npx convex run devSeed:wipeSeed '{"wsId":"ws_seed_show"}'
 */
const SHOW = "ws_seed_show";
const CREW = [
  ["Priya Nair", "Content lead", "teal"], ["Marco Rossi", "Designer", "purple"], ["Amara Okafor", "Product manager", "orange"],
  ["Jun Watanabe", "Writer", "yellow"], ["Leo Park", "Engineer", "blue"], ["Sofia Alvarez", "Support lead", "pink"], ["Omar Haddad", "Recruiter", "green"],
];
// [board, icon, lists, tasks: [title, list index, who (0 = owner, 1.. = CREW), due offset in days or null, priority, doneDaysAgo?]]
type ShowTask = [string, number, number[], number | null, string, number?];
const SHOW_BOARDS: [string, string, string[], ShowTask[]][] = [
  ["Content calendar", "calendar", ["Ideas", "Drafting", "Editing", "Scheduled", "Published"], [
    ["Pricing page FAQ", 2, [0, 1], -1, "urgent"], ["Launch email for the calendar view", 3, [0], 2, "high"],
    ["September product notes", 1, [2, 0], 1, "high"], ["Onboarding checklist copy", 1, [4], 4, "medium"],
    ["How teams use board templates", 0, [1], 9, "low"], ["Customer story: Northlight", 0, [3], null, "none"],
    ["Permissions guide rewrite", 2, [4], 3, "medium"], ["Recurring work without the noise", 4, [1], -3, "medium", 0.2],
    ["October changelog", 4, [0], -1, "medium", 0.15], ["Webinar recap post", 4, [4], -5, "low", 4],
  ]],
  ["Customer support", "inbox", ["New", "Investigating", "Waiting on customer", "Solved"], [
    ["Export to CSV drops time logs", 1, [6, 5], 0, "urgent"], ["SSO login loop on Safari", 1, [5], 1, "high"],
    ["Refund request: Acme yearly plan", 2, [6], 2, "medium"], ["Fix the password-reset redirect", 1, [0], -2, "high"],
    ["Slack alerts arrive twice", 0, [5], 5, "medium"], ["Invoice shows the wrong VAT number", 3, [6], -2, "high", 0.1],
    ["Calendar sync stuck on 'pending'", 3, [5], -1, "medium", 0.3], ["Bulk edit greyed out for admins", 3, [0], -4, "medium", 3],
  ]],
  ["Design studio", "layout-grid", ["Backlog", "In progress", "Review", "Done"], [
    ["Mobile board: card density", 1, [2], 3, "high"], ["Empty states for Reports", 2, [2, 0], 1, "medium"],
    ["Icon set for board templates", 0, [2], 12, "low"], ["Dark mode contrast pass", 1, [2], 6, "medium"],
    ["Timeline drag handles", 3, [2], -1, "high", 0.25], ["Home analytics review", 3, [0, 2], -2, "medium", 2],
  ]],
  ["Product launch", "flag", ["Plan", "Build", "Ready", "Shipped"], [
    ["Release checklist for v2.4", 1, [0, 3], 0, "urgent"], ["Pricing page update", 1, [1, 2], 2, "high"],
    ["Press kit and screenshots", 0, [2], 7, "medium"], ["Partner announcement", 0, [1], 10, "medium"],
    ["Beta feedback round-up", 2, [3], 1, "high"], ["Migration guide for workspaces", 1, [5], 5, "medium"],
    ["Feature flags for gradual rollout", 3, [5], -3, "high", 0.1], ["Launch-day support rota", 3, [0, 6], -1, "medium", 1],
  ]],
  ["Hiring pipeline", "users", ["Applied", "Screen", "Interview", "Offer", "Hired"], [
    ["Senior engineer: portfolio review", 1, [7, 0], 1, "high"], ["Support specialist: phone screen", 1, [7], 0, "medium"],
    ["Designer: onsite loop", 2, [7, 2], 3, "high"], ["Write the content lead job post", 0, [7, 1], 6, "medium"],
    ["Offer letter: product analyst", 3, [7], 2, "urgent"], ["Reference checks: Lina", 4, [7], -2, "medium", 0.2],
  ]],
  ["Marketing campaigns", "star", ["Planned", "In progress", "Live", "Wrapped"], [
    ["Q4 newsletter sequence", 1, [1, 4], 4, "medium"], ["Retargeting ads: templates", 1, [2], 3, "medium"],
    ["Webinar: plan a quarter in a week", 0, [1, 0], 14, "high"], ["Partner co-marketing brief", 0, [3], 8, "low"],
    ["Case study landing page", 2, [1], -4, "medium", 0.3], ["Social posts for launch week", 3, [4], -6, "low", 5],
  ]],
];

export const seedShowAll = internalMutation({
  args: { ownerEmail: v.string() },
  returns: v.string(),
  handler: async (ctx, args) => {
    guard();
    const owner = await ctx.db.query("users").withIndex("email", (q) => q.eq("email", args.ownerEmail)).unique();
    if (!owner) throw new Error("No user with email " + args.ownerEmail);
    if (await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", SHOW)).unique()) throw new Error("Showcase workspace exists; wipe it first.");
    const now = Date.now();
    const iso = (ms: number) => new Date(ms).toISOString().slice(0, 10);
    const r = rng(77);
    const people: string[] = [owner._id];
    for (let i = 0; i < CREW.length; i++) {
      const [name, title, color] = CREW[i];
      const userId = await ctx.db.insert("users", { name, title, color, email: "seedshow" + (i + 1) + "@taskeni.test" });
      people.push(userId);
    }
    let seq = 269;
    await ctx.db.insert("workspaces", { cid: SHOW, name: "Taskeni Team", ownerId: owner._id, taskSeq: 0, plan: "business" });
    for (let i = 0; i < people.length; i++) await ctx.db.insert("members", { wsId: SHOW, userId: people[i] as Id<"users">, role: i === 0 ? "owner" : i < 3 ? "admin" : "member", joinedAt: now - (200 - i * 10) * DAY });
    for (let b = 0; b < SHOW_BOARDS.length; b++) {
      const [name, icon, lists, tasks] = SHOW_BOARDS[b];
      const boardId = "b_show_" + b;
      const listIds = lists.map((_, i) => "l_show_" + b + "_" + i);
      await ctx.db.insert("boards", { cid: boardId, wsId: SHOW, name, icon, color: BOARD_COLOR_KEYS[(b * 7) % BOARD_COLOR_KEYS.length], visibility: "workspace", memberIds: [], labels: [], listOrder: listIds, completionListId: listIds[lists.length - 1], createdAt: now - 120 * DAY, creatorId: owner._id });
      for (let i = 0; i < lists.length; i++) await ctx.db.insert("lists", { cid: listIds[i], wsId: SHOW, boardId, name: lists[i], order: i });
      for (let k = 0; k < tasks.length; k++) {
        const [title, li, who, dueIn, priority, doneAgo] = tasks[k];
        const done = doneAgo != null;
        const listIndex = done ? lists.length - 1 : li;
        const createdAt = now - Math.floor((6 + r() * 20) * DAY);
        const completedAt = done ? now - Math.floor((doneAgo as number) * DAY + 1800e3) : null;
        const assigneeIds = who.map((w) => people[w]);
        seq++;
        const cid = "t_show_" + b + "_" + k;
        const task = {
          cid, wsId: SHOW, boardId, listId: listIds[listIndex], order: k, key: "TSK-" + seq, title, assigneeIds, priority, labelIds: [],
          dueDate: dueIn == null ? null : iso(now + dueIn * DAY), done, completedAt, checklists: [], attachments: [], followers: [],
          createdAt, updatedAt: completedAt || now - Math.floor(r() * 2 * DAY), createdBy: assigneeIds[0] || owner._id,
          startedAt: listIndex > 0 ? createdAt + Math.floor(r() * 2 * DAY) : null,
        };
        await ctx.db.insert("tasks", { ...task, settledAt: settledAtOf(task) });
        const act = (text: string, at: number) => ctx.db.insert("activity", { cid: "a_" + cid + "_" + text.length, wsId: SHOW, boardId, taskId: cid, userId: assigneeIds[0] || owner._id, text, at });
        if (listIndex > 0 && !done) await act("moved this to " + lists[listIndex], (task.startedAt as number) + 3600e3);
        if (done) await act("marked this complete", completedAt as number);
      }
    }
    // Older finished work, so the pace lines have a history.
    for (let k = 0; k < 40; k++) {
      const b = k % SHOW_BOARDS.length;
      const lists = SHOW_BOARDS[b][2];
      const boardId = "b_show_" + b;
      const doneAt = now - Math.floor((1 + r() * 26) * DAY);
      const createdAt = doneAt - Math.floor((2 + r() * 9) * DAY);
      const who = people[1 + Math.floor(r() * CREW.length)];
      seq++;
      const cid = "t_show_old_" + k;
      const task = {
        cid, wsId: SHOW, boardId, listId: "l_show_" + b + "_" + (lists.length - 1), order: 100 + k, key: "TSK-" + seq,
        title: ["Weekly status notes", "Tidy up board labels", "Update the help centre", "Review open requests", "Quarterly metrics sheet"][k % 5] + " " + (k + 1),
        assigneeIds: [k % 4 === 0 ? owner._id : who], priority: ["medium", "low", "high"][k % 3], labelIds: [], dueDate: iso(doneAt + Math.floor((r() - 0.3) * 3) * DAY),
        done: true, completedAt: doneAt, checklists: [], attachments: [], followers: [], createdAt, updatedAt: doneAt, createdBy: who, startedAt: createdAt + DAY,
      };
      await ctx.db.insert("tasks", { ...task, settledAt: settledAtOf(task) });
      await ctx.db.insert("activity", { cid: "a_" + cid, wsId: SHOW, boardId, taskId: cid, userId: task.assigneeIds[0], text: "marked this complete", at: doneAt });
    }
    const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", SHOW)).unique();
    if (ws) await setTaskSeq(ctx, ws, seq);
    await ctx.db.patch(owner._id, { currentWorkspaceId: SHOW });
    return SHOW + ": " + people.length + " people, " + SHOW_BOARDS.length + " boards, " + (seq - 269) + " tasks";
  },
});

/** Extra detail on the showcase workspace for the landing page's close-ups: subtasks, a blocker,
    time logs and estimates, start dates for the timeline, and a short comment thread. */
export const seedShowDetails = internalMutation({
  args: {},
  returns: v.null(),
  handler: async (ctx) => {
    guard();
    const now = Date.now();
    const iso = (ms: number) => new Date(ms).toISOString().slice(0, 10);
    const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", SHOW)).unique();
    if (!ws) throw new Error("Run seedShowAll first.");
    const members = await ctx.db.query("members").withIndex("by_ws", (q) => q.eq("wsId", SHOW)).take(20);
    const people = members.sort((a, b) => a.joinedAt - b.joinedAt).map((m) => m.userId as string);
    const tasks = await ctx.db.query("tasks").withIndex("by_ws", (q) => q.eq("wsId", SHOW)).take(500);
    const byCid = new Map(tasks.map((t) => [t.cid, t]));
    const r = rng(91);
    // Start dates, so the timeline shows bars, and some tracked time.
    for (const t of tasks) {
      if (t.done || !t.dueDate || t.parentId) continue;
      const due = Date.parse(t.dueDate + "T12:00:00Z");
      const patch: Record<string, unknown> = { startDate: iso(due - Math.floor(2 + r() * 6) * DAY) };
      if (r() < 0.6) {
        const who = t.assigneeIds[0] || people[0];
        patch.estimate = [120, 180, 240, 360][Math.floor(r() * 4)];
        patch.timeLogs = Array.from({ length: 1 + Math.floor(r() * 3) }, (_, i) => ({ id: "tl_" + t.cid + "_" + i, userId: who, minutes: [30, 45, 60, 90][Math.floor(r() * 4)], at: now - Math.floor((i + 1) * 0.8 * DAY) }));
      }
      await ctx.db.patch(t._id, patch);
    }
    // Pricing page FAQ: three subtasks (two done), waiting on the permissions guide, and a thread.
    const faq = byCid.get("t_show_0_0");
    const guide = byCid.get("t_show_0_6");
    if (faq && guide) {
      await ctx.db.patch(faq._id, { blockedBy: [guide.cid], estimate: 240, timeLogs: [{ id: "tl_faq_1", userId: people[0], minutes: 90, at: now - 1.2 * DAY }, { id: "tl_faq_2", userId: people[1], minutes: 45, at: now - 0.3 * DAY }], description: "Answer the ten questions support hears most about plans, seats and billing. Keep each answer under three sentences." });
      const subs: [string, boolean][] = [["List the top ten questions from support", true], ["Draft answers for plans and seats", true], ["Review billing answers with finance", false]];
      let seq = await currentTaskSeq(ctx, ws);
      for (let i = 0; i < subs.length; i++) {
        seq++;
        const sub = {
          cid: "t_show_faq_sub_" + i, wsId: SHOW, boardId: faq.boardId, listId: faq.listId, order: 200 + i, key: "TSK-" + seq, title: subs[i][0],
          assigneeIds: [i === 2 ? people[1] : people[0]], priority: "none", labelIds: [], dueDate: null, done: subs[i][1], completedAt: subs[i][1] ? now - (2 - i) * DAY : null,
          checklists: [], attachments: [], followers: [], createdAt: now - 6 * DAY, updatedAt: now - DAY, createdBy: people[0], parentId: faq.cid, startedAt: now - 5 * DAY,
        };
        await ctx.db.insert("tasks", { ...sub, settledAt: settledAtOf(sub) });
      }
      await setTaskSeq(ctx, ws, seq);
      const thread: [number, string, number][] = [[1, "Support gets the seat question every week. Can we lead with it?", 26], [0, "Yes, moving it to the top. Waiting on the permissions guide for the admin answers.", 5]];
      for (let i = 0; i < thread.length; i++) await ctx.db.insert("comments", { cid: "c_faq_" + i, wsId: SHOW, boardId: faq.boardId, taskId: faq.cid, authorId: people[thread[i][0]], body: thread[i][1], createdAt: now - thread[i][2] * 3600e3 });
    }
    return null;
  },
});

/** One-line board descriptions for the showcase workspace. */
export const seedShowDescriptions = internalMutation({
  args: {},
  returns: v.null(),
  handler: async (ctx) => {
    guard();
    const text = [
      "Everything published under the Taskeni name, from first idea to live.",
      "Customer questions and bugs, from first reply to solved.",
      "Design work for the app and the site, with reviews before handoff.",
      "Everything that has to be ready before v2.4 goes out.",
      "Open roles and candidates, from application to offer.",
      "Campaigns for the quarter, planned, live and wrapped.",
    ];
    for (let b = 0; b < text.length; b++) {
      const board = await ctx.db.query("boards").withIndex("by_cid", (q) => q.eq("cid", "b_show_" + b)).unique();
      if (board) await ctx.db.patch(board._id, { description: text[b] });
    }
    return null;
  },
});

/**
 * A device token for a seeded person, so the iPhone/iPad app can be tried against the showcase
 * workspace in the Simulator (Settings → tap the version five times → paste the token).
 *   npx convex run devSeed:appToken '{"userId":"…","wsId":"ws_seed_show"}'
 */
export const appToken = internalMutation({
  args: { userId: v.id("users"), wsId: v.string() },
  handler: async (ctx, a) => {
    guard();
    const token = "tk_" + randomToken() + randomToken().slice(0, 8);
    await ctx.db.insert("apiTokens", {
      userId: a.userId, wsId: a.wsId, name: "Simulator · iPhone/iPad app", hash: await sha256Hex(token), prefix: token.slice(0, 9),
      scope: "write", createdAt: Date.now(), deviceId: "simulator-dev", platform: "ios",
    });
    return { token };
  },
});

/** A new workspace with one board, two tasks and some logged time. Returns a write token for it. */
export const seedApi = internalMutation({
  args: {},
  handler: async (ctx) => {
    guard();
    const n = randomToken().slice(0, 6).toLowerCase().replace(/[^a-z0-9]/g, "x");
    const userId = await ctx.db.insert("users", { name: "Dana Reyes", email: `dana.${n}@taskeni.test` });
    const [ws, board, list, a, b] = [uid("ws"), uid("b"), uid("l"), uid("t"), uid("t")];
    const now = Date.now();
    const task = (id: string, title: string, minutes: number, billable: boolean) => ({
      c: "tasks", id, op: "put" as const,
      f: { boardId: board, listId: list, order: 0, title, timeLogs: [{ id: uid("tl"), userId, minutes, at: now, ...(billable ? { billable } : {}) }] },
    });
    await applyOps(ctx, await actorFor(ctx, userId), [
      { c: "workspaces", id: ws, op: "put", f: { name: "API test " + n, timezone: "UTC" } },
      { c: "boards", id: board, op: "put", f: { wsId: ws, name: "Acme website", visibility: "workspace", memberIds: [userId], labels: [], listOrder: [list] } },
      { c: "lists", id: list, op: "put", f: { boardId: board, name: "Doing", order: 0 } },
      task(a, "Homepage copy", 90, true),
      task(b, "Kick-off call", 30, false),
    ]);
    const token = "tk_" + randomToken() + randomToken().slice(0, 8);
    await ctx.db.insert("apiTokens", { userId, wsId: ws, name: "Local API test", hash: await sha256Hex(token), prefix: token.slice(0, 9), scope: "write", createdAt: now });
    return { workspace: ws, board, tasks: [a, b], token };
  },
});

/** Logs time on a task as the person who made it; 0 minutes removes the task's last entry. */
export const logTime = internalMutation({
  args: { task: v.string(), minutes: v.number() },
  handler: async (ctx, { task, minutes }) => {
    guard();
    const t = await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", task)).unique();
    if (!t?.createdBy) throw new Error("No task with that id.");
    const logs = (t.timeLogs ?? []) as unknown[];
    const timeLogs = minutes > 0 ? [...logs, { id: uid("tl"), userId: t.createdBy, minutes, at: Date.now() }] : logs.slice(0, -1);
    await applyOps(ctx, await actorFor(ctx, t.createdBy as Id<"users">), [{ c: "tasks", id: task, op: "put", f: { timeLogs } }]);
    return null;
  },
});
