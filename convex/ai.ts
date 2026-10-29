import { ConvexError, v } from "convex/values";
import { action, internalAction, internalMutation, internalQuery, mutation, query } from "./_generated/server";
import type { ActionCtx, QueryCtx } from "./_generated/server";
import { internal } from "./_generated/api";
import type { Id } from "./_generated/dataModel";
import { requireRole, requireViewer } from "./lib/viewer";
import { findTask, scopeFor, userNames, type Scope } from "./lib/reads";
import { aiConfigured, asData, DATA_RULES, generateJson, type GSchema } from "./lib/gemini";
import { limits } from "./lib/limits";
import { PRIORITIES, todayInZone } from "../src/shared/core";
import { creditsFor } from "../src/shared/plans";
import { aiBudget, monthKey } from "./lib/plan";
import { getFlags } from "./lib/settings";

/*
 * AI helpers (Google Gemini). Off until a workspace owner or admin turns them on: while off, no
 * workspace data is sent to the model provider. Every call is metered in AI credits (real cost
 * per model, src/shared/plans.ts) against the plan's monthly allowance, then top-up credits, and
 * recorded in aiUsage. Suggestions are never applied automatically — the app shows them and the
 * person confirms.
 */

/* ───────── settings ───────── */

export const status = query({
  args: { wsId: v.string(), now: v.number() },
  handler: async (ctx, { wsId, now }) => {
    const me = await requireViewer(ctx);
    const role = await requireRole(ctx, wsId, me.userId);
    const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", wsId)).unique();
    const canManage = role === "owner" || role === "admin";
    const b = ws ? await aiBudget(ctx, ws, now) : null;
    return {
      configured: aiConfigured(),
      enabled: !!ws?.ai?.enabled,
      plan: b?.plan.id ?? "free",
      planName: b?.plan.name ?? "Free",
      // Everyone learns whether credits are left; the numbers are for owners and admins.
      exhausted: b ? b.left <= 0 : false,
      allowance: canManage ? b?.allowance ?? 0 : null,
      used: canManage ? Math.round((b?.used ?? 0) * 100) / 100 : null,
      topup: canManage ? b?.topup ?? 0 : null,
      canManage,
    };
  },
});

export const setEnabled = mutation({
  // monthlyTokenCap is accepted from older app versions and ignored: the plan sets the allowance.
  args: { wsId: v.string(), enabled: v.boolean(), monthlyTokenCap: v.optional(v.number()) },
  handler: async (ctx, { wsId, enabled }) => {
    const me = await requireViewer(ctx);
    await requireRole(ctx, wsId, me.userId, ["owner", "admin"]);
    const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", wsId)).unique();
    if (!ws) return null;
    const was = !!ws.ai?.enabled;
    await ctx.db.patch(ws._id, { ai: { enabled } });
    // Smart search: index the workspace when AI comes on; forget every embedding when it goes off.
    if (enabled && !was) await ctx.scheduler.runAfter(0, internal.smartSearch.backfill, { wsId, phase: "tasks", cursor: null });
    if (!enabled && was) await ctx.scheduler.runAfter(0, internal.smartSearch.clearWorkspace, { wsId });
    return null;
  },
});

export const recordUsage = internalMutation({
  args: {
    wsId: v.string(), userId: v.string(), feature: v.string(), model: v.string(), tokens: v.number(),
    inputTokens: v.optional(v.number()), outputTokens: v.optional(v.number()), declined: v.optional(v.string()),
  },
  handler: async (ctx, a) => {
    const at = Date.now();
    const credits = creditsFor(a.model, a.inputTokens ?? a.tokens, a.outputTokens ?? 0);
    const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", a.wsId)).unique();
    if (ws) {
      // Whatever goes past the monthly allowance comes out of top-up credits.
      const b = await aiBudget(ctx, ws, at);
      const over = Math.min(credits, Math.max(0, b.used + credits - b.allowance));
      if (over > 0 && b.topup > 0) await ctx.db.patch(ws._id, { aiTopupCredits: Math.max(0, Math.round((b.topup - over) * 100) / 100) });
    }
    await ctx.db.insert("aiUsage", { wsId: a.wsId, userId: a.userId, feature: a.feature, model: a.model, tokens: a.tokens, credits, ...(a.declined ? { declined: a.declined } : {}), month: monthKey(at), at });
    return null;
  },
});

