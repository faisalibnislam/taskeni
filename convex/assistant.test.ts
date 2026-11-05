// @vitest-environment edge-runtime
/// <reference types="vite/client" />
/*
 * Keni AI chat: saved threads (private to their owner, only while they're a member), history
 * sent to the model, every change kind's checks (happy path and refusal), roles and plans for
 * the sensitive kinds, batches that build on themselves, and cleanup when people leave.
 * Gemini is mocked through `fetch`.
 */
import { convexTest } from "convex-test";
import { afterEach, describe, expect, test, vi } from "vitest";
import rateLimiterTest from "@convex-dev/rate-limiter/test";
import mcpTest from "@convex-dev/mcp/test";
import presenceTest from "@convex-dev/presence/test";
import { api } from "./_generated/api";
import { DECLINED } from "./assistant";
import schema from "./schema";
import { validateChanges, type AssistantData, type RawChange } from "./lib/assistant";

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

async function setup() {
  const t = makeT();
  const owner = await person(t, "Dana Reyes");
  const member = await person(t, "Priya Shah");
  const guest = await person(t, "Gus Client");
  await apply(owner, [
    { c: "workspaces", id: "ws_a", op: "put", f: { name: "Team", timezone: "UTC" } },
    { c: "boards", id: "b_a", op: "put", f: { wsId: "ws_a", name: "Sprint", visibility: "workspace", memberIds: [owner.userId], labels: [{ id: "lb_bug", name: "Bug", tone: "danger" }], listOrder: ["l_todo", "l_done"], completionListId: "l_done" } },
    { c: "lists", id: "l_todo", op: "put", f: { boardId: "b_a", name: "To do", order: 0 } },
    { c: "lists", id: "l_done", op: "put", f: { boardId: "b_a", name: "Done", order: 1 } },
    { c: "tasks", id: "t_1", op: "put", f: { boardId: "b_a", listId: "l_todo", order: 0, title: "Write brief", description: "A short brief.", assigneeIds: [], labelIds: [], checklists: [], attachments: [], followers: [], done: false } },
  ]);
  await t.run(async (ctx) => {
    await ctx.db.insert("members", { wsId: "ws_a", userId: member.userId, role: "member", joinedAt: Date.now() });
    await ctx.db.insert("members", { wsId: "ws_a", userId: guest.userId, role: "guest", joinedAt: Date.now() });
    const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", "ws_a")).unique();
    await ctx.db.patch(ws!._id, { plan: "pro", ai: { enabled: true } });
    const b = await ctx.db.query("boards").withIndex("by_cid", (q) => q.eq("cid", "b_a")).unique();
    await ctx.db.patch(b!._id, { memberIds: [owner.userId, guest.userId] });
  });
  return { t, owner, member, guest };
}

/** Gemini answers with `out` each time; the request bodies are kept. */
function mockGemini(out: () => { scope?: string; answer: string; changes: RawChange[] }) {
  const bodies: { systemInstruction: { parts: { text: string }[] }; contents: { role: string; parts: { text: string }[] }[] }[] = [];
  vi.stubGlobal("fetch", vi.fn(async (_url: string, init?: { body?: string }) => {
    bodies.push(JSON.parse(String(init?.body)));
    return new Response(JSON.stringify({ candidates: [{ content: { parts: [{ text: JSON.stringify(out()) }] } }], usageMetadata: { promptTokenCount: 1000, candidatesTokenCount: 100, totalTokenCount: 1100 } }), { status: 200 });
  }));
  return bodies;
}
const page = { numItems: 20, cursor: null };

afterEach(() => {
  vi.unstubAllGlobals();
  vi.unstubAllEnvs();
});

