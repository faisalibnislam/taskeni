// @vitest-environment edge-runtime
/// <reference types="vite/client" />
import { convexTest } from "convex-test";
import { afterEach, beforeEach, describe, expect, test, vi } from "vitest";
import rateLimiterTest from "@convex-dev/rate-limiter/test";
import mcpTest from "@convex-dev/mcp/test";
import presenceTest from "@convex-dev/presence/test";
import { api, internal } from "./_generated/api";
import schema from "./schema";
import { mcp } from "./mcp";
import { sign } from "./webhooks";
import { keysIn } from "./github";
import { verifySvix, parseAddress } from "./inbound";
import { readPrefs } from "./lib/prefs";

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
    const userId = await ctx.db.insert("users", { name, email: name.toLowerCase() + "@taskeni.test" });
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

/** Owner + member in one workspace; a shared board (To do / Review / Done) and a private board only the owner is on. */
async function setup() {
  const t = makeT();
  const owner = await person(t, "Dana");
  const member = await person(t, "Priya");
  await apply(owner, [
    { c: "workspaces", id: "ws_a", op: "put", f: { name: "Team", timezone: "UTC" } },
    {
      c: "boards", id: "b_a", op: "put",
      f: { wsId: "ws_a", name: "Sprint", visibility: "workspace", memberIds: [owner.userId], labels: [{ id: "lb_bug", name: "Bug", tone: "danger" }], listOrder: ["l_todo", "l_review", "l_done"], completionListId: "l_done" },
    },
    { c: "lists", id: "l_todo", op: "put", f: { boardId: "b_a", name: "To do", order: 0 } },
    { c: "lists", id: "l_review", op: "put", f: { boardId: "b_a", name: "Review", order: 1 } },
    { c: "lists", id: "l_done", op: "put", f: { boardId: "b_a", name: "Done", order: 2 } },
    { c: "boards", id: "b_secret", op: "put", f: { wsId: "ws_a", name: "Hiring", visibility: "private", memberIds: [owner.userId], labels: [], listOrder: ["l_s"] } },
    { c: "lists", id: "l_s", op: "put", f: { boardId: "b_secret", name: "Applied", order: 0 } },
  ]);
  await t.run((ctx) => ctx.db.insert("members", { wsId: "ws_a", userId: member.userId, role: "member", joinedAt: Date.now() }));
  return { t, owner, member };
}