/** Throws unless AI is on for the workspace, under its cap, and the person is a member. */
export async function gate(ctx: QueryCtx, userId: Id<"users">, wsId: string, now: number): Promise<Scope> {
  const s = await scopeFor(ctx, userId, wsId);
  if (!aiConfigured()) throw new ConvexError("Keni AI isn't set up on this server yet.");
  if (!(await getFlags(ctx)).ai) throw new ConvexError("Keni AI is paused for everyone for a little while. Try again later.");
  if (!s.ws.ai?.enabled) throw new ConvexError("Keni AI is off for this workspace. An owner or admin can turn it on in Settings → Keni AI.");
  if ((await aiBudget(ctx, s.ws, now)).left <= 0) throw new ConvexError("This workspace has used its Keni AI credits for the month. An owner or admin can buy more in Settings → Plan & billing, or the allowance renews on the 1st.");
  return s;
}

export async function caller(ctx: ActionCtx) {
  const me = await ctx.runQuery(internal.account.viewerForAction, {});
  if (!me) throw new ConvexError("Sign in to continue.");
  await aiRateLimit(ctx, me.userId as Id<"users">);
  return me.userId as Id<"users">;
}

async function aiRateLimit(ctx: ActionCtx, userId: Id<"users">) {
  const rl = await limits.limit(ctx, "aiCall", { key: userId });
  if (!rl.ok) throw new ConvexError("Slow down a little: too many Keni AI requests. Try again in a few seconds.");
}

/* ───────── catch me up: one task ───────── */

export const taskContext = internalQuery({
  args: { userId: v.id("users"), wsId: v.string(), taskId: v.string(), since: v.number(), now: v.number() },
  handler: async (ctx, a) => {
    const s = await gate(ctx, a.userId, a.wsId, a.now);
    const t = await findTask(ctx, s, a.taskId);
    const comments = (await ctx.db.query("comments").withIndex("by_task", (q) => q.eq("taskId", t.cid)).take(1000)).slice(-60);
    const activity = (await ctx.db.query("activity").withIndex("by_task", (q) => q.eq("taskId", t.cid)).take(1000)).slice(-60);
    const names = new Map((await userNames(ctx, [...new Set([...comments.map((c) => c.authorId), ...activity.map((x) => x.userId)])])).map((u) => [u.id, u.name]));
    return {
      wsId: s.wsId,
      title: `${t.key} ${t.title}`,
      description: (t.description ?? "").slice(0, 4000),
      items: [
        ...comments.map((c) => ({ id: c.cid, at: c.createdAt, line: `[${c.cid}] ${new Date(c.createdAt).toISOString()} ${names.get(c.authorId) ?? "Someone"} commented: ${c.body.slice(0, 1500)}` })),
        ...activity.map((x) => ({ id: x.cid, at: x.at, line: `[${x.cid}] ${new Date(x.at).toISOString()} ${names.get(x.userId) ?? "Someone"} ${x.text}` })),
      ].sort((p, q) => p.at - q.at),
    };
  },
});

const pointsSchema = (refName: string): GSchema => ({
  type: "OBJECT",
  properties: {
    points: {
      type: "ARRAY", maxItems: 8,
      items: {
        type: "OBJECT",
        properties: { text: { type: "STRING" }, [refName]: { type: "ARRAY", items: { type: "STRING" } } },
        required: ["text", refName],
      },
    },
  },
  required: ["points"],
});