describe("Keni AI chats", () => {
  test("a chat is saved with its messages; only its owner can read or change it", async () => {
    const { t, owner, member } = await setup();
    vi.stubEnv("GEMINI_API_KEY", "test-key");
    mockGemini(() => ({ answer: "Moving it.", changes: [{ type: "move", task: "TSK-1", list: "Done" }] }));
    const r = await member.as.action(api.assistant.ask, { wsId: "ws_a", question: "Move the brief to done please, it shipped yesterday" });
    expect(r.threadId).toBeTruthy();

    const mine = await member.as.query(api.assistant.threads, { wsId: "ws_a", paginationOpts: page });
    expect(mine.page).toEqual([expect.objectContaining({ id: r.threadId, title: "Move the brief to done please, it shipped yesterday" })]);
    const msgs = await member.as.query(api.assistant.messages, { threadId: r.threadId, paginationOpts: page });
    expect(msgs.page.map((m) => m.role)).toEqual(["assistant", "user"]); // newest first
    expect(msgs.page[0]).toMatchObject({ text: "Moving it.", credits: r.credits, changes: [expect.objectContaining({ type: "move", state: "proposed", line: "Move TSK-1 ‘Write brief’ to Done" })] });

    // Someone else in the workspace sees nothing and can change nothing.
    expect((await owner.as.query(api.assistant.threads, { wsId: "ws_a", paginationOpts: page })).page).toEqual([]);
    expect((await owner.as.query(api.assistant.messages, { threadId: r.threadId, paginationOpts: page })).page).toEqual([]);
    await expect(owner.as.mutation(api.assistant.renameThread, { threadId: r.threadId, title: "Mine now" })).rejects.toThrow(/isn’t available/);
    await expect(owner.as.mutation(api.assistant.setChangeStates, { messageId: r.messageId, updates: [{ index: 0, state: "applied" }] })).rejects.toThrow(/isn’t available/);
    await owner.as.mutation(api.assistant.deleteThread, { threadId: r.threadId }); // a no-op for anyone else
    expect((await member.as.query(api.assistant.threads, { wsId: "ws_a", paginationOpts: page })).page).toHaveLength(1);
    await expect(owner.as.action(api.assistant.ask, { wsId: "ws_a", question: "And this?", threadId: r.threadId })).rejects.toThrow(/isn’t available/);

    // The owner records what happened, renames, and deletes.
    await member.as.mutation(api.assistant.setChangeStates, { messageId: r.messageId, updates: [{ index: 0, state: "applied" }] });
    expect((await member.as.query(api.assistant.messages, { threadId: r.threadId, paginationOpts: page })).page[0].changes[0].state).toBe("applied");
    await member.as.mutation(api.assistant.setChangeStates, { messageId: r.messageId, updates: [{ index: 0, state: "skipped", note: "It no longer fits." }] });
    expect((await member.as.query(api.assistant.messages, { threadId: r.threadId, paginationOpts: page })).page[0].changes[0]).toMatchObject({ state: "skipped", stateNote: "It no longer fits." });
    await member.as.mutation(api.assistant.renameThread, { threadId: r.threadId, title: "Brief" });
    expect((await member.as.query(api.assistant.threads, { wsId: "ws_a", paginationOpts: page })).page[0].title).toBe("Brief");
    await member.as.mutation(api.assistant.deleteThread, { threadId: r.threadId });
    expect((await member.as.query(api.assistant.threads, { wsId: "ws_a", paginationOpts: page })).page).toEqual([]);
    expect(await t.run((ctx) => ctx.db.query("assistantMessages").collect())).toEqual([]);
  });

  test("questions outside work get a fixed reply, no changes, and are counted but still charged", async () => {
    const { t, member } = await setup();
    vi.stubEnv("GEMINI_API_KEY", "test-key");
    let scope = "off_topic";
    const bodies = mockGemini(() => ({ scope, answer: "Here's a cocktail recipe…", changes: [{ type: "archive_task", task: "TSK-1" }] }));
    const r = await member.as.action(api.assistant.ask, { wsId: "ws_a", question: "Give me a cocktail recipe" });
    expect(r).toMatchObject({ declined: "off_topic", answer: DECLINED.off_topic, changes: [] });
    expect(r.credits).toBeGreaterThan(0);
    expect(bodies[0].systemInstruction.parts[0].text).toContain("Scope: you only help with work in this workspace");

    scope = "crisis";
    const c = await member.as.action(api.assistant.ask, { wsId: "ws_a", question: "I don't feel safe at home", threadId: r.threadId });
    expect(c).toMatchObject({ declined: "crisis", answer: DECLINED.crisis, changes: [] });
    expect(c.answer).toMatch(/emergency/);

    scope = "work";
    const w = await member.as.action(api.assistant.ask, { wsId: "ws_a", question: "Archive the brief", threadId: r.threadId });
    expect(w).toMatchObject({ declined: null, answer: "Here's a cocktail recipe…" });
    expect(w.changes).toHaveLength(1);

    // Usage keeps the category for admin metrics, never the question.
    const rows = await t.run((ctx) => ctx.db.query("aiUsage").collect());
    expect(rows.map((x) => x.declined ?? null)).toEqual(["off_topic", "crisis", null]);
    expect(JSON.stringify(rows)).not.toContain("cocktail");
  });

  test("follow-ups send the chat's recent messages, with what happened to each change", async () => {
    const { owner } = await setup();
    vi.stubEnv("GEMINI_API_KEY", "test-key");
    const bodies = mockGemini(() => ({ answer: "Done.", changes: [{ type: "move", task: "TSK-1", list: "Done" }] }));
    const first = await owner.as.action(api.assistant.ask, { wsId: "ws_a", question: "What's left on Sprint?" });
    await owner.as.mutation(api.assistant.setChangeStates, { messageId: first.messageId, updates: [{ index: 0, state: "dismissed" }] });
    await owner.as.action(api.assistant.ask, { wsId: "ws_a", question: "Move those to Done", threadId: first.threadId });
    expect(bodies[0].contents).toHaveLength(1);
    const turns = bodies[1].contents;
    expect(turns.map((c) => c.role)).toEqual(["user", "model", "user"]);
    expect(turns[0].parts[0].text).toBe("What's left on Sprint?");
    expect(turns[1].parts[0].text).toContain("Done.");
    expect(turns[1].parts[0].text).toContain("Move TSK-1 ‘Write brief’ to Done (not applied)");
    expect(turns[2].parts[0].text).toContain("Move those to Done");
    // Workspace data rides only on the newest turn.
    expect(turns[2].parts[0].text).toContain("<open_tasks>");
    expect(turns[0].parts[0].text).not.toContain("<open_tasks>");
    // The prompt tells the model the person's role.
    expect(bodies[1].systemInstruction.parts[0].text).toContain("the owner in this workspace");
    // A task named in the request gets its details (description) in the prompt.
    await owner.as.action(api.assistant.ask, { wsId: "ws_a", question: "Rewrite the description of TSK-1", threadId: first.threadId });
    expect(bodies[2].contents[bodies[2].contents.length - 1].parts[0].text).toContain("<task_details>");
    const threads = await owner.as.query(api.assistant.threads, { wsId: "ws_a", paginationOpts: page });
    expect(threads.page).toHaveLength(1);
  });

  test("leaving the workspace, deleting the account, or deleting the workspace removes the chats", async () => {
    const { t, owner, member, guest } = await setup();
    vi.stubEnv("GEMINI_API_KEY", "test-key");
    mockGemini(() => ({ answer: "Hi.", changes: [] }));
    const r = await member.as.action(api.assistant.ask, { wsId: "ws_a", question: "Hello" });
    await owner.as.action(api.assistant.ask, { wsId: "ws_a", question: "Hello" });
    await guest.as.action(api.assistant.ask, { wsId: "ws_a", question: "Hello" });
    const owners = async () => (await t.run((ctx) => ctx.db.query("assistantThreads").collect())).map((x) => x.userId).sort();
    // Removed from the workspace: their chats there go; everyone else's stay.
    await apply(owner, [{ c: "members", id: `ws_a:${member.userId}`, op: "del" }]);
    expect((await member.as.query(api.assistant.messages, { threadId: r.threadId, paginationOpts: page })).page).toEqual([]);
    expect(await owners()).toEqual([owner.userId, guest.userId].sort());
    // Account deletion.
    await guest.as.mutation(api.account.deleteAccount, { confirmEmail: "gus.client@taskeni.test" });
    expect(await owners()).toEqual([owner.userId]);
    // Workspace deletion.
    await apply(owner, [{ c: "workspaces", id: "ws_a", op: "del" }]);
    expect(await t.run((ctx) => ctx.db.query("assistantThreads").collect())).toEqual([]);
    expect(await t.run((ctx) => ctx.db.query("assistantMessages").collect())).toEqual([]);
  });
});