const getTask = (t: T, cid: string) => t.run((ctx) => ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", cid)).unique());

/** The hourly sweep and the per-board jobs it schedules, run to the end. */
async function sweep(t: T) {
  vi.useFakeTimers();
  try {
    await t.mutation(internal.automations.dueSweep, {});
    await t.finishAllScheduledFunctions(vi.runAllTimers);
  } finally {
    vi.useRealTimers();
  }
}

describe("trash", () => {
  test("deleting a task moves it to Trash; comments and history stay until purge", async () => {
    const { t, owner } = await setup();
    await apply(owner, [task("t_1"), { c: "comments", id: "c_1", op: "put", f: { taskId: "t_1", body: "Hi" } }]);
    await apply(owner, [{ c: "tasks", id: "t_1", op: "del" }]);
    expect((await getTask(t, "t_1"))?.deletedAt).toBeGreaterThan(0);
    expect(await owner.as.query(api.app.workspaceTasks, { wsId: "ws_a" })).toHaveLength(0);
    expect(await owner.as.query(api.platform.trash, { wsId: "ws_a" })).toHaveLength(1);
    expect(await t.run((ctx) => ctx.db.query("comments").collect())).toHaveLength(1);
  });

  test("restoring brings the task back; re-creating it (Undo) does too", async () => {
    const { t, owner } = await setup();
    await apply(owner, [task("t_1")]);
    await apply(owner, [{ c: "tasks", id: "t_1", op: "del" }]);
    await owner.as.mutation(api.platform.restore, { taskId: "t_1" });
    expect((await getTask(t, "t_1"))?.deletedAt).toBeNull();
    await apply(owner, [{ c: "tasks", id: "t_1", op: "del" }]);
    await apply(owner, [task("t_1")]);
    expect((await getTask(t, "t_1"))?.deletedAt).toBeNull();
    expect((await getTask(t, "t_1"))?.key).toBe("TSK-1");
  });

  test("purge removes tasks trashed more than 30 days ago with their comments", async () => {
    const { t, owner } = await setup();
    await apply(owner, [task("t_old"), task("t_new"), { c: "comments", id: "c_1", op: "put", f: { taskId: "t_old", body: "x" } }]);
    await apply(owner, [{ c: "tasks", id: "t_old", op: "del" }, { c: "tasks", id: "t_new", op: "del" }]);
    await t.run(async (ctx) => {
      const old = await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", "t_old")).unique();
      await ctx.db.patch(old!._id, { deletedAt: Date.now() - 31 * 86400e3 });
    });
    await t.mutation(internal.platform.purge, {});
    expect(await getTask(t, "t_old")).toBeNull();
    expect(await getTask(t, "t_new")).not.toBeNull();
    expect(await t.run((ctx) => ctx.db.query("comments").collect())).toHaveLength(0);
  });
});

describe("automations", () => {
  async function proSetup() {
    const env = await setup();
    await env.t.run(async (ctx) => {
      const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", "ws_a")).unique();
      await ctx.db.patch(ws!._id, { plan: "pro" });
    });
    return env;
  }

  test("Free workspaces can't save rules, and rules saved earlier don't run there", async () => {
    const { t, owner } = await setup();
    await expect(rule(owner, { type: "moved_to_list", listId: "l_review" }, [{ type: "set_priority", priority: "high" }])).rejects.toThrow(/Pro plan/);
    await t.run((ctx) => ctx.db.insert("automations", {
      cid: "r_old", wsId: "ws_a", boardId: "b_a", name: "Old", enabled: true, createdBy: owner.userId, createdAt: Date.now(),
      trigger: { type: "moved_to_list", listId: "l_review" }, actions: [{ type: "set_priority", priority: "high" }],
    } as never));
    await apply(owner, [task("t_1"), { c: "tasks", id: "t_1", op: "put", f: { listId: "l_review" } }]);
    expect((await getTask(t, "t_1"))?.priority).not.toBe("high");
  });

  async function rule(who: Person, trigger: unknown, actions: unknown[], name = "Rule") {
    return await who.as.mutation(api.automations.save, { boardId: "b_a", name, enabled: true, trigger, actions });
  }

  test("moving to a list fires once, applies every action, and logs it", async () => {
    const { t, owner, member } = await proSetup();
    await rule(owner, { type: "moved_to_list", listId: "l_review" }, [
      { type: "assign", userId: member.userId }, { type: "set_priority", priority: "high" }, { type: "set_due", days: 2 },
    ], "Review handoff");
    await apply(owner, [task("t_1")]);
    await apply(owner, [{ c: "tasks", id: "t_1", op: "put", f: { listId: "l_review" } }]);
    const t1 = await getTask(t, "t_1");
    expect(t1?.assigneeIds).toEqual([member.userId]);
    expect(t1?.priority).toBe("high");
    expect(t1?.dueDate).toMatch(/^\d{4}-\d{2}-\d{2}$/);
    const logs = await t.run((ctx) => ctx.db.query("activity").collect());
    expect(logs.filter((a) => a.text.startsWith("Automation “Review handoff”"))).toHaveLength(1);
    const notes = await t.run((ctx) => ctx.db.query("notifications").collect());
    expect(notes.some((n) => n.userId === member.userId && n.kind === "assigned")).toBe(true);
    // An unrelated edit doesn't fire it again.
    await apply(owner, [{ c: "tasks", id: "t_1", op: "put", f: { title: "Renamed" } }]);
    const rows = await owner.as.query(api.automations.list, { boardId: "b_a" });
    expect(rows[0].runs).toBe(1);
  });

  test("rules can't trigger rules (no loops)", async () => {
    const { t, owner } = await proSetup();
    await rule(owner, { type: "moved_to_list", listId: "l_review" }, [{ type: "move_to_list", listId: "l_todo" }], "A");
    await rule(owner, { type: "moved_to_list", listId: "l_todo" }, [{ type: "move_to_list", listId: "l_review" }], "B");
    await apply(owner, [task("t_1")]);
    await apply(owner, [{ c: "tasks", id: "t_1", op: "put", f: { listId: "l_review" } }]);
    expect((await getTask(t, "t_1"))?.listId).toBe("l_todo");
    const rows = await owner.as.query(api.automations.list, { boardId: "b_a" });
    expect(rows.find((r) => r.name === "B")?.runs ?? 0).toBe(0);
  });

  test("disabled rules don't run; failing rules never block the change", async () => {
    const { t, owner } = await proSetup();
    const { id } = await rule(owner, { type: "created_in_list", listId: "l_todo" }, [{ type: "add_label", labelId: "lb_bug" }]);
    await owner.as.mutation(api.automations.setEnabled, { id, enabled: false });
    await apply(owner, [task("t_1")]);
    expect((await getTask(t, "t_1"))?.labelIds).toEqual([]);
    await owner.as.mutation(api.automations.setEnabled, { id, enabled: true });
    // Break the rule: its list disappears.
    await rule(owner, { type: "label_added", labelId: "lb_bug" }, [{ type: "move_to_list", listId: "l_review" }], "Broken");
    await t.run(async (ctx) => {
      const l = await ctx.db.query("lists").withIndex("by_cid", (q) => q.eq("cid", "l_review")).unique();
      await ctx.db.delete(l!._id);
    });
    await apply(owner, [task("t_2")]);
    expect((await getTask(t, "t_2"))?.labelIds).toEqual(["lb_bug"]); // the first rule still ran
    await apply(owner, [task("t_3", { listId: "l_done" })]);
    await apply(owner, [{ c: "tasks", id: "t_3", op: "put", f: { labelIds: ["lb_bug"], title: "Labelled by hand" } }]);
    expect((await getTask(t, "t_3"))?.title).toBe("Labelled by hand"); // the person's change saved
    const broken = (await owner.as.query(api.automations.list, { boardId: "b_a" })).find((r) => r.name === "Broken");
    expect(broken?.lastError).toMatch(/list/i);
  });

  test("due date passed fires once per due date", async () => {
    const { t, owner } = await proSetup();
    await rule(owner, { type: "due_passed" }, [{ type: "set_priority", priority: "urgent" }]);
    await apply(owner, [task("t_1", { dueDate: "2020-01-01" })]);
    await sweep(t);
    await apply(owner, [{ c: "tasks", id: "t_1", op: "put", f: { priority: "low" } }]);
    await sweep(t);
    expect((await getTask(t, "t_1"))?.priority).toBe("low");
  });

  test("time in each column: the service owns listEnteredAt and listTime", async () => {
    const { t, owner } = await setup();
    await apply(owner, [task("t_1", { listEnteredAt: 1, listTime: { l_x: 5 } })]); // clients can't write them
    const made = await getTask(t, "t_1");
    expect(made?.listEnteredAt).toBeGreaterThan(1000);
    expect(made?.listTime).toEqual({});
    await t.run(async (ctx) => { await ctx.db.patch(made!._id, { listEnteredAt: Date.now() - 2 * 86400e3 }); });
    await apply(owner, [{ c: "tasks", id: "t_1", op: "put", f: { listId: "l_review" } }]);
    const moved = await getTask(t, "t_1");
    expect(moved?.listTime?.l_todo).toBeGreaterThanOrEqual(2 * 86400e3);
    expect(moved!.listEnteredAt!).toBeGreaterThan(Date.now() - 60e3);
    // Editing without moving keeps the stay.
    await apply(owner, [{ c: "tasks", id: "t_1", op: "put", f: { title: "Renamed" } }]);
    expect((await getTask(t, "t_1"))?.listEnteredAt).toBe(moved?.listEnteredAt);
    // The list threshold is whole days 1–365, or off.
    await apply(owner, [{ c: "lists", id: "l_review", op: "put", f: { staleDays: 4.4 } }]);
    const list = () => t.run((ctx) => ctx.db.query("lists").withIndex("by_cid", (q) => q.eq("cid", "l_review")).unique());
    expect((await list())?.staleDays).toBe(4);
    await apply(owner, [{ c: "lists", id: "l_review", op: "put", f: { staleDays: "nope" } }]);
    expect((await list())?.staleDays).toBeNull();
  });

  test("snooze: validated, the snoozer recorded, and the wake-up clears it and tells people", async () => {
    const { t, owner, member } = await setup();
    const iso = (days: number) => new Date(Date.now() + days * 86400e3).toISOString().slice(0, 10);
    await apply(owner, [task("t_1", { assigneeIds: [member.userId] })]);
    await expect(apply(owner, [{ c: "tasks", id: "t_1", op: "put", f: { snoozedUntil: "soon" } }])).rejects.toThrow(/Pick a date/);
    await apply(owner, [{ c: "tasks", id: "t_1", op: "put", f: { snoozedUntil: iso(30), snoozedBy: member.userId } }]);
    const snoozed = await getTask(t, "t_1");
    expect(snoozed?.snoozedUntil).toBe(iso(30));
    expect(snoozed?.snoozedBy).toBe(owner.userId); // set by the server, not the client
    // A wake-up for an older date does nothing.
    await t.mutation(internal.jobs.wakeSnoozed, { taskCid: "t_1", tag: iso(29) });
    expect((await getTask(t, "t_1"))?.snoozedUntil).toBe(iso(30));
    await t.mutation(internal.jobs.wakeSnoozed, { taskCid: "t_1", tag: iso(30) });
    const woke = await getTask(t, "t_1");
    expect(woke?.snoozedUntil).toBeNull();
    expect(woke?.snoozedBy).toBeNull();
    const notes = await t.run((ctx) => ctx.db.query("notifications").collect());
    const snooze = notes.filter((n) => n.kind === "snooze" && n.taskId === "t_1");
    expect(snooze.map((n) => n.userId).sort()).toEqual([owner.userId, member.userId].sort());
    // Unsnoozing clears who snoozed it.
    await apply(owner, [{ c: "tasks", id: "t_1", op: "put", f: { snoozedUntil: iso(40) } }]);
    await apply(member, [{ c: "tasks", id: "t_1", op: "put", f: { snoozedUntil: null } }]);
    expect((await getTask(t, "t_1"))?.snoozedBy).toBeNull();
  });

  test("idle in a column fires once per stay", async () => {
    const { t, owner } = await proSetup();
    await expect(rule(owner, { type: "idle_in_list", listId: "l_review", days: 0 }, [{ type: "set_priority", priority: "urgent" }])).rejects.toThrow(/1–365/);
    await rule(owner, { type: "idle_in_list", listId: "l_review", days: 3 }, [{ type: "set_priority", priority: "urgent" }]);
    await apply(owner, [task("t_1", { listId: "l_review" }), task("t_2", { listId: "l_todo" })]);
    const backdate = (cid: string, days: number) => t.run(async (ctx) => {
      const row = await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", cid)).unique();
      await ctx.db.patch(row!._id, { listEnteredAt: Date.now() - days * 86400e3 });
    });
    await backdate("t_1", 2);
    await sweep(t);
    expect((await getTask(t, "t_1"))?.priority).not.toBe("urgent"); // not idle long enough yet
    await backdate("t_1", 4);
    await backdate("t_2", 10); // idle, but in another list
    await sweep(t);
    expect((await getTask(t, "t_1"))?.priority).toBe("urgent");
    expect((await getTask(t, "t_2"))?.priority).not.toBe("urgent");
    // Same stay: it doesn't fire again.
    await apply(owner, [{ c: "tasks", id: "t_1", op: "put", f: { priority: "low" } }]);
    await sweep(t);
    expect((await getTask(t, "t_1"))?.priority).toBe("low");
    // A new stay in the list can fire again.
    await apply(owner, [{ c: "tasks", id: "t_1", op: "put", f: { listId: "l_todo" } }]);
    await apply(owner, [{ c: "tasks", id: "t_1", op: "put", f: { listId: "l_review" } }]);
    await backdate("t_1", 5);
    await sweep(t);
    expect((await getTask(t, "t_1"))?.priority).toBe("urgent");
  });

  test("a board with many idle tasks is swept a page at a time, each task once", async () => {
    const { t, owner } = await proSetup();
    await rule(owner, { type: "idle_in_list", listId: "l_review", days: 3 }, [{ type: "move_to_list", listId: "l_done" }]);
    const n = 250; // more than two sweep pages
    const ids = Array.from({ length: n }, (_, i) => "t_" + i);
    for (let i = 0; i < n; i += 50) await apply(owner, ids.slice(i, i + 50).map((id, j) => task(id, { listId: "l_review", order: i + j })));
    await t.run(async (ctx) => {
      for (const r of await ctx.db.query("tasks").collect()) await ctx.db.patch(r._id, { listEnteredAt: Date.now() - 5 * 86400e3 });
    });
    await sweep(t);
    const rows = await t.run((ctx) => ctx.db.query("tasks").collect());
    expect(rows.filter((r) => r.listId === "l_done")).toHaveLength(n);
    // Each went to the end of Done, one after another.
    expect(new Set(rows.map((r) => r.order)).size).toBe(n);
    const runs = (await owner.as.query(api.automations.list, { boardId: "b_a" }))[0].runs;
    expect(runs).toBe(n);
    // Nothing fires twice for the same stay.
    await sweep(t);
    expect((await owner.as.query(api.automations.list, { boardId: "b_a" }))[0].runs).toBe(n);
  }, 60000);

  test("guests can't create rules", async () => {
    const { t } = await proSetup();
    const guest = await person(t, "Gus");
    await t.run((ctx) => ctx.db.insert("members", { wsId: "ws_a", userId: guest.userId, role: "guest", joinedAt: Date.now() }));
    await t.run(async (ctx) => {
      const b = await ctx.db.query("boards").withIndex("by_cid", (q) => q.eq("cid", "b_a")).unique();
      await ctx.db.patch(b!._id, { memberIds: [...b!.memberIds, guest.userId] });
    });
    await expect(guest.as.mutation(api.automations.save, { boardId: "b_a", name: "x", enabled: true, trigger: { type: "completed" }, actions: [{ type: "mark_done" }] })).rejects.toThrow(/guests/i);
  });
});

describe("agent tools (MCP and REST share these)", () => {
  test("a member never sees private-board tasks, by search, key, or listing", async () => {
    const { t, owner, member } = await setup();
    await apply(owner, [
      task("t_pub", { title: "Launch email", assigneeIds: [member.userId] }),
      { c: "tasks", id: "t_priv", op: "put", f: { boardId: "b_secret", listId: "l_s", order: 0, title: "Launch candidate offer", assigneeIds: [member.userId], followers: [] } },
    ]);
    const mine = await t.query(internal.agent.listMyTasks, { userId: member.userId, now: Date.now() });
    expect(mine.tasks.map((x) => x.id)).toEqual(["t_pub"]);
    const found = await t.query(internal.agent.search, { userId: member.userId, query: "launch" });
    expect(found.results.map((x) => x.id)).toEqual(["t_pub"]);
    await expect(t.query(internal.agent.getTask, { userId: member.userId, task: "TSK-2" })).rejects.toThrow(/No task/);
    const boards = await t.query(internal.agent.listBoards, { userId: member.userId });
    expect(boards.boards.map((b) => b.name)).toEqual(["Sprint"]);
    await expect(t.mutation(internal.agent.createTask, { userId: member.userId, source: "mcp", board: "Hiring", title: "x" })).rejects.toThrow(/No board/);
  });

  test("create, comment with mention, move to the completion list", async () => {
    const { t, owner, member } = await setup();
    const created = await t.mutation(internal.agent.createTask, { userId: member.userId, source: "mcp", board: "sprint", title: "Fix redirect", assignees: ["Dana"], priority: "high", labels: ["bug"], due_date: "2026-10-20" });
    expect(created).toMatchObject({ key: "TSK-1", list: "To do", assignees: ["Dana"], priority: "high", labels: ["Bug"], due_date: "2026-10-20" });
    expect((await getTask(t, created.id))?.createdBy).toBe(member.userId);
    await t.mutation(internal.agent.addComment, { userId: member.userId, source: "mcp", task: "TSK-1", body: "@Dana can you look?" });
    const notes = await t.run((ctx) => ctx.db.query("notifications").collect());
    expect(notes.some((n) => n.userId === owner.userId && n.kind === "mention")).toBe(true);
    const done = await t.mutation(internal.agent.completeTask, { userId: member.userId, source: "mcp", task: "TSK-1", done: true });
    expect(done).toMatchObject({ done: true, list: "Done" });
  });

  test("a create retried with the same client key returns the first task instead of a second one", async () => {
    const { t, owner, member } = await setup();
    const args = { userId: member.userId, source: "api", board: "Sprint", title: "Call vendor", clientKey: "9F1C-key" };
    const first = await t.mutation(internal.agent.createTask, args);
    const again = await t.mutation(internal.agent.createTask, { ...args, title: "Call vendor (strict retry)" });
    expect(again.id).toBe(first.id);
    const other = await t.mutation(internal.agent.createTask, { ...args, clientKey: "another-key" });
    expect(other.id).not.toBe(first.id);
    // Keys belong to one person: the same key from someone else is a new task.
    const theirs = await t.mutation(internal.agent.createTask, { ...args, userId: owner.userId });
    expect(theirs.id).not.toBe(first.id);
    const all = await t.run((ctx) => ctx.db.query("tasks").collect());
    expect(all.filter((x) => x.title.startsWith("Call vendor"))).toHaveLength(3);
    // Once the task is deleted, a late retry is refused rather than recreating it.
    await t.run(async (ctx) => {
      const row = (await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", first.id)).unique())!;
      await ctx.db.patch(row._id, { deletedAt: Date.now() });
    });
    await expect(t.mutation(internal.agent.createTask, args)).rejects.toThrow(/already created/);
    await expect(t.mutation(internal.agent.createTask, { ...args, clientKey: "bad key!" })).rejects.toThrow(/client_key/);
    // Old keys are pruned after a week.
    await t.run(async (ctx) => {
      for (const k of await ctx.db.query("createKeys").collect()) await ctx.db.patch(k._id, { at: Date.now() - 8 * 86400e3 });
    });
    await t.mutation(internal.agent.pruneCreateKeys, {});
    expect(await t.run((ctx) => ctx.db.query("createKeys").collect())).toHaveLength(0);
  });

  test("the injected-instruction task can't delete anything (no destructive tools)", () => {
    const names = Object.keys((mcp as unknown as { options: { tools: Record<string, unknown> } }).options.tools);
    expect(names.sort()).toEqual(["add_comment", "complete_task", "create_task", "get_board_summary", "get_task", "list_boards", "list_my_tasks", "move_task", "search_tasks", "update_task"]);
    expect(names.some((n) => /delete|archive|remove/.test(n))).toBe(false);
    expect(mcp.lint()).toEqual([]);
  });

  test("server search finds a phrase that only appears in a comment, with a snippet", async () => {
    const { owner } = await setup();
    await apply(owner, [task("t_1", { title: "Homepage" }), { c: "comments", id: "c_1", op: "put", f: { taskId: "t_1", body: "The reset link lands on sign-in instead of the form" } }]);
    const hits = await owner.as.query(api.platform.search, { wsId: "ws_a", q: "reset link" });
    expect(hits[0]).toMatchObject({ id: "t_1", match: "comment" });
    expect(hits[0].snippet).toContain("reset link");
  });
});

describe("REST API", () => {
  test("tokens authenticate, respect scope, and stop working when revoked", async () => {
    const { t, member } = await setup();
    const { token } = await member.as.mutation(api.rest.createToken, { wsId: "ws_a", name: "Zapier", scope: "read" });
    const auth = { Authorization: `Bearer ${token}` };
    const me = await t.fetch("/api/v1/me", { headers: auth });
    expect(me.status).toBe(200);
    expect((await me.json()).workspace.name).toBe("Team");
    const post = await t.fetch("/api/v1/tasks", { method: "POST", headers: { ...auth, "Content-Type": "application/json" }, body: JSON.stringify({ board: "Sprint", title: "x" }) });
    expect(post.status).toBe(403);
    expect((await t.fetch("/api/v1/me")).status).toBe(401);
    const [row] = await member.as.query(api.rest.listTokens, {});
    expect(row.prefix).toBe(token.slice(0, 9));
    expect(JSON.stringify(row)).not.toContain(token);
    await member.as.mutation(api.rest.revokeToken, { id: row.id });
    expect((await t.fetch("/api/v1/me", { headers: auth })).status).toBe(401);
  });

  test("write tokens create tasks; private boards stay hidden", async () => {
    const { t, member } = await setup();
    const { token } = await member.as.mutation(api.rest.createToken, { wsId: "ws_a", name: "CLI", scope: "write" });
    const headers = { Authorization: `Bearer ${token}`, "Content-Type": "application/json" };
    const res = await t.fetch("/api/v1/tasks", { method: "POST", headers, body: JSON.stringify({ board: "Sprint", title: "From the API" }) });
    expect(res.status).toBe(201);
    expect((await res.json()).key).toBe("TSK-1");
    const hidden = await t.fetch("/api/v1/tasks", { method: "POST", headers, body: JSON.stringify({ board: "Hiring", title: "x" }) });
    expect(hidden.status).toBe(404);
  });
});

describe("webhooks, GitHub, inbound email", () => {
  test("webhook signatures are HMAC-SHA256 over t.body", async () => {
    const sig = await sign("whsec_test", 1700000000, '{"a":1}');
    expect(sig).toMatch(/^[0-9a-f]{64}$/);
    expect(await sign("whsec_test", 1700000000, '{"a":1}')).toBe(sig);
    expect(await sign("whsec_other", 1700000000, '{"a":1}')).not.toBe(sig);
  });

  test("subscribed events queue one delivery each", async () => {
    const { t, owner } = await setup();
    await owner.as.mutation(api.webhooks.create, { wsId: "ws_a", url: "https://example.com/hook", events: ["task.created", "task.completed"] });
    await apply(owner, [task("t_1")]);
    await apply(owner, [{ c: "tasks", id: "t_1", op: "put", f: { done: true, listId: "l_done" } }]);
    const rows = await t.run((ctx) => ctx.db.query("webhookDeliveries").collect());
    expect(rows.map((r) => r.event).sort()).toEqual(["task.completed", "task.created"]);
    expect(JSON.parse(rows[0].payload).data.task.key).toBe("TSK-1");
    await expect(owner.as.mutation(api.webhooks.create, { wsId: "ws_a", url: "http://example.com", events: ["task.created"] })).rejects.toThrow(/https/);
  });

  test("task keys in PR titles, branches, and bodies", () => {
    expect(keysIn("TSK-42 fix redirect", "feature/tsk-7-login", "Closes TSK-42")).toEqual(["TSK-42", "TSK-7"]);
    expect(keysIn("no keys here")).toEqual([]);
  });

  test("merging a linked PR completes the task when the rule is on", async () => {
    const { t, owner } = await setup();
    await owner.as.mutation(api.github.connect, { wsId: "ws_a" });
    await apply(owner, [task("t_1")]);
    const pr = { repo: "acme/web", number: 12, title: "TSK-1 fix redirect", url: "https://github.com/acme/web/pull/12", state: "merged", at: Date.now(), author: "dana" };
    const res = await t.mutation(internal.github.applyPullRequest, { wsId: "ws_a", keys: ["TSK-1", "TSK-99"], pr, merged: true });
    expect(res.linked).toEqual(["TSK-1"]);
    const t1 = await getTask(t, "t_1");
    expect(t1).toMatchObject({ done: true, listId: "l_done" });
    expect((t1?.prs as { number: number }[])[0].number).toBe(12);
  });

  test("Resend (Svix) signatures verify, and tampering fails", async () => {
    const secret = "whsec_" + btoa("0123456789abcdef0123456789abcdef");
    const body = '{"type":"email.received"}';
    const ts = String(Math.floor(Date.now() / 1000));
    const key = await crypto.subtle.importKey("raw", new TextEncoder().encode("0123456789abcdef0123456789abcdef"), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
    const mac = new Uint8Array(await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(`msg_1.${ts}.${body}`)));
    const headers = new Headers({ "svix-id": "msg_1", "svix-timestamp": ts, "svix-signature": "v1," + btoa(String.fromCharCode(...mac)) });
    expect(await verifySvix(secret, headers, body)).toBe(true);
    expect(await verifySvix(secret, headers, body + " ")).toBe(false);
    expect(parseAddress("Dana <DANA@taskeni.test>")).toBe("dana@taskeni.test");
  });

  test("email to a board creates a task only for authenticated members who can see it", async () => {
    const { t, owner, member } = await setup();
    await owner.as.mutation(api.inbound.setAddress, { boardId: "b_secret", enabled: true });
    const token = (await t.run((ctx) => ctx.db.query("boards").withIndex("by_cid", (q) => q.eq("cid", "b_secret")).unique()))!.inboundToken!;
    const spoofed = await t.mutation(internal.inbound.createFromEmail, { token, from: "dana@taskeni.test", subject: "x", text: "", authPassed: false });
    expect(spoofed).toEqual({ error: "sender not authenticated" });
    const outsider = await t.mutation(internal.inbound.createFromEmail, { token, from: "priya@taskeni.test", subject: "x", text: "", authPassed: true });
    expect(outsider).toEqual({ error: "sender can't see this board" });
    void member;
    const ok = await t.mutation(internal.inbound.createFromEmail, { token, from: "dana@taskeni.test", subject: "Fwd: Contract for Ana", text: "See attached", authPassed: true });
    expect(ok).toMatchObject({ key: "TSK-1", title: "Contract for Ana", boardName: "Hiring" });
  });
});

describe("forms and calendar feed", () => {
  beforeEach(() => vi.useFakeTimers({ toFake: ["Date"] }));
  afterEach(() => vi.useRealTimers());

  test("a form submission creates a task with the requester's email; bots create nothing", async () => {
    const { t, owner } = await setup();
    const { token } = await owner.as.mutation(api.forms.save, { boardId: "b_a", enabled: true, title: "Design request", intro: "", listId: "l_todo", fieldIds: [] });
    const pub = await t.query(api.forms.publicForm, { token });
    expect(pub?.title).toBe("Design request");
    await t.mutation(api.forms.submit, { token, email: "client@example.com", title: "Bot", details: "", website: "http://spam", elapsedMs: 9000 });
    await t.mutation(api.forms.submit, { token, email: "client@example.com", title: "Too fast", details: "", elapsedMs: 300 });
    expect(await t.run((ctx) => ctx.db.query("tasks").collect())).toHaveLength(0);
    const res = await t.mutation(api.forms.submit, { token, email: "Client@Example.com", title: "New banner", details: "For the fall sale", elapsedMs: 9000 });
    expect(res).toMatchObject({ ok: true, key: "TSK-1" });
    const [row] = await t.run((ctx) => ctx.db.query("tasks").collect());
    expect(Object.values(row.custom as object)).toContain("client@example.com");
    const board = await t.run((ctx) => ctx.db.query("boards").withIndex("by_cid", (q) => q.eq("cid", "b_a")).unique());
    expect((board!.fields as { name: string }[]).map((f) => f.name)).toContain("Requester email");
    await owner.as.mutation(api.forms.save, { boardId: "b_a", enabled: false, title: "Design request", intro: "", listId: "l_todo", fieldIds: [] });
    expect(await t.query(api.forms.publicForm, { token })).toBeNull();
  });

  test("calendar feed lists my due tasks and 404s once revoked", async () => {
    const { t, owner } = await setup();
    // The feed drops old tasks, so the dates follow today.
    const inDays = (n: number) => new Date(Date.now() + n * 86400e3).toISOString().slice(0, 10);
    await apply(owner, [task("t_1", { title: "Ship it", dueDate: inDays(1), dueTime: "15:00", assigneeIds: [owner.userId] }), task("t_2", { dueDate: inDays(2) })]);
    const { url } = await owner.as.mutation(api.platform.createIcalFeed, {});
    const path = new URL(url, "https://x.test").pathname;
    const res = await t.fetch(path);
    expect(res.status).toBe(200);
    const ics = await res.text();
    expect(ics).toContain("SUMMARY:TSK-1 Ship it");
    expect(ics).not.toContain("TSK-2");
    await owner.as.mutation(api.platform.revokeIcalFeed, {});
    expect((await t.fetch(path)).status).toBe(404);
  });
});

describe("email", () => {
  test("a failed invitation email marks it and notifies the sender", async () => {
    const { t, owner } = await setup();
    await apply(owner, [{ c: "invitations", id: "inv_1", op: "put", f: { wsId: "ws_a", email: "new@example.com", role: "member" } }]);
    expect((await t.run((ctx) => ctx.db.query("invitations").collect()))[0].emailStatus).toBe("queued");
    await t.mutation(internal.emails.markInvite, { invitationCid: "inv_1", ok: false, error: "The address bounced." });
    const inv = (await t.run((ctx) => ctx.db.query("invitations").collect()))[0];
    expect(inv).toMatchObject({ emailStatus: "failed", emailError: "The address bounced." });
    const notes = await t.run((ctx) => ctx.db.query("notifications").collect());
    expect(notes.find((n) => n.userId === owner.userId && n.kind === "system")?.text).toContain("new@example.com");
  });

  test("verification links confirm once and expire", async () => {
    const { t, owner } = await setup();
    const token = "tok_" + "x".repeat(30);
    await t.run(async (ctx) => {
      const { sha256Hex } = await import("./lib/random");
      await ctx.db.insert("userSecrets", { userId: owner.userId, verifyTokenHash: await sha256Hex(token), verifyExpiresAt: Date.now() + 1000 });
    });
    await t.mutation(api.emails.confirmEmail, { token });
    expect((await t.run((ctx) => ctx.db.get(owner.userId)))?.emailVerificationTime).toBeGreaterThan(0);
    await expect(t.mutation(api.emails.confirmEmail, { token })).rejects.toThrow(/expired/);
  });

  test("the digest lists my overdue and due-today work and nothing from private boards I can't see", async () => {
    const { t, owner, member } = await setup();
    await apply(owner, [
      task("t_over", { title: "Overdue thing", dueDate: "2020-01-01", assigneeIds: [member.userId] }),
      task("t_none", { title: "No date", assigneeIds: [member.userId] }),
      { c: "tasks", id: "t_priv", op: "put", f: { boardId: "b_secret", listId: "l_s", order: 0, title: "Secret", dueDate: "2020-01-01", assigneeIds: [member.userId], followers: [] } },
    ]);
    const content = await t.run(async (ctx) => {
      const { buildDigest } = await import("./emails");
      const user = (await ctx.db.get(member.userId))!;
      return await buildDigest(ctx, user, Date.now(), "UTC");
    });
    expect(content?.overdue.map((x) => x.title)).toEqual(["Overdue thing"]);
    expect(JSON.stringify(content)).not.toContain("Secret");
  });

  test("the daily digest keeps one secrets row per person", async () => {
    const { t, owner, member } = await setup();
    await t.run((ctx) => ctx.db.patch(member.userId, { timezone: "UTC" }));
    await apply(owner, [task("t_over", { title: "Overdue thing", dueDate: "2020-01-01", assigneeIds: [member.userId] })]);
    const eight = Date.UTC(2026, 9, 15, 8, 5);
    await t.mutation(internal.emails.planDigests, { now: eight });
    const rows = await t.run((ctx) => ctx.db.query("userSecrets").withIndex("by_user", (q) => q.eq("userId", member.userId)).collect());
    expect(rows).toHaveLength(1);
    expect(rows[0].lastDigestDate).toBeTruthy();
  });

  test("the live task query skips long-finished work but keeps rows from before settledAt", async () => {
    const { t, owner } = await setup();
    const longAgo = Date.now() - 200 * 86400e3;
    await apply(owner, [task("t_open"), task("t_old", { done: true, completedAt: longAgo }), task("t_legacy")]);
    await t.run(async (ctx) => {
      const legacy = await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", "t_legacy")).unique();
      await ctx.db.patch(legacy!._id, { settledAt: undefined });
    });
    const cutoff = Date.now() - 60 * 86400e3;
    const hot = await owner.as.query(api.app.workspaceTasks, { wsId: "ws_a", cutoff });
    expect(hot!.map((x) => x.id).sort()).toEqual(["t_legacy", "t_open"]);
    expect(await owner.as.query(api.app.coldCounts, { wsId: "ws_a", cutoff })).toEqual({ b_a: 1 });
    // Reopening moves it back to the hot range.
    await apply(owner, [{ c: "tasks", id: "t_old", op: "put", f: { done: false, completedAt: null } }]);
    expect((await owner.as.query(api.app.workspaceTasks, { wsId: "ws_a", cutoff }))!.map((x) => x.id).sort()).toEqual(["t_legacy", "t_old", "t_open"]);
  });

  test("one-click unsubscribe turns email off", async () => {
    const { t, member } = await setup();
    await t.run((ctx) => ctx.db.insert("userSecrets", { userId: member.userId, unsubToken: "unsub_abc" }));
    expect(await t.mutation(api.emails.unsubscribe, { token: "unsub_abc" })).toBe(true);
    expect(((await t.run((ctx) => readPrefs(ctx, member.userId))) as { email?: string }).email).toBe("off");
    expect(await t.mutation(api.emails.unsubscribe, { token: "nope" })).toBe(false);
  });
});

describe("AI opt-in", () => {
  test("AI is off until an owner or admin turns it on; members can't", async () => {
    const { t, owner, member } = await setup();
    const status = await member.as.query(api.ai.status, { wsId: "ws_a", now: Date.now() });
    expect(status).toMatchObject({ enabled: false, canManage: false, used: null });
    await expect(member.as.mutation(api.ai.setEnabled, { wsId: "ws_a", enabled: true })).rejects.toThrow(/owner or an admin/);
    await expect(t.query(internal.ai.breakdownContext, { userId: member.userId, wsId: "ws_a", taskId: "x", now: Date.now() })).rejects.toThrow(/AI/);
    await owner.as.mutation(api.ai.setEnabled, { wsId: "ws_a", enabled: true, monthlyTokenCap: 50_000 });
    expect((await owner.as.query(api.ai.status, { wsId: "ws_a", now: Date.now() })).enabled).toBe(true);
  });
});

describe("plans", () => {
  test("Free workspaces stop at 10 members, counting pending invitations; guests don't count", async () => {
    const { t, owner } = await setup();
    await t.run(async (ctx) => {
      for (let i = 0; i < 7; i++) {
        const userId = await ctx.db.insert("users", { name: "P" + i, email: `p${i}@taskeni.test` });
        await ctx.db.insert("members", { wsId: "ws_a", userId, role: "member", joinedAt: Date.now() });
      }
    });
    // Owner + member from setup + 7 = 9 seats; one more invitation fits, the next doesn't.
    await apply(owner, [{ c: "invitations", id: "i_1", op: "put", f: { wsId: "ws_a", email: "ten@taskeni.test", role: "member" } }]);
    await expect(apply(owner, [{ c: "invitations", id: "i_2", op: "put", f: { wsId: "ws_a", email: "eleven@taskeni.test", role: "member" } }])).rejects.toThrow(/10 members/);
    await apply(owner, [{ c: "invitations", id: "i_3", op: "put", f: { wsId: "ws_a", email: "guest@taskeni.test", role: "guest" } }]);
  });

  test("AI usage past the allowance comes out of top-up credits", async () => {
    const { t } = await setup();
    await t.run(async (ctx) => {
      const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", "ws_a")).unique();
      await ctx.db.patch(ws!._id, { aiTopupCredits: 50 });
    });
    // Free: 100 credits a month. 160k Flash input tokens ≈ 100 credits; the next call draws on the top-up.
    await t.mutation(internal.ai.recordUsage, { wsId: "ws_a", userId: "u", feature: "x", model: "gemini-3.8-flash", tokens: 160_000, inputTokens: 160_000, outputTokens: 0 });
    await t.mutation(internal.ai.recordUsage, { wsId: "ws_a", userId: "u", feature: "x", model: "gemini-3.8-flash", tokens: 16_000, inputTokens: 16_000, outputTokens: 0 });
    const ws = await t.run((ctx) => ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", "ws_a")).unique());
    expect(ws!.aiTopupCredits).toBe(40);
  });

  test("number totals and formula fields: validated on the board, formulas on Pro, worked out for agents", async () => {
    const { t, owner } = await setup();
    const board = () => t.run((ctx) => ctx.db.query("boards").withIndex("by_cid", (q) => q.eq("cid", "b_a")).unique());
    const putBoard = (f: Record<string, unknown>) => apply(owner, [{ c: "boards", id: "b_a", op: "put", f }]);
    await putBoard({ listTotals: { source: "estimate", op: "avg", junk: 1 } });
    expect((await board())?.listTotals).toEqual({ source: "estimate", op: "avg" });
    await expect(putBoard({ listTotals: { source: "title", op: "sum" } })).rejects.toThrow(/estimate, logged time/);
    await putBoard({ listTotals: null });
    expect((await board())?.listTotals).toBeNull();
    const nums = [{ id: "h", name: "Hours", type: "number", options: [] }, { id: "r", name: "Rate", type: "number", options: [] }];
    const cost = { id: "c", name: "Cost", type: "formula", options: [], expr: "{Hours} * {Rate}" };
    await expect(putBoard({ fields: [...nums, cost] })).rejects.toThrow(/Formula fields are part of the Pro plan/);
    await t.run(async (ctx) => {
      const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", "ws_a")).unique();
      await ctx.db.patch(ws!._id, { plan: "pro" });
    });
    await expect(putBoard({ fields: [...nums, { ...cost, expr: "{Hours} * {Nope}" }] })).rejects.toThrow(/no field called Nope/);
    await expect(putBoard({ fields: [...nums, { ...cost, expr: "{Cost} + 1" }] })).rejects.toThrow(/itself/);
    await putBoard({ fields: [...nums, cost] });
    expect((await board())?.fields).toEqual([...nums, cost]);
    await apply(owner, [task("t_1", { custom: { h: 3, r: 40 } })]);
    const got = await t.query(internal.agent.getTask, { userId: owner.userId, task: "t_1" });
    expect(got.custom_fields).toEqual({ Hours: 3, Rate: 40, Cost: 120 });
  });

  test("board guide: members write it, guests can't, share links show it only when asked", async () => {
    const { t, owner } = await setup();
    const guest = await person(t, "Gus");
    await t.run((ctx) => ctx.db.insert("members", { wsId: "ws_a", userId: guest.userId, role: "guest", joinedAt: Date.now() }));
    await apply(owner, [{ c: "boards", id: "b_a", op: "put", f: { memberIds: [owner.userId, guest.userId] } }]);
    await apply(owner, [{ c: "boards", id: "b_a", op: "put", f: { guide: "## Rules\nReview means **ready for QA**.\n\n" + "x".repeat(30000) } }]);
    const board = await t.run((ctx) => ctx.db.query("boards").withIndex("by_cid", (q) => q.eq("cid", "b_a")).unique());
    expect(board?.guide?.length).toBe(20000);
    await expect(apply(guest, [{ c: "boards", id: "b_a", op: "put", f: { guide: "Mine now" } }])).rejects.toThrow(/Guests can read the board guide/);
    await t.run(async (ctx) => {
      const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", "ws_a")).unique();
      await ctx.db.patch(ws!._id, { plan: "pro" });
    });
    const plain = await owner.as.mutation(api.share.create, { boardId: "b_a", expiresInDays: null, showPeople: false });
    const withGuide = await owner.as.mutation(api.share.create, { boardId: "b_a", expiresInDays: null, showPeople: false, showGuide: true });
    const a = await t.query(api.share.publicBoard, { token: plain.token });
    const b = await t.query(api.share.publicBoard, { token: withGuide.token });
    expect(a.status === "ok" && a.guide).toBeNull();
    expect(b.status === "ok" && b.guide?.text).toMatch(/^## Rules/);
    expect(b.status === "ok" && b.guide?.legend.columns.map((c) => c.name)).toEqual(["To do", "Review", "Done"]);
    expect(b.status === "ok" && b.guide?.legend.labels).toEqual([{ id: "lb_bug", name: "Bug", tone: "danger" }]);
  });
});

describe("iOS and Mac apps", () => {
  const device = "3F2504E0-4F89-11D3-9A0C-0305E82C3301";

  test("linking gives the device one live token; linking again replaces it", async () => {
    const { t, owner } = await setup();
    const first = await owner.as.mutation(api.devices.link, { wsId: "ws_a", deviceId: device, deviceName: "Dana's iPhone", platform: "ios" });
    const second = await owner.as.mutation(api.devices.link, { wsId: "ws_a", deviceId: device, deviceName: "Dana's iPhone", platform: "ios" });
    expect((await t.fetch("/api/v1/me", { headers: { Authorization: `Bearer ${first.token}` } })).status).toBe(401);
    expect((await t.fetch("/api/v1/me", { headers: { Authorization: `Bearer ${second.token}` } })).status).toBe(200);
    const listed = await owner.as.query(api.rest.listTokens, {});
    expect(listed.filter((x) => x.name.includes("iPhone/iPad app"))).toHaveLength(1);
  });

  test("the app registers for push and can revoke its own token", async () => {
    const { t, owner } = await setup();
    const { token } = await owner.as.mutation(api.devices.link, { wsId: "ws_a", deviceId: device, deviceName: "Phone", platform: "ios" });
    const headers = { Authorization: `Bearer ${token}`, "Content-Type": "application/json" };
    const apns = "a".repeat(64);
    const reg = await t.fetch("/api/v1/devices/push", { method: "POST", headers, body: JSON.stringify({ platform: "ios", token: apns, environment: "sandbox", bundleId: "app.taskeni.ios" }) });
    expect(reg.status).toBe(200);
    expect(await t.run((ctx) => ctx.db.query("apnsDevices").collect())).toHaveLength(1);
    expect((await t.fetch("/api/v1/token/revoke", { method: "POST", headers })).status).toBe(200);
    expect(await t.run((ctx) => ctx.db.query("apnsDevices").collect())).toHaveLength(0);
    expect((await t.fetch("/api/v1/me", { headers })).status).toBe(401);
  });

  test("every shell platform can link, and the token is named for it", async () => {
    const { owner } = await setup();
    for (const [i, platform] of (["android", "windows", "linux", "macos"] as const).entries()) {
      await owner.as.mutation(api.devices.link, { wsId: "ws_a", deviceId: `${device.slice(0, -1)}${i}`, deviceName: "Box", platform });
    }
    const names = (await owner.as.query(api.rest.listTokens, {})).map((x) => x.name);
    for (const label of ["Android app", "Windows app", "Linux app", "Mac app"]) expect(names.some((n) => n.endsWith(label))).toBe(true);
    await expect(owner.as.mutation(api.devices.link, { wsId: "ws_a", deviceId: device, deviceName: "x", platform: "tv" as never })).rejects.toThrow();
  });

  test("push registrations carry a provider, and the sender gets Apple and FCM tokens apart", async () => {
    const { t, owner } = await setup();
    const { token } = await owner.as.mutation(api.devices.link, { wsId: "ws_a", deviceId: device, deviceName: "Pixel", platform: "android" });
    const headers = { Authorization: `Bearer ${token}`, "Content-Type": "application/json" };
    const fcm = "dQw4w9WgXcQ:APA91b" + "x".repeat(120);
    const reg = await t.fetch("/api/v1/devices/push", { method: "POST", headers, body: JSON.stringify({ provider: "fcm", platform: "android", token: fcm, environment: "production", bundleId: "app.taskeni.android" }) });
    expect(reg.status).toBe(200);
    const apns = "c".repeat(64);
    await t.fetch("/api/v1/devices/push", { method: "POST", headers, body: JSON.stringify({ platform: "ios", token: apns, environment: "sandbox", bundleId: "app.taskeni.ios" }) });
    const rows = await t.run((ctx) => ctx.db.query("apnsDevices").collect());
    expect(rows.map((r) => [r.provider, r.platform, r.token]).sort()).toEqual([["apns", "ios", apns], ["fcm", "android", fcm]].sort());
    // The Android app doesn't send a provider: platform android means FCM.
    const bare = "eAndroidOnly:APA91b" + "y".repeat(120);
    expect((await t.fetch("/api/v1/devices/push", { method: "POST", headers, body: JSON.stringify({ platform: "android", token: bare, environment: "production", bundleId: "app.taskeni.android" }) })).status).toBe(200);
    expect((await t.run((ctx) => ctx.db.query("apnsDevices").withIndex("by_token", (q) => q.eq("token", bare)).unique()))!.provider).toBe("fcm");
    await t.run(async (ctx) => { const d = await ctx.db.query("apnsDevices").withIndex("by_token", (q) => q.eq("token", bare)).unique(); if (d) await ctx.db.delete(d._id); });
    const bad = await t.fetch("/api/v1/devices/push", { method: "POST", headers, body: JSON.stringify({ provider: "pigeon", token: apns, bundleId: "app.taskeni.ios" }) });
    expect(bad.status).toBeGreaterThanOrEqual(400);
    // APNs rows go to Apple, FCM rows to the relay.
    const cid = "n_push_test";
    await t.run((ctx) => ctx.db.insert("notifications", { cid, userId: owner.userId, wsId: "ws_a", kind: "mention", text: "mentioned you", read: false, at: Date.now() }));
    const p = await t.query(internal.push.payloadFor, { cid });
    expect(p && p.apple.map((d) => d.token)).toEqual([apns]);
    expect(p && p.fcm).toEqual([fcm]);
    expect((await t.fetch("/api/v1/devices/push/remove", { method: "POST", headers, body: JSON.stringify({ token: fcm }) })).status).toBe(200);
    expect(await t.run((ctx) => ctx.db.query("apnsDevices").collect())).toHaveLength(1);
  });

  test("someone else's session can't link a workspace they aren't in", async () => {
    const { t } = await setup();
    const { userId } = await t.run(async (ctx) => {
      const userId = await ctx.db.insert("users", { name: "Eve", email: "eve@taskeni.test" });
      return { userId };
    });
    const sessionId = await t.run((ctx) => ctx.db.insert("authSessions", { userId, expirationTime: Date.now() + 86400e3 }));
    const eve = t.withIdentity({ subject: `${userId}|${sessionId}` });
    await expect(eve.mutation(api.devices.link, { wsId: "ws_a", deviceId: device, deviceName: "x", platform: "ios" })).rejects.toThrow();
  });
});

describe("deleting things removes what hangs off them", () => {
  test("deleting an account removes its API tokens, push registrations and sync batches", async () => {
    const { t, member } = await setup();
    const { token } = await member.as.mutation(api.devices.link, { wsId: "ws_a", deviceId: "3F2504E0-4F89-11D3-9A0C-0305E82C3301", deviceName: "Phone", platform: "ios" });
    await t.fetch("/api/v1/devices/push", { method: "POST", headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" }, body: JSON.stringify({ platform: "ios", token: "b".repeat(64), environment: "sandbox", bundleId: "app.taskeni.ios" }) });
    await t.run((ctx) => ctx.db.insert("syncBatches", { userId: member.userId, batchId: "b1", at: Date.now() }));
    const email = (await t.run((ctx) => ctx.db.get(member.userId)))!.email!;
    await member.as.mutation(api.account.deleteAccount, { confirmEmail: email });
    expect(await t.run((ctx) => ctx.db.query("apiTokens").collect())).toHaveLength(0);
    expect(await t.run((ctx) => ctx.db.query("apnsDevices").collect())).toHaveLength(0);
    expect(await t.run((ctx) => ctx.db.query("syncBatches").collect())).toHaveLength(0);
  });
});

describe("app endpoints (iOS/Mac)", () => {
  async function linked() {
    const env = await setup();
    const { token } = await env.member.as.mutation(api.devices.link, { wsId: "ws_a", deviceId: "3F2504E0-4F89-11D3-9A0C-0305E82C3301", deviceName: "Phone", platform: "ios" });
    const headers = { Authorization: `Bearer ${token}`, "Content-Type": "application/json" };
    const get = async (path: string) => { const r = await env.t.fetch(path, { headers }); expect(r.status).toBe(200); return r.json(); };
    const post = async (path: string, body: unknown) => { const r = await env.t.fetch(path, { method: "POST", headers, body: JSON.stringify(body) }); expect(r.status).toBe(200); return r.json(); };
    return { ...env, get, post };
  }

  test("Home groups my open work by due date and never shows private boards", async () => {
    const { owner, member, get } = await linked();
    const today = new Date().toISOString().slice(0, 10);
    await apply(owner, [
      task("t_over", { title: "Late", dueDate: "2020-01-01", assigneeIds: [member.userId] }),
      task("t_today", { title: "Now", dueDate: today, assigneeIds: [member.userId] }),
      task("t_none", { title: "Someday", assigneeIds: [member.userId] }),
      task("t_other", { title: "Not mine", dueDate: today }),
      { c: "tasks", id: "t_priv", op: "put", f: { boardId: "b_secret", listId: "l_s", order: 0, title: "Secret", dueDate: today, assigneeIds: [member.userId], followers: [] } },
    ]);
    const home = await get("/api/v1/home");
    expect(home.overdue.map((x: { title: string }) => x.title)).toEqual(["Late"]);
    expect(home.due_today.map((x: { title: string }) => x.title)).toEqual(["Now"]);
    expect(home.later.map((x: { title: string }) => x.title)).toEqual(["Someday"]);
    expect(home.boards.map((b: { name: string }) => b.name)).toEqual(["Sprint"]);
    expect(JSON.stringify(home)).not.toContain("Secret");
  });

  test("task detail, checklist toggles, and assigning by member id", async () => {
    const { owner, member, get, post } = await linked();
    await apply(owner, [task("t_1", { title: "Ship", checklists: [{ id: "cl", title: "Steps", items: [{ id: "ci_1", text: "Write", done: false }] }] })]);
    const d = await get("/api/v1/tasks/t_1/detail");
    expect(d.checklists[0].items[0]).toMatchObject({ id: "ci_1", done: false });
    await post("/api/v1/tasks/t_1/checklist", { item: "ci_1", done: true });
    expect((await get("/api/v1/tasks/t_1/detail")).checklists[0].items[0].done).toBe(true);
    const board = await get("/api/v1/boards/b_a");
    expect(board.lists.map((l: { name: string }) => l.name)).toEqual(["To do", "Review", "Done"]);
    expect(board.people.map((p: { id: string }) => p.id)).toContain(member.userId);
  });

  test("notifications list and mark read", async () => {
    const { owner, member, get, post } = await linked();
    await apply(owner, [task("t_1"), { c: "notifications", id: "n_1", op: "put", f: { userId: member.userId, kind: "assigned", taskId: "t_1", text: "assigned you to" } }]);
    const inbox = await get("/api/v1/notifications");
    expect(inbox.unread).toBe(1);
    expect(inbox.items[0].task.key).toBe("TSK-1");
    await post("/api/v1/notifications/read", { all: true });
    expect((await get("/api/v1/notifications")).unread).toBe(0);
  });
});

/*
 * Write isolation (performance): the documents every subscription reads (the workspace, the
 * signed-in person) must not be rewritten by everyday edits, or each edit re-runs and re-sends
 * every subscription of every member.
 */
describe("write isolation", () => {
  test("new tasks count up without rewriting the workspace document", async () => {
    const { t, owner } = await setup();
    const before = await t.run((ctx) => ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", "ws_a")).unique());
    await apply(owner, [
      { c: "tasks", id: "t_1", op: "put", f: { boardId: "b_a", listId: "l_todo", title: "One" } },
      { c: "tasks", id: "t_2", op: "put", f: { boardId: "b_a", listId: "l_todo", title: "Two" } },
    ]);
    const after = await t.run((ctx) => ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", "ws_a")).unique());
    expect(after).toEqual(before);
    const keys = await t.run(async (ctx) => (await ctx.db.query("tasks").withIndex("by_ws", (q) => q.eq("wsId", "ws_a")).take(10)).map((x) => x.key).sort());
    expect(keys).toEqual(["TSK-1", "TSK-2"]);
    expect(await t.run((ctx) => ctx.db.query("taskCounters").withIndex("by_ws", (q) => q.eq("wsId", "ws_a")).unique())).toMatchObject({ seq: 2 });
  });

  test("a workspace that still has its old counter continues from it", async () => {
    const { t, owner } = await setup();
    await t.run(async (ctx) => {
      const ws = await ctx.db.query("workspaces").withIndex("by_cid", (q) => q.eq("cid", "ws_a")).unique();
      await ctx.db.patch(ws!._id, { taskSeq: 41 });
    });
    await apply(owner, [{ c: "tasks", id: "t_1", op: "put", f: { boardId: "b_a", listId: "l_todo", title: "One" } }]);
    expect((await t.run((ctx) => ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", "t_1")).unique()))?.key).toBe("TSK-42");
  });

  test("preferences live in their own row; the user document stays put", async () => {
    const { t, owner } = await setup();
    // Someone whose preferences are still on the user document.
    await t.run((ctx) => ctx.db.patch(owner.userId, { prefs: { theme: "dark" } }));
    expect(await owner.as.query(api.app.myPrefs, {})).toEqual({ theme: "dark" });
    await apply(owner, [{ c: "users", id: owner.userId, op: "put", f: { prefs: { theme: "dark", seen: { t_1: 1 } } } }]);
    const user = await t.run((ctx) => ctx.db.get(owner.userId));
    // The old copy stays as it was (older app versions still read it); only the row moves on.
    expect(user?.prefs).toEqual({ theme: "dark" });
    expect(await owner.as.query(api.app.myPrefs, {})).toEqual({ theme: "dark", seen: { t_1: 1 } });
    await apply(owner, [{ c: "users", id: owner.userId, op: "put", f: { prefs: { theme: "dark", seen: { t_1: 1, t_2: 2 } } } }]);
    expect(await t.run((ctx) => ctx.db.get(owner.userId))).toEqual(user);
    expect(await owner.as.query(api.app.myPrefs, {})).toEqual({ theme: "dark", seen: { t_1: 1, t_2: 2 } });
  });

  test("checking an API token writes nothing; last used is recorded afterwards", async () => {
    vi.useFakeTimers();
    try {
      const { t, member } = await setup();
      const { token } = await member.as.mutation(api.rest.createToken, { wsId: "ws_a", name: "App", scope: "read" });
      const res = await t.fetch("/api/v1/me", { headers: { Authorization: `Bearer ${token}` } });
      expect(res.status).toBe(200);
      await t.finishAllScheduledFunctions(vi.runAllTimers);
      const [row] = await member.as.query(api.rest.listTokens, {});
      expect(row.lastUsedAt).toEqual(expect.any(Number));
    } finally {
      vi.useRealTimers();
    }
  });
});