export const catchUpTask = action({
  args: { wsId: v.string(), taskId: v.string(), since: v.number() },
  handler: async (ctx, a): Promise<{ points: { text: string; refs: string[] }[]; newCount: number }> => {
    const userId = await caller(ctx);
    const d = await ctx.runQuery(internal.ai.taskContext, { userId, wsId: a.wsId, taskId: a.taskId, since: a.since, now: Date.now() });
    const fresh = d.items.filter((i) => i.at > a.since);
    const focus = fresh.length ? fresh : d.items.slice(-15);
    if (!focus.length) return { points: [], newCount: 0 };
    const r = await generateJson<{ points: { text: string; refs: string[] }[] }>({
      tier: "fast",
      system: `You summarise a task's discussion for a teammate catching up. Write 1–6 short, plain sentences covering decisions, open questions, and changes. Each point must list the ids (in square brackets in the input) of the comments or events it is based on, in "refs". ${DATA_RULES}`,
      prompt: [
        asData("task", `${d.title}\n${d.description}`),
        asData("history", d.items.map((i) => i.line).join("\n")),
        fresh.length ? `Focus on what happened after ${new Date(a.since).toISOString()} (${fresh.length} new items).` : "Summarise the latest state of the discussion.",
      ].join("\n\n"),
      schema: pointsSchema("refs"),
      maxOutputTokens: 800,
    });
    await ctx.runMutation(internal.ai.recordUsage, { wsId: d.wsId, userId, feature: "catchup_task", model: r.model, tokens: r.tokens, inputTokens: r.inputTokens, outputTokens: r.outputTokens });
    const ids = new Set(d.items.map((i) => i.id));
    // Grounding: every point must cite at least one real comment or event.
    const points = (r.data.points ?? []).map((p) => ({ text: String(p.text).slice(0, 400), refs: (p.refs ?? []).filter((x) => ids.has(x)) })).filter((p) => p.refs.length && p.text);
    return { points, newCount: fresh.length };
  },
});

/* ───────── catch me up: my boards since a date ───────── */

export const homeContext = internalQuery({
  args: { userId: v.id("users"), wsId: v.string(), since: v.number(), now: v.number() },
  handler: async (ctx, a) => {
    const s = await gate(ctx, a.userId, a.wsId, a.now);
    const rows = (await ctx.db.query("activity").withIndex("by_ws", (q) => q.eq("wsId", a.wsId)).order("desc").take(3000))
      .filter((x) => x.at > a.since && s.boards.has(x.boardId))
      .slice(0, 250);
    const taskIds = [...new Set(rows.map((x) => x.taskId))];
    const tasks = new Map<string, string>();
    for (const id of taskIds) {
      const t = await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", id)).unique();
      if (t && !t.deletedAt) tasks.set(id, `${t.key} ${t.title} (${s.boards.get(t.boardId)?.name ?? ""})`);
    }
    const names = new Map((await userNames(ctx, [...new Set(rows.map((x) => x.userId))])).map((u) => [u.id, u.name]));
    return {
      lines: rows.reverse().filter((x) => tasks.has(x.taskId)).map((x) => `[${x.taskId}] ${new Date(x.at).toISOString()} ${names.get(x.userId) ?? "Someone"} ${x.text} — ${tasks.get(x.taskId)}`),
      taskIds: [...tasks.keys()],
    };
  },
});

export const catchUpHome = action({
  args: { wsId: v.string(), since: v.number() },
  handler: async (ctx, a): Promise<{ points: { text: string; taskIds: string[] }[]; events: number }> => {
    const userId = await caller(ctx);
    const d = await ctx.runQuery(internal.ai.homeContext, { userId, wsId: a.wsId, since: a.since, now: Date.now() });
    if (!d.lines.length) return { points: [], events: 0 };
    const r = await generateJson<{ points: { text: string; taskIds: string[] }[] }>({
      tier: "fast",
      system: `You write a short "what changed" briefing for someone returning to their team's boards. 3–8 points, most important first (completions, blockers, new urgent work, reassignments). Each point lists in "taskIds" the ids in square brackets that it is about. ${DATA_RULES}`,
      prompt: asData("activity", d.lines.join("\n")),
      schema: pointsSchema("taskIds"),
      maxOutputTokens: 1000,
    });
    await ctx.runMutation(internal.ai.recordUsage, { wsId: a.wsId, userId, feature: "catchup_home", model: r.model, tokens: r.tokens, inputTokens: r.inputTokens, outputTokens: r.outputTokens });
    const ok = new Set(d.taskIds);
    const points = (r.data.points ?? []).map((p) => ({ text: String(p.text).slice(0, 400), taskIds: (p.taskIds ?? []).filter((x) => ok.has(x)) })).filter((p) => p.taskIds.length && p.text);
    return { points, events: d.lines.length };
  },
});