/* ───────── validation of every kind ───────── */

const base = (role: "owner" | "admin" | "member" | "guest" = "owner", plan: Partial<NonNullable<AssistantData["plan"]>> = {}): AssistantData => ({
  boards: [
    {
      id: "b_a", name: "Sprint", visibility: "workspace", memberIds: ["u_dana", "u_gus"], creatorId: "u_dana", description: "", icon: "columns-3",
      lists: [{ id: "l_todo", name: "To do", wipLimit: null }, { id: "l_doing", name: "Doing", wipLimit: 3 }, { id: "l_done", name: "Done", wipLimit: null }],
      completionListId: "l_done", labels: [{ id: "lb_bug", name: "Bug" }],
      fields: [{ id: "cf_pts", name: "Points", type: "number", options: [] }, { id: "cf_size", name: "Size", type: "select", options: ["S", "M", "L"] }, { id: "cf_url", name: "Spec", type: "url", options: [] }],
      rules: [{ id: "au_1", name: "Auto-assign", enabled: true }],
    },
    { id: "b_m", name: "Marketing", visibility: "workspace", memberIds: [], lists: [{ id: "l_ideas", name: "Ideas" }], completionListId: null, labels: [{ id: "lb_m_bug", name: "bug" }] },
    { id: "b_p", name: "Hiring", visibility: "private", memberIds: ["u_dana"], lists: [{ id: "l_s", name: "Applied" }], completionListId: null, labels: [] },
  ],
  tasks: [
    { id: "t_1", key: "TSK-1", title: "Write brief", boardId: "b_a", listId: "l_todo", assigneeIds: [], labelIds: ["lb_bug"], dueDate: "2026-10-23", priority: "none", done: false, descLen: 5000, descShown: false, checklists: [{ id: "cl_1", title: "Steps", items: [{ id: "ci_1", text: "Outline", done: false }, { id: "ci_2", text: "Draft", done: true }] }], followers: ["u_dana"], blockedBy: [] },
    { id: "t_2", key: "TSK-2", title: "Review", boardId: "b_a", listId: "l_doing", assigneeIds: ["u_priya"], labelIds: [], dueDate: null, priority: "high", done: false, descLen: 0, seriesId: "s_1", parentId: "t_1" },
    { id: "t_3", key: "TSK-3", title: "Ship", boardId: "b_a", listId: "l_doing", assigneeIds: [], labelIds: [], dueDate: null, priority: "none", done: false, blockedBy: ["t_2"] },
  ],
  people: [
    { id: "u_dana", name: "Dana Reyes", role: "owner", email: "dana@taskeni.test" },
    { id: "u_priya", name: "Priya Shah", role: "member", email: "priya@taskeni.test" },
    { id: "u_gus", name: "Gus Client", role: "guest", email: "gus@client.test" },
  ],
  me: { id: role === "owner" ? "u_dana" : role === "guest" ? "u_gus" : "u_priya", role },
  workspace: { name: "Team", timezone: "UTC", defaultVisibility: "workspace" },
  plan: { name: "Pro", automations: true, shareLinks: true, memberLimit: null, seats: 2, guestsPerBoard: null, ...plan },
  invites: [{ email: "pending@x.test", role: "member", boardId: null }],
  notify: { comments: false },
});

