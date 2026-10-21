// @vitest-environment edge-runtime
/// <reference types="vite/client" />
/*
 * Client share links, Reports, Smart search, and Ask Taskeni: permissions and what each one
 * may (and may never) show or change. Gemini is mocked through `fetch`.
 */
import { convexTest } from "convex-test";
import { afterEach, describe, expect, test, vi } from "vitest";
import rateLimiterTest from "@convex-dev/rate-limiter/test";
import mcpTest from "@convex-dev/mcp/test";
import presenceTest from "@convex-dev/presence/test";
import { api, internal } from "./_generated/api";
import schema from "./schema";
import { validateChanges, type AssistantData } from "./lib/assistant";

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

const task = (id: string, extra: Record<string, unknown> = {}): Op => ({
  c: "tasks", id, op: "put",
  f: { boardId: "b_a", listId: "l_todo", order: 0, title: "Task " + id, assigneeIds: [], labelIds: [], checklists: [], attachments: [], followers: [], done: false, ...extra },
});

/** Owner, member, and guest; a shared board (To do / Review / Done) and a private board only the owner is on. */
async function setup(plan: "free" | "pro" = "pro") {
  const t = makeT();
  const owner = await person(t, "Dana Reyes");
  const member = await person(t, "Priya Shah");
  const guest = await person(t, "Gus Client");
  await apply(owner, [
    { c: "workspaces", id: "ws_a", op: "put", f: { name: "Team", timezone: "UTC" } },
    {
      c: "boards", id: "b_a", op: "put",
      f: { wsId: "ws_a", name: "Sprint", visibility: "workspace", memberIds: [owner.userId], labels: [{ id: "lb_bug", name: "Bug", tone: "danger" }, { id: "lb_launch", name: "Launch", tone: "blue" }], listOrder: ["l_todo", "l_review", "l_done"], completionListId: "l_done" },
    },
    { c: "lists", id: "l_todo", op: "put", f: { boardId: "b_a", name: "To do", order: 0 } },
    { c: "lists", id: "l_review", op: "put", f: { boardId: "b_a", name: "Review", order: 1 } },
    { c: "lists", id: "l_done", op: "put", f: { boardId: "b_a", name: "Done", order: 2 } },
    { c: "boards", id: "b_secret", op: "put", f: { wsId: "ws_a", name: "Hiring", visibility: "private", memberIds: [owner.userId], labels: [], listOrder: ["l_s"] } },
    { c: "lists", id: "l_s", op: "put", f: { boardId: "b_secret", name: "Applied", order: 0 } },
  ]);
  await t.run(async (ctx) => {
    await ctx.db.insert("members", { wsId: "ws_a", userId: member.userId, role: "member", joinedAt: Date.now() });
    await ctx.db.insert("members", { wsId: "ws_a", userId: guest.userId, role: "guest", joinedAt: Date.now() });
    const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", "ws_a")).unique();
    await ctx.db.patch(ws!._id, { plan });
    const b = await ctx.db.query("boards").withIndex("by_cid", (q) => q.eq("cid", "b_a")).unique();
    await ctx.db.patch(b!._id, { memberIds: [owner.userId, guest.userId] });
  });
  return { t, owner, member, guest };
}