/* ───────── suggest steps (checklist or subtasks) ───────── */

export const breakdownContext = internalQuery({
  args: { userId: v.id("users"), wsId: v.string(), taskId: v.string(), now: v.number() },
  handler: async (ctx, a) => {
    const s = await gate(ctx, a.userId, a.wsId, a.now);
    const t = await findTask(ctx, s, a.taskId);
    const board = s.boards.get(t.boardId)!;
    const existing = t.checklists.flatMap((c) => c.items.map((i) => i.text));
    return { title: t.title, description: (t.description ?? "").slice(0, 4000), board: board.name, existing };
  },
});

export const breakdown = action({
  args: { wsId: v.string(), taskId: v.string() },
  handler: async (ctx, a): Promise<{ steps: string[] }> => {
    const userId = await caller(ctx);
    const d = await ctx.runQuery(internal.ai.breakdownContext, { userId, wsId: a.wsId, taskId: a.taskId, now: Date.now() });
    const r = await generateJson<{ steps: string[] }>({
      tier: "main",
      system: `You break a work task into 3–8 concrete, verifiable steps, each under 80 characters, starting with a verb, in the order they'd be done. Don't repeat steps that already exist. ${DATA_RULES}`,
      prompt: [asData("task", `Board: ${d.board}\nTitle: ${d.title}\n\n${d.description}`), d.existing.length ? asData("existing_steps", d.existing.join("\n")) : ""].join("\n\n"),
      schema: { type: "OBJECT", properties: { steps: { type: "ARRAY", minItems: 1, maxItems: 8, items: { type: "STRING" } } }, required: ["steps"] },
      maxOutputTokens: 600,
    });
    await ctx.runMutation(internal.ai.recordUsage, { wsId: a.wsId, userId, feature: "breakdown", model: r.model, tokens: r.tokens, inputTokens: r.inputTokens, outputTokens: r.outputTokens });
    return { steps: (r.data.steps ?? []).map((x) => String(x).trim().slice(0, 200)).filter(Boolean).slice(0, 8) };
  },
});

/* ───────── notes → several tasks (quick add with pasted text) ───────── */

export const parseContext = internalQuery({
  args: { userId: v.id("users"), wsId: v.string(), boardId: v.string(), now: v.number() },
  handler: async (ctx, a) => {
    const s = await gate(ctx, a.userId, a.wsId, a.now);
    const board = s.boards.get(a.boardId);
    if (!board) throw new ConvexError("You don't have access to this board.");
    const members = await ctx.db.query("members").withIndex("by_ws", (q) => q.eq("wsId", a.wsId)).take(1000);
    const people = await userNames(ctx, members.filter((m) => board.visibility !== "private" || board.memberIds.includes(m.userId)).map((m) => m.userId));
    return { today: todayInZone(s.ws.timezone, a.now), people, labels: board.labels.map((l) => ({ id: l.id, name: l.name })) };
  },
});