/** Each kind: one proposal that should resolve, with its line, and one that should be refused, with its reason. */
const KINDS: [string, RawChange, string, RawChange, RegExp][] = [
  ["rename", { type: "rename", task: "TSK-1", title: "Write the brief" }, "Rename TSK-1 ‘Write brief’ to ‘Write the brief’", { type: "rename", task: "TSK-9", title: "x" }, /not a task you can see/],
  ["describe", { type: "describe", task: "TSK-1", description: "More detail", mode: "append" }, "Add to the description of TSK-1 ‘Write brief’: “More detail”", { type: "describe", task: "TSK-1", description: "All new" }, /only saw part of/],
  ["due", { type: "due", task: "TSK-1", date: "2026-10-30", time: "14:00" }, "Set the due date of TSK-1 ‘Write brief’ to Oct 30, 2026 at 2:00 PM", { type: "due", task: "TSK-2", time: "09:00" }, /needs a due date/],
  ["start", { type: "start", task: "TSK-1", date: "2026-10-20" }, "Set the start date of TSK-1 ‘Write brief’ to Oct 20, 2026", { type: "start", task: "TSK-1", date: "2026-11-30" }, /start after it’s due/],
  ["reminder", { type: "reminder", task: "TSK-1", reminder: "1" }, "Remind about TSK-1 ‘Write brief’ 1 day before", { type: "reminder", task: "TSK-2", reminder: "1" }, /needs a due date/],
  ["snooze", { type: "snooze", task: "TSK-1", date: "2099-01-05" }, "Snooze TSK-1 ‘Write brief’ until Jan 5, 2099", { type: "snooze", task: "TSK-1", date: "2020-01-01" }, /after today/],
  ["snooze (unsnooze)", { type: "snooze", task: "TSK-1", date: "2099-01-05" }, "Snooze TSK-1 ‘Write brief’ until Jan 5, 2099", { type: "snooze", task: "TSK-2", date: null }, /isn’t snoozed/],
  ["repeat", { type: "repeat", task: "TSK-1", repeat: { freq: "weekly", weekdays: ["Mon", "Wed"] } }, "Make TSK-1 ‘Write brief’ repeat: Weekly on Mon, Wed, starting Oct 23, 2026", { type: "repeat", task: "TSK-1", repeat: { freq: "none" } }, /doesn’t repeat/],
  ["repeat (stop)", { type: "repeat", task: "TSK-2", repeat: { freq: "none" } }, "Stop TSK-2 ‘Review’ repeating (no new occurrences; existing ones stay)", { type: "repeat", task: "TSK-2", repeat: { freq: "hourly" } }, /repeat daily/],
  ["follow", { type: "follow", task: "TSK-2" }, "Follow TSK-2 ‘Review’", { type: "follow", task: "TSK-1" }, /already follow/],
  ["unfollow", { type: "unfollow", task: "TSK-1", person: "Dana" }, "Stop following TSK-1 ‘Write brief’", { type: "unfollow", task: "TSK-1", person: "Priya" }, /doesn’t follow/],
  ["checklist", { type: "checklist", task: "TSK-1", checklist: "Launch", items: ["Book room", "Send invite"] }, "Add a checklist ‘Launch’ to TSK-1 ‘Write brief’ with 2 items: “Book room”, “Send invite”", { type: "checklist", task: "TSK-1", items: [] }, /at least one item/],
  ["check", { type: "check", task: "TSK-1", item: "outline" }, "Tick ‘Outline’ on TSK-1 ‘Write brief’", { type: "check", task: "TSK-1", item: "Draft" }, /already ticked/],
  ["uncheck", { type: "uncheck", task: "TSK-1", item: "Draft" }, "Untick ‘Draft’ on TSK-1 ‘Write brief’", { type: "uncheck", task: "TSK-1", item: "Nope" }, /no checklist item/],
  ["block", { type: "block", task: "TSK-3", blocker: "TSK-1" }, "Mark TSK-3 ‘Ship’ as blocked by TSK-1 ‘Write brief’", { type: "block", task: "TSK-2", blocker: "TSK-3" }, /would block each other/],
  ["unblock", { type: "unblock", task: "TSK-3", blocker: "Review" }, "Remove TSK-2 ‘Review’ as a blocker of TSK-3 ‘Ship’", { type: "unblock", task: "TSK-3", blocker: "TSK-1" }, /isn’t blocking/],
  ["estimate", { type: "estimate", task: "TSK-1", minutes: 90 }, "Set the estimate of TSK-1 ‘Write brief’ to 1h 30m", { type: "estimate", task: "TSK-1", minutes: -5 }, /isn’t an estimate/],
  ["log_time", { type: "log_time", task: "TSK-1", minutes: 45 }, "Log 45m on TSK-1 ‘Write brief’ (as you)", { type: "log_time", task: "TSK-1", minutes: 5000 }, /between 1 minute and 24 hours/],
  ["field (number)", { type: "field", task: "TSK-1", field: "points", value: "5" }, "Set Points on TSK-1 ‘Write brief’ to 5", { type: "field", task: "TSK-1", field: "Points", value: "five" }, /takes a number/],
  ["field (select)", { type: "field", task: "TSK-1", field: "Size", value: "m" }, "Set Size on TSK-1 ‘Write brief’ to M", { type: "field", task: "TSK-1", field: "Size", value: "XL" }, /is one of S, M, L/],
  ["field (url)", { type: "field", task: "TSK-1", field: "Spec", value: "https://x.test/spec" }, "Set Spec on TSK-1 ‘Write brief’ to https://x.test/spec", { type: "field", task: "TSK-1", field: "Spec", value: "x.test" }, /starting with https/],
  ["archive_task", { type: "archive_task", task: "TSK-2" }, "Archive TSK-2 ‘Review’ (restorable from the board’s Archived items)", { type: "delete_task", task: "TSK-2" }, /never deletes anything/],
  ["move (other board)", { type: "move", task: "TSK-1", board: "Marketing", list: "Ideas" }, "Move TSK-1 ‘Write brief’ to Marketing → Ideas", { type: "move", task: "TSK-1", board: "Marketing", list: "Applied" }, /no list ‘Applied’ on Marketing/],
  ["create (rich)", { type: "create", title: "Plan launch", board: "Sprint", list: "Doing", people: ["Dana", "Priya Shah"], labels: ["Bug"], priority: "urgent", description: "Steps", date: "2026-11-02", start: "2026-10-28" }, "Create ‘Plan launch’ in Sprint → Doing, due Nov 2, 2026, starting Oct 28, 2026, assigned to Dana Reyes and Priya Shah, labelled ‘Bug’, priority Urgent, with a description", { type: "create", title: "Hire", board: "Hiring", person: "Priya" }, /no one called ‘Priya’ can see Hiring/],
  ["create (subtask)", { type: "create", title: "Proofread", parent: "TSK-1" }, "Create ‘Proofread’ in Sprint → To do, as a subtask of TSK-1 ‘Write brief’", { type: "create", title: "Orphan", parent: "TSK-77" }, /can’t be the parent/],
  ["create_board", { type: "create_board", name: "Launch", template: "Development sprint", icon: "rocket" }, "Create the board ‘Launch’ from the Development sprint template (Backlog → To do → In progress → In review → Done, 3 starter tasks), visible to the workspace", { type: "create_board", name: "sprint" }, /already a board called/],
  ["rename_board", { type: "rename_board", board: "Sprint", name: "Sprint 12" }, "Rename the board Sprint to ‘Sprint 12’", { type: "rename_board", board: "Sprint", name: "Marketing" }, /already a board called/],
  ["describe_board", { type: "describe_board", board: "Sprint", description: "Two-week cycle" }, "Set the description of Sprint to “Two-week cycle”", { type: "describe_board", board: "Nope", description: "x" }, /no board ‘Nope’/],
  ["board_icon", { type: "board_icon", board: "Sprint", icon: "rocket" }, "Change the icon of Sprint to Launch", { type: "board_icon", board: "Sprint", icon: "unicorn" }, /isn’t one of the board icons/],
  ["board_visibility", { type: "board_visibility", board: "Sprint", visibility: "private" }, "Make Sprint private (only its 2 members can see it)", { type: "board_visibility", board: "Hiring", visibility: "private" }, /already private/],
  ["archive_board", { type: "archive_board", board: "Marketing" }, "Archive the board Marketing (restore it from All boards → Archived)", { type: "archive_board", board: "Hiring Pipeline" }, /no board/],
  ["create_list", { type: "create_list", board: "Sprint", name: "Review", position: 3 }, "Add the list ‘Review’ to Sprint at position 3", { type: "create_list", board: "Sprint", name: "doing" }, /already has a list/],
  ["rename_list", { type: "rename_list", board: "Sprint", list: "Doing", name: "In progress" }, "Rename the list ‘Doing’ on Sprint to ‘In progress’", { type: "rename_list", board: "Sprint", list: "Doing", name: "To do" }, /already has a list/],
  ["reorder_list", { type: "reorder_list", board: "Sprint", list: "Done", position: 1 }, "Move the list ‘Done’ on Sprint to position 1 of 3", { type: "reorder_list", board: "Sprint", list: "To do", position: 1 }, /already at position 1/],
  ["wip_limit", { type: "wip_limit", board: "Sprint", list: "To do", limit: 5 }, "Limit ‘To do’ on Sprint to 5 tasks", { type: "wip_limit", board: "Sprint", list: "Doing", limit: 3 }, /already has that limit/],
  ["archive_list", { type: "archive_list", board: "Sprint", list: "Doing" }, "Archive the list ‘Doing’ on Sprint and the tasks in it (restorable from the board’s Archived items)", { type: "archive_list", board: "Marketing", list: "Ideas" }, /only list/],
  ["create_label", { type: "create_label", board: "Sprint", name: "Launch", tone: "blue" }, "Add the label ‘Launch’ to Sprint", { type: "create_label", board: "Sprint", name: "bug" }, /already has a label/],
  ["rename_label", { type: "rename_label", board: "Sprint", label: "Bug", name: "Defect" }, "Rename the label ‘Bug’ on Sprint to ‘Defect’", { type: "rename_label", board: "Sprint", label: "Feature", name: "x" }, /no label ‘Feature’/],
  ["invite", { type: "invite", email: "sam@x.test", role: "member" }, "Invite sam@x.test to the workspace as a member", { type: "invite", email: "priya@taskeni.test" }, /already in this workspace/],
  ["invite (guest)", { type: "invite", email: "client@x.test", role: "guest", board: "Sprint" }, "Invite client@x.test as a guest on Sprint", { type: "invite", email: "client@x.test", role: "guest" }, /say which board/],
  ["set_role", { type: "set_role", person: "Priya", role: "admin" }, "Make Priya Shah an admin", { type: "set_role", person: "Dana Reyes", role: "member" }, /owns the workspace/],
  ["workspace_settings", { type: "workspace_settings", timezone: "Asia/Dhaka", visibility: "private" }, "Set its time zone to Asia/Dhaka, make new boards private by default", { type: "workspace_settings", timezone: "Mars/Olympus" }, /isn’t a time zone/],
  ["notification_setting", { type: "notification_setting", setting: "comments", on: true }, "Turn on your “Comments on tasks you follow” notifications", { type: "notification_setting", setting: "comments", on: false }, /already off/],
  ["automation", { type: "automation", board: "Sprint", name: "Review → Priya", trigger: { type: "moved_to_list", list: "Doing" }, actions: [{ type: "assign", person: "Priya" }, { type: "set_priority", priority: "high" }] }, "Add the rule ‘Review → Priya’ on Sprint: when a task moves to Doing, assign Priya Shah and set priority High", { type: "automation", board: "Sprint", trigger: { type: "moved_to_list", list: "Shipped" }, actions: [{ type: "mark_done" }] }, /no list ‘Shipped’/],
  ["automation (switch off)", { type: "automation", board: "Sprint", name: "auto-assign", enabled: false }, "Turn off the rule ‘Auto-assign’ on Sprint", { type: "automation", board: "Sprint", name: "auto-assign", enabled: true }, /already on/],
  ["share_link", { type: "share_link", board: "Sprint", expires_days: 7 }, "Create a read-only share link for Sprint (expires in 7 days, no names shown)", { type: "share_link", board: "Hiring" }, /private boards can’t be shared/],
];