const getTask = (t: T, cid: string) => t.run((ctx) => ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", cid)).unique());
const setAi = (t: T, enabled: boolean) => t.run(async (ctx) => {
  const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", "ws_a")).unique();
  await ctx.db.patch(ws!._id, { ai: { enabled } });
});

afterEach(() => {
  vi.unstubAllGlobals();
  vi.unstubAllEnvs();
  vi.useRealTimers();
});

/* ───────── client share links ───────── */

describe("client share links", () => {
  async function withContent() {
    const env = await setup();
    await apply(env.owner, [
      task("t_1", {
        title: "Homepage hero", description: "SECRET-DESCRIPTION", dueDate: "2026-11-02", labelIds: ["lb_launch"], assigneeIds: [env.member.userId],
        checklists: [{ id: "cl", title: "Steps", items: [{ id: "i1", text: "Copy", done: true }, { id: "i2", text: "Image", done: false }] }],
        timeLogs: [{ id: "tl", minutes: 30, note: "SECRET-TIMELOG" }], custom: { cf: "SECRET-FIELD" },
      }),
      { c: "comments", id: "c_1", op: "put", f: { taskId: "t_1", body: "SECRET-COMMENT" } },
      task("t_sub", { title: "Subtask", parentId: "t_1" }),
      task("t_arch", { title: "Archived one", archived: true }),
      { c: "tasks", id: "t_priv", op: "put", f: { boardId: "b_secret", listId: "l_s", order: 0, title: "SECRET-PRIVATE", assigneeIds: [], labelIds: [], checklists: [], attachments: [], followers: [], done: false } },
    ]);
    return env;
  }

  test("Free workspaces get the upgrade message; guests and private boards can't share", async () => {
    const free = await setup("free");
    await expect(free.owner.as.mutation(api.share.create, { boardId: "b_a", expiresInDays: 7, showPeople: false })).rejects.toThrow(/Pro plan/);
    expect((await free.owner.as.query(api.share.list, { boardId: "b_a" })).allowed).toBe(false);

    const { owner, guest } = await setup();
    await expect(guest.as.mutation(api.share.create, { boardId: "b_a", expiresInDays: 7, showPeople: false })).rejects.toThrow(/Guests/);
    await expect(guest.as.query(api.share.list, { boardId: "b_a" })).rejects.toThrow(/Guests/);
    await expect(owner.as.mutation(api.share.create, { boardId: "b_secret", expiresInDays: null, showPeople: false })).rejects.toThrow(/Private boards/);
  });

  test("visitors see lists, titles, due dates, labels, checklist progress — never private data", async () => {
    const { t, owner, member } = await withContent();
    const { token } = await member.as.mutation(api.share.create, { boardId: "b_a", expiresInDays: 30, showPeople: false });
    // Only the hash is stored.
    const stored = await t.run((ctx) => ctx.db.query("shareLinks").collect());
    expect(JSON.stringify(stored)).not.toContain(token);

    const page = await t.query(api.share.publicBoard, { token });
    if (page.status !== "ok") throw new Error("expected the board");
    expect(page.board.name).toBe("Sprint");
    expect(page.lists.map((l) => l.name)).toEqual(["To do", "Review", "Done"]);
    expect(page.tasks.map((x) => x.title)).toEqual(["Homepage hero"]); // no subtasks, archived, or private-board tasks
    expect(page.tasks[0]).toEqual({
      id: "t_1", listId: "l_todo", title: "Homepage hero", done: false, dueDate: "2026-11-02",
      labels: [{ name: "Launch", tone: "blue" }], checklist: { done: 1, total: 2 }, assignees: [],
    });
    const json = JSON.stringify(page);
    for (const secret of ["SECRET-DESCRIPTION", "SECRET-COMMENT", "SECRET-TIMELOG", "SECRET-FIELD", "SECRET-PRIVATE", "TSK-", "Priya"]) expect(json).not.toContain(secret);

    // Assignee first names only when the link says so.
    const named = await owner.as.mutation(api.share.create, { boardId: "b_a", expiresInDays: null, showPeople: true });
    const withPeople = await t.query(api.share.publicBoard, { token: named.token });
    expect(withPeople.status === "ok" && withPeople.tasks[0].assignees).toEqual(["Priya"]);
  });

  test("revoked and expired links show as expired; private or deleted boards stop every link", async () => {
    const { t, owner } = await withContent();
    const a = await owner.as.mutation(api.share.create, { boardId: "b_a", expiresInDays: 7, showPeople: false });
    const b = await owner.as.mutation(api.share.create, { boardId: "b_a", expiresInDays: 7, showPeople: false });
    await owner.as.mutation(api.share.revoke, { id: a.id });
    expect(await t.query(api.share.publicBoard, { token: a.token })).toEqual({ status: "expired" });
    await t.mutation(internal.share.expire, { id: b.id });
    expect(await t.query(api.share.publicBoard, { token: b.token })).toEqual({ status: "expired" });
    expect((await owner.as.query(api.share.list, { boardId: "b_a" })).links).toHaveLength(0);
    expect(await t.query(api.share.publicBoard, { token: "f".repeat(48) })).toEqual({ status: "unavailable" });

    const c = await owner.as.mutation(api.share.create, { boardId: "b_a", expiresInDays: null, showPeople: false });
    await apply(owner, [{ c: "boards", id: "b_a", op: "put", f: { visibility: "private" } }]);
    expect(await t.query(api.share.publicBoard, { token: c.token })).toEqual({ status: "unavailable" });
    await apply(owner, [{ c: "boards", id: "b_a", op: "put", f: { visibility: "workspace" } }]);
    expect((await t.query(api.share.publicBoard, { token: c.token })).status).toBe("ok");
    await apply(owner, [{ c: "boards", id: "b_a", op: "del" }]);
    expect(await t.query(api.share.publicBoard, { token: c.token })).toEqual({ status: "unavailable" });
    expect(await t.run((ctx) => ctx.db.query("shareLinks").collect())).toHaveLength(0); // links go with their board
  });

  test("a view counts once per visitor session", async () => {
    const { t, owner } = await withContent();
    const { token } = await owner.as.mutation(api.share.create, { boardId: "b_a", expiresInDays: null, showPeople: false });
    await t.mutation(api.share.recordView, { token, visitor: "visitor-one-123" });
    await t.mutation(api.share.recordView, { token, visitor: "visitor-one-123" });
    await t.mutation(api.share.recordView, { token, visitor: "visitor-two-456" });
    expect((await owner.as.query(api.share.list, { boardId: "b_a" })).links[0].views).toBe(2);
  });
});

/* ───────── reports ───────── */

describe("reports", () => {
  test("work starts when a task leaves its board's first list (or is created outside it)", async () => {
    const { t, owner } = await setup();
    await apply(owner, [task("t_new"), task("t_mid", { listId: "l_review" })]);
    expect((await getTask(t, "t_new"))?.startedAt).toBeNull();
    expect((await getTask(t, "t_mid"))?.startedAt).toBeGreaterThan(0);
    await apply(owner, [{ c: "tasks", id: "t_new", op: "put", f: { title: "Renamed" } }]);
    expect((await getTask(t, "t_new"))?.startedAt).toBeNull();
    await apply(owner, [{ c: "tasks", id: "t_new", op: "put", f: { listId: "l_review" } }]);
    const started = (await getTask(t, "t_new"))?.startedAt;
    expect(started).toBeGreaterThan(0);
    // Moving back and out again keeps the first start.
    await apply(owner, [{ c: "tasks", id: "t_new", op: "put", f: { listId: "l_todo" } }]);
    await apply(owner, [{ c: "tasks", id: "t_new", op: "put", f: { listId: "l_done" } }]);
    expect((await getTask(t, "t_new"))?.startedAt).toBe(started);
  });

  test("Pro only; counts only boards the viewer can see; filters by board, assignee, and label", async () => {
    const free = await setup("free");
    await expect(free.owner.as.query(api.reports.data, { wsId: "ws_a", weeks: 4, now: Date.now(), boardId: null, assigneeId: null, label: null })).rejects.toThrow(/Pro plan/);

    const { t, owner, member } = await setup();
    const now = Date.parse("2026-10-15T12:00:00Z");
    const day = 86400e3;
    await t.run(async (ctx) => {
      const mk = (cid: string, boardId: string, listId: string, f: Record<string, unknown>) => ctx.db.insert("tasks", {
        cid, wsId: "ws_a", boardId, listId, order: 0, key: cid, title: cid, assigneeIds: [], labelIds: [], done: false, checklists: [], attachments: [], followers: [],
        createdAt: now - 20 * day, updatedAt: now - day, ...f,
      } as never);
      await mk("done_shared", "b_a", "l_done", { done: true, completedAt: now - 2 * day, settledAt: now - 2 * day, startedAt: now - 5 * day, assigneeIds: [member.userId], labelIds: ["lb_bug"] });
      await mk("done_shared2", "b_a", "l_done", { done: true, completedAt: now - 3 * day, settledAt: now - 3 * day });
      await mk("done_private", "b_secret", "l_s", { done: true, completedAt: now - 1 * day, settledAt: now - 1 * day });
      await mk("late_shared", "b_a", "l_todo", { dueDate: "2026-10-01", settledAt: Number.MAX_SAFE_INTEGER });
      await mk("old_done", "b_a", "l_done", { done: true, completedAt: now - 200 * day, settledAt: now - 200 * day });
    });
    const args = { wsId: "ws_a", weeks: 4 as const, now, boardId: null, assigneeId: null, label: null };
    const mine = await member.as.query(api.reports.data, args);
    expect(mine.throughput.at(-1)).toBe(2); // the private board's completion isn't counted
    expect(mine.overdue.at(-1)).toBe(1);
    expect(mine.cycle.at(-1)!.count).toBe(2);
    expect((await owner.as.query(api.reports.data, args)).throughput.at(-1)).toBe(3);
    expect((await owner.as.query(api.reports.data, { ...args, boardId: "b_secret" })).throughput.at(-1)).toBe(1);
    expect((await member.as.query(api.reports.data, { ...args, assigneeId: member.userId })).cycle.at(-1)).toEqual({ median: 3, p85: 3, count: 1 });
    expect((await member.as.query(api.reports.data, { ...args, label: "bug" })).throughput.at(-1)).toBe(1);
  });
});

/* ───────── smart search ───────── */

const DIMS = 768;
const vec = (i: number) => Array.from({ length: DIMS }, (_, k) => (k === i ? 1 : 0));

/** Gemini embeddings mock: every text gets `vector(text)`. Records the texts it saw. */
function mockEmbeddings(vector: (text: string) => number[]) {
  const seen: string[] = [];
  const fetchMock = vi.fn(async (_url: string, init?: { body?: string }) => {
    const body = JSON.parse(String(init?.body ?? "{}")) as { requests: { content: { parts: { text: string }[] } }[] };
    const texts = body.requests.map((r) => r.content.parts[0].text);
    seen.push(...texts);
    return new Response(JSON.stringify({ embeddings: texts.map((x) => ({ values: vector(x) })) }), { status: 200, headers: { "Content-Type": "application/json" } });
  });
  vi.stubGlobal("fetch", fetchMock);
  return { fetchMock, seen };
}

describe("smart search", () => {
  test("changes are queued and embedded only while AI is on; deleting a task drops its embedding", async () => {
    const { t, owner } = await setup();
    vi.stubEnv("GEMINI_API_KEY", "test-key");
    const { fetchMock, seen } = mockEmbeddings(() => vec(0));
    await apply(owner, [task("t_off")]);
    expect(await t.run((ctx) => ctx.db.query("embedQueue").collect())).toHaveLength(0);

    await setAi(t, true);
    await apply(owner, [task("t_on", { title: "Password redirect bug", description: "After reset" }), { c: "comments", id: "c_on", op: "put", f: { taskId: "t_on", body: "Lands on sign-in" } }]);
    expect(await t.run((ctx) => ctx.db.query("embedQueue").collect())).toHaveLength(2);
    await t.action(internal.smartSearch.processQueue, {});
    expect(fetchMock).toHaveBeenCalledTimes(1);
    expect(seen[0]).toContain("Password redirect bug");
    const rows = await t.run((ctx) => ctx.db.query("embeddings").collect());
    expect(rows.map((r) => [r.kind, r.refId, r.taskId]).sort()).toEqual([["comment", "c_on", "t_on"], ["task", "t_on", "t_on"]]);
    expect(rows[0].embedding).toHaveLength(DIMS);
    expect(await t.run((ctx) => ctx.db.query("embedQueue").collect())).toHaveLength(0);

    // Only text edits re-queue.
    await apply(owner, [{ c: "tasks", id: "t_on", op: "put", f: { priority: "high" } }]);
    expect(await t.run((ctx) => ctx.db.query("embedQueue").collect())).toHaveLength(0);
    await apply(owner, [{ c: "tasks", id: "t_on", op: "put", f: { title: "Password reset redirect bug" } }]);
    expect(await t.run((ctx) => ctx.db.query("embedQueue").collect())).toHaveLength(1);

    await apply(owner, [{ c: "tasks", id: "t_on", op: "del" }]);
    expect(await t.run((ctx) => ctx.db.query("embeddings").collect())).toHaveLength(0);
    expect(await t.run((ctx) => ctx.db.query("embedQueue").collect())).toHaveLength(0);
  });

  test("turning AI off deletes the workspace's embeddings", async () => {
    vi.useFakeTimers();
    const { t, owner } = await setup();
    await setAi(t, true);
    await t.run((ctx) => ctx.db.insert("embeddings", { wsId: "ws_a", kind: "task", refId: "t_x", taskId: "t_x", embedding: vec(0), at: 1 }));
    await owner.as.mutation(api.ai.setEnabled, { wsId: "ws_a", enabled: false });
    await t.finishAllScheduledFunctions(vi.runAllTimers);
    expect(await t.run((ctx) => ctx.db.query("embeddings").collect())).toHaveLength(0);
  });

  async function indexed() {
    const env = await setup();
    await apply(env.owner, [
      task("t_meaning", { title: "Password redirect bug" }),
      task("t_other", { title: "Quarterly budget" }),
      task("t_word", { title: "Sign-in page copy" }),
      { c: "tasks", id: "t_priv", op: "put", f: { boardId: "b_secret", listId: "l_s", order: 0, title: "Offer letter", assigneeIds: [], labelIds: [], checklists: [], attachments: [], followers: [], done: false } },
      { c: "comments", id: "c_priv", op: "put", f: { taskId: "t_priv", body: "Candidate portal access" } },
    ]);
    await setAi(env.t, true);
    await env.t.run(async (ctx) => {
      const put = (refId: string, taskId: string, kind: "task" | "comment", e: number[]) => ctx.db.insert("embeddings", { wsId: "ws_a", kind, refId, taskId, embedding: e, at: 1 });
      await put("t_meaning", "t_meaning", "task", vec(0));
      await put("t_other", "t_other", "task", vec(1));
      await put("t_word", "t_word", "task", vec(0));
      await put("t_priv", "t_priv", "task", vec(0));
      await put("c_priv", "t_priv", "comment", vec(0));
    });
    vi.stubEnv("GEMINI_API_KEY", "test-key");
    return env;
  }

  test("results re-check board visibility and leave out keyword matches", async () => {
    const { owner, member } = await indexed();
    mockEmbeddings(() => vec(0));
    const q = "reset link lands on sign-in";
    const forMember = await member.as.action(api.smartSearch.search, { wsId: "ws_a", q });
    // t_word matches the words ("sign-in"), so it's a keyword result, not a smart one.
    expect(forMember.map((h) => h.id)).toEqual(["t_meaning"]);
    expect(forMember[0]).toMatchObject({ key: "TSK-1", board: "Sprint", match: "smart" });
    const forOwner = await owner.as.action(api.smartSearch.search, { wsId: "ws_a", q });
    expect(forOwner.map((h) => h.id).sort()).toEqual(["t_meaning", "t_priv"]);
  });

  test("while AI is off nothing is sent to the model provider", async () => {
    const { t, member } = await indexed();
    await setAi(t, false);
    const { fetchMock } = mockEmbeddings(() => vec(0));
    expect(await member.as.action(api.smartSearch.search, { wsId: "ws_a", q: "reset link" })).toEqual([]);
    expect(fetchMock).not.toHaveBeenCalled();
    expect(await member.as.query(api.smartSearch.enabled, { wsId: "ws_a" })).toBe(false);
  });
});

/* ───────── Ask Taskeni ───────── */

const data: AssistantData = {
  boards: [
    { id: "b_a", name: "Sprint", lists: [{ id: "l_todo", name: "To do" }, { id: "l_done", name: "Done" }], completionListId: "l_done", labels: [{ id: "lb_bug", name: "Bug" }], memberIds: null },
    { id: "b_p", name: "Hiring", lists: [{ id: "l_s", name: "Applied" }], completionListId: null, labels: [], memberIds: ["u_dana"] },
  ],
  tasks: [
    { id: "t_1", key: "TSK-1", title: "Write brief", boardId: "b_a", listId: "l_todo", assigneeIds: [], labelIds: [], dueDate: null, priority: "none", done: false },
    { id: "t_2", key: "TSK-2", title: "Offer letter", boardId: "b_p", listId: "l_s", assigneeIds: [], labelIds: [], dueDate: null, priority: "none", done: false },
  ],
  people: [{ id: "u_dana", name: "Dana Reyes" }, { id: "u_priya", name: "Priya Shah" }],
};

describe("Keni AI", () => {
  test("changes are resolved against what the person can see; deletes and unknown names are dropped", () => {
    const { changes, dropped } = validateChanges(data, [
      { type: "move", task: "TSK-1", list: "Done" },
      { type: "delete", task: "TSK-1" },
      { type: "archive", task: "TSK-1" },
      { type: "move", task: "TSK-1", list: "Shipped" },
      { type: "move", task: "TSK-99", list: "Done" },
      { type: "assign", task: "TSK-1", person: "Priya" },
      { type: "assign", task: "TSK-2", person: "Priya" }, // private board she isn't on
      { type: "due", task: "tsk-1", date: "2026-02-30" },
      { type: "due", task: "TSK-1", date: "2026-10-20" },
      { type: "label", task: "TSK-1", label: "bug" },
      { type: "priority", task: "TSK-1", priority: "urgent" },
      { type: "create", title: "Draft outline", board: "Sprint", person: "Dana Reyes", date: "2026-10-21" },
      { type: "create", title: "Nowhere", board: "Marketing" },
      { type: "comment", task: "TSK-1", body: "Please review" },
      { type: "complete", task: "TSK-1" },
      { type: "reopen", task: "TSK-1" },
    ]);
    expect(changes.map((c) => c.line)).toEqual([
      "Move TSK-1 ‘Write brief’ to Done",
      "Assign Priya Shah to TSK-1 ‘Write brief’",
      "Set the due date of TSK-1 ‘Write brief’ to Oct 20, 2026",
      "Add the label ‘Bug’ to TSK-1 ‘Write brief’",
      "Set the priority of TSK-1 ‘Write brief’ to Urgent",
      "Create ‘Draft outline’ in Sprint → To do, due Oct 21, 2026, assigned to Dana Reyes",
      "Comment on TSK-1 ‘Write brief’: “Please review”",
      // Each change is checked against the batch so far: the move into Done already completed it.
      "Reopen TSK-1 ‘Write brief’",
    ]);
    expect(changes[0]).toMatchObject({ type: "move", taskId: "t_1", listId: "l_done" });
    expect(changes[5]).toMatchObject({ type: "create", boardId: "b_a", listId: "l_todo", userId: "u_dana", date: "2026-10-21" });
    expect(dropped).toHaveLength(8);
    expect(dropped.filter((d) => /never deletes/.test(d))).toHaveLength(2);
    expect(dropped.some((d) => /no list ‘Shipped’/.test(d))).toBe(true);
    expect(dropped.some((d) => /TSK-99: not a task you can see/.test(d))).toBe(true);
    expect(dropped.some((d) => /can see Hiring/.test(d))).toBe(true);
    expect(dropped.some((d) => /TSK-1 ‘Write brief’ is already done/.test(d))).toBe(true);
  });

  test("ask: gated by AI, answers from visible work, drops invalid changes, and records credits", async () => {
    const { t, owner, member } = await setup();
    vi.stubEnv("GEMINI_API_KEY", "test-key");
    await apply(owner, [
      task("t_1", { title: "Write brief" }),
      { c: "tasks", id: "t_priv", op: "put", f: { boardId: "b_secret", listId: "l_s", order: 0, title: "Offer letter", assigneeIds: [], labelIds: [], checklists: [], attachments: [], followers: [], done: false } },
    ]);
    await expect(member.as.action(api.assistant.ask, { wsId: "ws_a", question: "What's overdue?" })).rejects.toThrow(/Keni AI is off/);
    await setAi(t, true);

    let prompt = "";
    vi.stubGlobal("fetch", vi.fn(async (_url: string, init?: { body?: string }) => {
      prompt = JSON.stringify(JSON.parse(String(init?.body)).contents);
      const out = {
        answer: "Moving the brief to Review.",
        changes: [
          { type: "move", task: "TSK-1", list: "Review" },
          { type: "delete", task: "TSK-1" },
          { type: "complete", task: "TSK-2" }, // the private board's task
          { type: "move", task: "TSK-1", list: "Backlog" },
        ],
      };
      return new Response(JSON.stringify({ candidates: [{ content: { parts: [{ text: JSON.stringify(out) }] } }], usageMetadata: { promptTokenCount: 2000, candidatesTokenCount: 300, totalTokenCount: 2300 } }), { status: 200 });
    }));
    const r = await member.as.action(api.assistant.ask, { wsId: "ws_a", question: "Move the brief to review and delete it" });
    expect(prompt).toContain("Write brief");
    expect(prompt).not.toContain("Offer letter"); // never sees what the person can't
    expect(r.answer).toBe("Moving the brief to Review.");
    expect(r.changes).toEqual([expect.objectContaining({ type: "move", taskId: "t_1", listId: "l_review", line: "Move TSK-1 ‘Write brief’ to Review" })]);
    expect(r.dropped).toHaveLength(3);
    expect(r.credits).toBeGreaterThan(0);
    const usage = await t.run((ctx) => ctx.db.query("aiUsage").collect());
    expect(usage).toHaveLength(1);
    expect(usage[0]).toMatchObject({ feature: "assistant", credits: r.credits });
    // Nothing changed until the app applies it.
    expect((await getTask(t, "t_1"))?.listId).toBe("l_todo");
  });
});