export const parseNotes = action({
  args: { wsId: v.string(), boardId: v.string(), text: v.string() },
  handler: async (ctx, a): Promise<{ tasks: { title: string; assigneeId: string | null; assigneeName: string | null; dueDate: string | null; priority: string; labelIds: string[] }[] }> => {
    const userId = await caller(ctx);
    const text = a.text.slice(0, 12000);
    const d = await ctx.runQuery(internal.ai.parseContext, { userId, wsId: a.wsId, boardId: a.boardId, now: Date.now() });
    const r = await generateJson<{ tasks: { title: string; assignee: string | null; due_date: string | null; priority: string; labels: string[] }[] }>({
      tier: "fast",
      system: `You turn meeting notes or an email into a list of action items (at most 20). Only include real, actionable tasks. Title: short, starts with a verb. "assignee" must be exactly one of the listed people's names or null. "due_date" is YYYY-MM-DD resolved from relative words using today = ${d.today}, or null when no date is stated. "labels" only from the listed labels. ${DATA_RULES}`,
      prompt: [asData("people", d.people.map((p) => p.name).join("\n")), asData("labels", d.labels.map((l) => l.name).join("\n")), asData("notes", text)].join("\n\n"),
      schema: {
        type: "OBJECT",
        properties: {
          tasks: {
            type: "ARRAY", maxItems: 20,
            items: {
              type: "OBJECT",
              properties: {
                title: { type: "STRING" },
                assignee: { type: "STRING", nullable: true },
                due_date: { type: "STRING", nullable: true },
                priority: { type: "STRING", enum: PRIORITIES.map((p) => p.value) },
                labels: { type: "ARRAY", items: { type: "STRING" } },
              },
              required: ["title", "assignee", "due_date", "priority", "labels"],
            },
          },
        },
        required: ["tasks"],
      },
      maxOutputTokens: 2000,
    });
    await ctx.runMutation(internal.ai.recordUsage, { wsId: a.wsId, userId, feature: "parse_notes", model: r.model, tokens: r.tokens, inputTokens: r.inputTokens, outputTokens: r.outputTokens });
    // Never trust names or dates from the model: keep only exact matches and valid dates.
    return {
      tasks: (r.data.tasks ?? []).slice(0, 20).map((t) => {
        const person = t.assignee ? d.people.filter((p) => p.name.toLowerCase() === String(t.assignee).toLowerCase()) : [];
        return {
          title: String(t.title ?? "").trim().slice(0, 300),
          assigneeId: person.length === 1 ? person[0].id : null,
          assigneeName: person.length === 1 ? person[0].name : null,
          dueDate: t.due_date && /^\d{4}-\d{2}-\d{2}$/.test(t.due_date) ? t.due_date : null,
          priority: PRIORITIES.some((p) => p.value === t.priority) ? t.priority : "none",
          labelIds: (t.labels ?? []).map((n) => d.labels.find((l) => l.name.toLowerCase() === String(n).toLowerCase())?.id).filter((x): x is string => !!x),
        };
      }).filter((t) => t.title),
    };
  },
});

/* ───────── Team page: a briefing for owners and admins ───────── */

export const managerGate = internalQuery({
  args: { userId: v.id("users"), wsId: v.string(), now: v.number() },
  handler: async (ctx, a) => {
    await requireRole(ctx, a.wsId, a.userId, ["owner", "admin"]);
    await gate(ctx, a.userId, a.wsId, a.now);
    return null;
  },
});

type Briefing = { points: { text: string; refs: string[] }[] };

/** From the Team page's own numbers (each line starts with the person's or board's id in square brackets). */
async function briefTeam(ctx: ActionCtx, userId: Id<"users">, a: { wsId: string; facts: string; ids: string[] }): Promise<Briefing> {
  await ctx.runQuery(internal.ai.managerGate, { userId, wsId: a.wsId, now: Date.now() });
  const r = await generateJson<Briefing>({
    tier: "fast",
    system: `You brief a team lead before their week, from the numbers given: 3–6 points, most important first. Say who needs support and why (the numbers), which boards are at risk, where work is stuck (blocked, waiting in review, nobody assigned), and who has room to take more. Plain and factual: no praise, no blame, no guesses about reasons or anyone's character, nothing that isn't in the facts. Each point lists in "refs" the ids in square brackets it is about. ${DATA_RULES}`,
    prompt: asData("facts", a.facts.slice(0, 12000)),
    schema: pointsSchema("refs"),
    maxOutputTokens: 2048,
  });
  await ctx.runMutation(internal.ai.recordUsage, { wsId: a.wsId, userId, feature: "team_briefing", model: r.model, tokens: r.tokens, inputTokens: r.inputTokens, outputTokens: r.outputTokens });
  const ok = new Set(a.ids);
  const points = (r.data.points ?? []).map((p) => ({ text: String(p.text).slice(0, 400), refs: (p.refs ?? []).filter((x) => ok.has(x)) })).filter((p) => p.text);
  return { points };
}