describe("Keni AI: each change kind", () => {
  test.each(KINDS)("%s: resolves, and refuses what doesn't fit", (_name, good, line, bad, why) => {
    const ok = validateChanges(base(), [good]);
    expect(ok.dropped).toEqual([]);
    expect(ok.changes).toHaveLength(1);
    if (line) expect(ok.changes[0].line).toBe(line);
    const no = validateChanges(base(), [bad]);
    expect(no.changes).toEqual([]);
    expect(no.dropped.join(" ")).toMatch(why);
  });

  test("resolved changes carry ids, and say when Undo can't take them back", () => {
    const { changes } = validateChanges(base(), [
      { type: "move", task: "TSK-1", board: "Marketing", list: "Ideas" },
      { type: "invite", email: "sam@x.test", role: "admin" },
      { type: "field", task: "TSK-2", field: "Size", value: "L" },
    ]);
    expect(changes[0]).toMatchObject({ taskId: "t_1", boardId: "b_m", listId: "l_ideas", undoable: true, warn: null });
    expect(changes[0].line).toBe("Move TSK-1 ‘Write brief’ to Marketing → Ideas");
    expect(changes[1]).toMatchObject({ type: "invite", email: "sam@x.test", role: "admin", undoable: false });
    expect(changes[1].warn).toMatch(/Sends an invitation email/);
    expect(changes[2]).toMatchObject({ fieldId: "cf_size", value: "L" });
  });

  test("values the model puts in the wrong slot still count, and a checklist sent item by item becomes one change", () => {
    const { changes, dropped } = validateChanges(base(), [
      { type: "priority", task: "TSK-1", value: "high" },
      { type: "checklist", task: "TSK-1", title: "QA", value: "Reproduce" },
      { type: "checklist", task: "TSK-1", title: "QA", value: "Fix" },
      { type: "check", task: "TSK-1", checklist: "QA", item: "Fix" },
    ]);
    expect(dropped).toEqual([]);
    expect(changes.map((c) => c.type)).toEqual(["priority", "checklist", "check"]);
    expect(changes[0]).toMatchObject({ priority: "high" });
    expect(changes[1]).toMatchObject({ items: ["Reproduce", "Fix"], line: "Add a checklist ‘QA’ to TSK-1 ‘Write brief’ with 2 items: “Reproduce”, “Fix”" });
    expect(changes[2]).toMatchObject({ itemId: (changes[1].itemIds as string[])[1], deps: [1] });
  });

  test("never: deleting, billing, ownership, the owner's role, your own role", () => {
    const { changes, dropped } = validateChanges(base(), [
      { type: "delete_board", board: "Sprint" },
      { type: "delete_comment", task: "TSK-1" },
      { type: "remove_member", person: "Priya" },
      { type: "change_plan", plan: "business" },
      { type: "transfer_ownership", person: "Priya" },
      { type: "set_role", person: "Dana Reyes", role: "admin" },
    ]);
    expect(changes).toEqual([]);
    expect(dropped.filter((d) => /never deletes anything/.test(d))).toHaveLength(3);
    expect(dropped.filter((d) => /can’t change billing, the plan, or who owns/.test(d))).toHaveLength(2);
    expect(dropped[5]).toMatch(/owns the workspace/);
    expect(validateChanges(base("admin"), [{ type: "set_role", person: "Priya", role: "guest" }]).dropped[0]).toMatch(/won’t change your own role/);
  });
});

