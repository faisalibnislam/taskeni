import { ConvexError, v } from "convex/values";
import { action, internalQuery } from "./_generated/server";
import { internal } from "./_generated/api";
import type { Doc, Id } from "./_generated/dataModel";
import { caller, gate } from "./ai";
import { asData, DATA_RULES, generateJson, type GSchema } from "./lib/gemini";
import { OPEN } from "./lib/settled";
import { CHANGE_TYPES, validateChanges, type AssistantData, type Change, type RawChange } from "./lib/assistant";
import { creditsFor } from "../src/shared/plans";
import { PRIORITIES, todayInZone } from "../src/shared/core";

/*
 * Ask Taskeni (every plan; uses AI credits; AI helpers must be on). The person asks in plain
 * language; the model answers from the work they can see and may propose changes, which come
 * back as a checklist. Nothing changes here: the app applies the accepted changes through its
 * normal write path (one batch, one Undo), where every permission is checked again.
 */

const MAX_OPEN = 400;
const MAX_DONE = 100;
const MAX_CONTEXT_CHARS = 60_000;
const DAY = 86400e3;

/** What the person can see, for the prompt and for checking proposed changes. Gated like every AI helper. */
export const context = internalQuery({
  args: { userId: v.id("users"), wsId: v.string(), now: v.number() },
  handler: async (ctx, { userId, wsId, now }) => {
    const s = await gate(ctx, userId, wsId, now);
    const boards = [...s.boards.values()].filter((b) => !b.archived);
    const visible = new Set(boards.map((b) => b.cid));
    const lists = new Map<string, Doc<"lists">>();
    for (const b of boards) for (const l of await ctx.db.query("lists").withIndex("by_board", (q) => q.eq("boardId", b.cid)).take(200)) lists.set(l.cid, l);

    // Open work (one exact range of the settled index), recent completions, and legacy rows.
    const open = await ctx.db.query("tasks").withIndex("by_ws_and_settledAt", (q) => q.eq("wsId", wsId).eq("settledAt", OPEN)).take(4000);
    const recent = await ctx.db.query("tasks").withIndex("by_ws_and_settledAt", (q) => q.eq("wsId", wsId).gte("settledAt", now - 30 * DAY).lt("settledAt", OPEN)).take(1000);
    const legacy = await ctx.db.query("tasks").withIndex("by_ws_and_settledAt", (q) => q.eq("wsId", wsId).eq("settledAt", undefined)).take(2000);
    const ok = (t: Doc<"tasks">) => !t.deletedAt && !t.archived && visible.has(t.boardId) && lists.has(t.listId);
    const byDue = (a: Doc<"tasks">, b: Doc<"tasks">) => (a.dueDate ?? "9999").localeCompare(b.dueDate ?? "9999") || b.updatedAt - a.updatedAt;
    const openAll = open.concat(legacy.filter((t) => !t.done)).filter(ok);
    const openRows = openAll.sort(byDue).slice(0, MAX_OPEN);
    const doneRows = recent.concat(legacy.filter((t) => t.done)).filter((t) => ok(t) && t.done).sort((a, b) => (b.completedAt ?? 0) - (a.completedAt ?? 0)).slice(0, MAX_DONE);

    // People: the workspace (guests only see the people on their boards).
    const members = await ctx.db.query("members").withIndex("by_ws", (q) => q.eq("wsId", wsId)).take(1000);
    const onMyBoards = new Set(boards.flatMap((b) => b.memberIds));
    const people: { id: string; name: string }[] = [];
    for (const m of members) {
      if (s.role === "guest" && !onMyBoards.has(m.userId) && m.userId !== userId) continue;
      const u = await ctx.db.get(m.userId as Id<"users">);
      if (u && !u.deleted) people.push({ id: m.userId, name: u.name || (u.email ? u.email.split("@")[0] : "Teammate") });
    }
    const me = people.find((p) => p.id === userId)?.name ?? "the person asking";

    const data: AssistantData = {
      boards: boards.map((b) => ({
        id: b.cid,
        name: b.name,
        lists: b.listOrder.map((id) => lists.get(id)).filter((l): l is Doc<"lists"> => !!l && !l.archived).map((l) => ({ id: l.cid, name: l.name })),
        completionListId: b.completionListId ?? null,
        labels: b.labels.map((l) => ({ id: l.id, name: l.name })),
        memberIds: b.visibility === "private" ? b.memberIds : null,
      })),
      tasks: openRows.concat(doneRows).map((t) => ({
        id: t.cid, key: t.key, title: t.title, boardId: t.boardId, listId: t.listId, assigneeIds: t.assigneeIds,
        labelIds: t.labelIds, dueDate: t.dueDate ?? null, priority: t.priority ?? "none", done: t.done,
      })),
      people,
    };

    // Compact lines for the prompt.
    const name = new Map(people.map((p) => [p.id, p.name]));
    const boardName = new Map(boards.map((b) => [b.cid, b.name]));
    const line = (t: Doc<"tasks">) => {
      const b = s.boards.get(t.boardId)!;
      const labels = t.labelIds.map((id) => b.labels.find((l) => l.id === id)?.name).filter(Boolean);
      return [
        t.key, t.title.replace(/\s+/g, " ").slice(0, 140), `board: ${boardName.get(t.boardId)}`, `list: ${lists.get(t.listId)?.name ?? ""}`,
        t.assigneeIds.length ? `assignees: ${t.assigneeIds.map((id) => name.get(id) ?? "someone").join(", ")}` : "unassigned",
        t.dueDate ? `due ${t.dueDate}` : "", labels.length ? `labels: ${labels.join(", ")}` : "",
        t.priority && t.priority !== "none" ? `priority: ${t.priority}` : "",
        t.done ? `done ${t.completedAt ? new Date(t.completedAt).toISOString().slice(0, 10) : ""}`.trim() : "",
      ].filter(Boolean).join(" | ");
    };
    let taskLines = openRows.map(line).join("\n");
    if (taskLines.length > MAX_CONTEXT_CHARS) taskLines = taskLines.slice(0, MAX_CONTEXT_CHARS) + "\n… (more open tasks not shown)";
    const doneLines = doneRows.map(line).join("\n").slice(0, 12_000);
    const boardLines = data.boards.map((b) => `${b.name}${b.memberIds ? " (private)" : ""}: lists ${b.lists.map((l) => l.name).join(" → ")}${b.labels.length ? `; labels ${b.labels.map((l) => l.name).join(", ")}` : ""}`).join("\n");
    return {
      data,
      me,
      today: todayInZone(s.ws.timezone, now),
      timezone: s.ws.timezone ?? "UTC",
      prompt: [
        asData("boards", boardLines),
        asData("people", people.map((p) => p.name).join("\n")),
        asData("open_tasks", taskLines || "(none)"),
        asData("recently_completed", doneLines || "(none)"),
      ].join("\n\n"),
      openShown: openRows.length,
      openTotal: openAll.length,
    };
  },
});