const briefingArgs = { wsId: v.string(), facts: v.string(), ids: v.array(v.string()) };

export const teamBriefing = action({
  args: briefingArgs,
  handler: async (ctx, a): Promise<Briefing> => briefTeam(ctx, await caller(ctx), a),
});

/** The same briefing for the iOS/Mac apps (convex/rest.ts → POST /team/briefing), as the token's person. */
export const teamBriefingFor = internalAction({
  args: { ...briefingArgs, userId: v.id("users") },
  handler: async (ctx, { userId, ...a }): Promise<Briefing> => {
    await aiRateLimit(ctx, userId);
    return await briefTeam(ctx, userId, a);
  },
});

/* ───────── Activities: a recap of the updates in view ───────── */

/** From the lines the Activities page shows (each starts with its task's id in square brackets). */
export const activityRecap = action({
  args: { wsId: v.string(), scope: v.string(), lines: v.array(v.string()), ids: v.array(v.string()) },
  handler: async (ctx, a): Promise<{ points: { text: string; refs: string[] }[] }> => {
    const userId = await caller(ctx);
    await ctx.runQuery(internal.ai.weeklyGate, { userId, wsId: a.wsId, now: Date.now() });
    if (!a.lines.length) return { points: [] };
    const r = await generateJson<{ points: { text: string; refs: string[] }[] }>({
      tier: "fast",
      system: `You recap a team's recent updates for someone scanning their activity feed: 3–6 short points, most important first (work finished, work started or moved on, deadlines changed, questions asked in comments, new work). Group related updates; name people and tasks plainly. Only what the updates say: no praise, no blame, no guesses. Each point lists in "refs" the ids in square brackets it is about. ${DATA_RULES}`,
      prompt: [asData("scope", a.scope.slice(0, 300)), asData("updates", a.lines.slice(0, 250).join("\n").slice(0, 16000))].join("\n\n"),
      schema: pointsSchema("refs"),
      maxOutputTokens: 2048,
    });
    await ctx.runMutation(internal.ai.recordUsage, { wsId: a.wsId, userId, feature: "activity_recap", model: r.model, tokens: r.tokens, inputTokens: r.inputTokens, outputTokens: r.outputTokens });
    const ok = new Set(a.ids);
    const points = (r.data.points ?? []).map((p) => ({ text: String(p.text).slice(0, 400), refs: (p.refs ?? []).filter((x) => ok.has(x)) })).filter((p) => p.text);
    return { points };
  },
});

/* ───────── Friday review: optional one-paragraph summary ───────── */

export const weeklyGate = internalQuery({
  args: { userId: v.id("users"), wsId: v.string(), now: v.number() },
  handler: async (ctx, a) => {
    await gate(ctx, a.userId, a.wsId, a.now);
    return null;
  },
});

export const weeklyProse = action({
  args: { wsId: v.string(), facts: v.string() },
  handler: async (ctx, a): Promise<{ text: string }> => {
    const userId = await caller(ctx);
    await ctx.runQuery(internal.ai.weeklyGate, { userId, wsId: a.wsId, now: Date.now() });
    const r = await generateJson<{ text: string }>({
      tier: "main",
      system: `You write a calm, factual one-paragraph weekly recap (60–120 words) for a small team lead from the numbers and task names given. No praise, no invented reasons, no names that aren't in the facts. ${DATA_RULES}`,
      prompt: asData("facts", a.facts.slice(0, 8000)),
      schema: { type: "OBJECT", properties: { text: { type: "STRING" } }, required: ["text"] },
      maxOutputTokens: 400,
    });
    await ctx.runMutation(internal.ai.recordUsage, { wsId: a.wsId, userId, feature: "weekly", model: r.model, tokens: r.tokens, inputTokens: r.inputTokens, outputTokens: r.outputTokens });
    return { text: String(r.data.text ?? "").slice(0, 1200) };
  },
});