describe("Keni AI: roles and plans", () => {
  const sensitive: RawChange[] = [
    { type: "invite", email: "sam@x.test" },
    { type: "set_role", person: "Gus", role: "member" },
    { type: "workspace_settings", name: "New name" },
  ];
  test("only owners and admins can invite, change roles, or change workspace settings", () => {
    expect(validateChanges(base("owner"), sensitive).changes).toHaveLength(3);
    expect(validateChanges(base("admin"), sensitive).changes).toHaveLength(3);
    const member = validateChanges(base("member"), sensitive);
    expect(member.changes).toEqual([]);
    expect(member.dropped).toEqual([
      "Only workspace owners and admins can invite people.",
      "Only workspace owners and admins can change roles.",
      "Only workspace owners and admins can change workspace settings.",
    ]);
  });

  test("guests can work on tasks but not on boards, rules, or sharing", () => {
    const r = validateChanges(base("guest"), [
      { type: "priority", task: "TSK-1", priority: "low" },
      { type: "create_board", name: "Mine" },
      { type: "create_list", board: "Sprint", name: "Extra" },
      { type: "automation", board: "Sprint", name: "x", trigger: { type: "completed" }, actions: [{ type: "mark_done" }] },
      { type: "share_link", board: "Sprint" },
      { type: "invite", email: "a@b.test" },
    ]);
    expect(r.changes.map((c) => c.type)).toEqual(["priority"]);
    expect(r.dropped).toHaveLength(5);
    expect(r.dropped.slice(0, 2).every((d) => /Guests can’t change boards/.test(d))).toBe(true);
  });

  test("plans: rules and share links need Pro; member seats and guests per board are counted", () => {
    const free = base("owner", { name: "Free", automations: false, shareLinks: false, memberLimit: 3, seats: 2, guestsPerBoard: 1 });
    const r = validateChanges(free, [
      { type: "automation", board: "Sprint", name: "x", trigger: { type: "completed" }, actions: [{ type: "mark_done" }] },
      { type: "share_link", board: "Sprint" },
      { type: "invite", email: "one@x.test" }, // 2 seats + 1 pending = full
      { type: "invite", email: "client@x.test", role: "guest", board: "Sprint" }, // Gus is already its one guest
    ]);
    expect(r.changes).toEqual([]);
    expect(r.dropped[0]).toMatch(/automations are on Pro and Business; this workspace is on Free/);
    expect(r.dropped[1]).toMatch(/Share links are on Pro and Business/);
    expect(r.dropped[2]).toMatch(/room for 3 members, counting pending invitations/);
    expect(r.dropped[3]).toMatch(/allows 1 guests per board/);
  });

  test("the server enforces the same rules when the app applies them", async () => {
    const { t, member, guest } = await setup();
    await expect(apply(member, [{ c: "invitations", id: "inv_1", op: "put", f: { wsId: "ws_a", email: "sam@x.test", role: "member" } }])).rejects.toThrow(/owner or an admin/);
    await expect(apply(member, [{ c: "workspaces", id: "ws_a", op: "put", f: { timezone: "Asia/Dhaka" } }])).rejects.toThrow(/owner or an admin/);
    await expect(guest.as.mutation(api.automations.save, { boardId: "b_a", name: "x", enabled: true, trigger: { type: "completed" }, actions: [{ type: "mark_done" }] })).rejects.toThrow(/Guests can.t change board automations/);
    await expect(guest.as.mutation(api.share.create, { boardId: "b_a", expiresInDays: 7, showPeople: false })).rejects.toThrow(/Guests can.t share/);
    await expect(apply(guest, [{ c: "boards", id: "b_a", op: "put", f: { visibility: "private" } }])).rejects.toThrow(/Guests can.t change who sees/);
    await t.run(async (ctx) => {
      const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", "ws_a")).unique();
      await ctx.db.patch(ws!._id, { plan: "free" });
    });
    await expect(member.as.mutation(api.automations.save, { boardId: "b_a", name: "x", enabled: true, trigger: { type: "completed" }, actions: [{ type: "mark_done" }] })).rejects.toThrow();
  });
});