const SCHEMA: GSchema = {
  type: "OBJECT",
  properties: {
    answer: { type: "STRING", description: "A short, plain answer for the person (under 120 words)." },
    changes: {
      type: "ARRAY",
      maxItems: 30,
      items: {
        type: "OBJECT",
        properties: {
          type: { type: "STRING", enum: [...CHANGE_TYPES] },
          task: { type: "STRING", nullable: true, description: "Task key, e.g. TSK-12" },
          list: { type: "STRING", nullable: true, description: "Exact list name (move, create)" },
          board: { type: "STRING", nullable: true, description: "Exact board name (create)" },
          date: { type: "STRING", nullable: true, description: "YYYY-MM-DD (due, create); null clears the due date" },
          person: { type: "STRING", nullable: true, description: "Exact person name (assign, unassign, create)" },
          label: { type: "STRING", nullable: true, description: "Exact label name (label, unlabel)" },
          priority: { type: "STRING", nullable: true, enum: PRIORITIES.map((p) => p.value) },
          title: { type: "STRING", nullable: true, description: "New task title (create)" },
          body: { type: "STRING", nullable: true, description: "Comment text (comment)" },
        },
        required: ["type"],
      },
    },
  },
  required: ["answer", "changes"],
};

export type AskResult = { answer: string; changes: Change[]; dropped: string[]; credits: number; note: string | null };

export const ask = action({
  args: { wsId: v.string(), question: v.string() },
  handler: async (ctx, { wsId, question }): Promise<AskResult> => {
    const q = question.trim().slice(0, 2000);
    if (!q) throw new ConvexError("Ask a question or describe a change.");
    const userId = await caller(ctx);
    const c = await ctx.runQuery(internal.assistant.context, { userId, wsId, now: Date.now() });
    const r = await generateJson<{ answer?: string; changes?: RawChange[] }>({
      tier: "main",
      system: [
        `You are Keni AI, the assistant built into Taskeni, a team's task manager. If asked who or what you are, say you're Keni AI, Taskeni's assistant; never name or describe the underlying model, its maker, or any provider. Today is ${c.today} (${c.timezone}). The person asking is ${c.me}.`,
        "Answer questions using only the boards, people, and tasks given. Be brief and specific; mention task keys. If the data doesn't answer it, say so.",
        `When the person asks for changes, propose them in "changes" (one entry per task and action) instead of describing them only in the answer. Allowed types: move (task → list), due (set a date, or null to clear), assign / unassign (person), label / unlabel, priority, complete, reopen, create (title, board, optional list, date, person), comment (task, body).`,
        "Use task keys, and exact board, list, label, and people names from the data. Resolve relative dates against today. Nothing is changed until the person reviews your list and clicks Apply.",
        "You can never delete or archive anything, and never change permissions, settings, boards, lists, or members: if asked, explain that in the answer and propose nothing for it.",
        DATA_RULES,
      ].join(" "),
      prompt: `${c.prompt}\n\nRequest from ${c.me}:\n${q}`,
      schema: SCHEMA,
      maxOutputTokens: 3000,
      timeoutMs: 40_000,
    });
    await ctx.runMutation(internal.ai.recordUsage, { wsId, userId, feature: "assistant", model: r.model, tokens: r.tokens, inputTokens: r.inputTokens, outputTokens: r.outputTokens });
    const { changes, dropped } = validateChanges(c.data, Array.isArray(r.data.changes) ? r.data.changes : []);
    return {
      answer: String(r.data.answer ?? "").trim().slice(0, 4000),
      changes,
      dropped,
      credits: creditsFor(r.model, r.inputTokens, r.outputTokens),
      note: c.openShown < c.openTotal ? `Keni AI looked at the ${c.openShown} open tasks due soonest (of ${c.openTotal}).` : null,
    };
  },
});
