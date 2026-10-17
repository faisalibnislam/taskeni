/*
 * Load-test workspace for local development: ~1,000 people, ~300 boards and ~7,500 tasks (just
 * under the client's 8,000 hot-task cap), with activity, so Home's analytics can be checked at
 * scale. Internal only, and refused unless the deployment has DEV_SEED_ALLOWED=1 — set that on the
 * local backend only, never on production.
 *
 *   npx convex env set DEV_SEED_ALLOWED 1
 *   npx convex run devSeed:seedBig '{"ownerEmail":"dana@taskeni.test"}'
 *   npx convex run devSeed:wipeSeed '{"wsId":"ws_seed_big"}'
 */
import { v } from "convex/values";
import { internalAction, internalMutation } from "./_generated/server";
import { internal } from "./_generated/api";
import type { Id } from "./_generated/dataModel";
import { settledAtOf } from "./lib/settled";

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
    if (ws) await ctx.db.patch(ws._id, { taskSeq: args.taskSeq });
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