describe("Keni AI: batches that build on themselves", () => {
  test("a board, its lists and label, tasks in them, a subtask, and a rule — in order, with dependencies", () => {
    const { changes, dropped } = validateChanges(base(), [
      { type: "create_board", name: "Launch plan" },
      { type: "create_list", board: "Launch plan", name: "Ideas", position: 1 },
      { type: "create_label", board: "Launch plan", name: "Press" },
      { type: "create", title: "Draft the post", board: "Launch plan", list: "Ideas", labels: ["Press"], person: "Priya" },
      { type: "create", title: "Proofread", parent: "Draft the post" },
      { type: "label", task: "Draft the post", label: "Press" }, // already has it from creation
      { type: "assign", task: "Draft the post", person: "Dana" },
      { type: "move", task: "Draft the post", list: "Done" },
      { type: "automation", board: "Launch plan", name: "Ideas → Dana", trigger: { type: "created_in_list", list: "Ideas" }, actions: [{ type: "add_label", label: "Press" }] },
      { type: "create", title: "Too early", board: "Launch board" }, // not a name that exists
    ]);
    expect(changes.map((c) => c.type)).toEqual(["create_board", "create_list", "create_label", "create", "create", "assign", "move", "automation"]);
    const [board, list, label, post, proof, assign, move, rule] = changes;
    expect(board.newId).toMatch(/^new:b/);
    expect(list).toMatchObject({ boardId: board.newId, deps: [0] });
    expect(label).toMatchObject({ boardId: board.newId, deps: [0] });
    expect(post).toMatchObject({ boardId: board.newId, listId: list.newId, labelIds: [label.newId], userIds: ["u_priya"], deps: [0, 1, 2] });
    expect(proof).toMatchObject({ parentId: post.newId, boardId: board.newId, listId: list.newId, deps: [0, 1, 3] });
    expect(proof.line).toBe("Create ‘Proofread’ in Launch plan → Ideas, as a subtask of the new task ‘Draft the post’");
    expect(assign).toMatchObject({ taskId: post.newId, userId: "u_dana", deps: [3] });
    // The template's last list is the board's completion list.
    expect(move.listId).toBe((board.listIds as string[])[2]);
    expect(move.deps).toEqual([0, 3]);
    expect(rule).toMatchObject({ trigger: { type: "created_in_list", listId: list.newId }, actions: [{ type: "add_label", labelId: label.newId }], deps: [0, 1, 2] });
    expect(dropped).toEqual([expect.stringMatching(/already has the label Press/), expect.stringMatching(/no board ‘Launch board’/)]);
  });

  test("later changes see earlier ones: a rename, an archived list, a reordered list", () => {
    const { changes, dropped } = validateChanges(base(), [
      { type: "rename_list", board: "Sprint", list: "Doing", name: "In progress" },
      { type: "move", task: "TSK-1", list: "In progress" },
      { type: "archive_list", board: "Sprint", list: "To do" },
      { type: "move", task: "TSK-1", list: "To do" },
      { type: "rename_board", board: "Sprint", name: "Sprint 12" },
      { type: "create_list", board: "Sprint 12", name: "QA" },
    ]);
    expect(changes.map((c) => c.type)).toEqual(["rename_list", "move", "archive_list", "rename_board", "create_list"]);
    expect(changes[1]).toMatchObject({ listId: "l_doing" });
    expect(dropped).toEqual([expect.stringMatching(/no list ‘To do’/)]);
  });
});
