// @vitest-environment edge-runtime
/// <reference types="vite/client" />
/* What other services connect with: time entries, webhooks an API token adds itself, and their order. */
import { convexTest } from "convex-test";
import { afterEach, describe, expect, test, vi } from "vitest";
import rateLimiterTest from "@convex-dev/rate-limiter/test";
import mcpTest from "@convex-dev/mcp/test";
import presenceTest from "@convex-dev/presence/test";
import { api, internal } from "./_generated/api";
import type { Id } from "./_generated/dataModel";
import schema from "./schema";
import { sign } from "./webhooks";

const modules = import.meta.glob("./**/*.ts");
function makeT() {
  const t = convexTest(schema, modules);
  rateLimiterTest.register(t);
  mcpTest.register(t);
  presenceTest.register(t);
  return t;
}
type T = ReturnType<typeof makeT>;
type Op = { c: string; id: string; op: "put" | "del"; f?: Record<string, unknown> };
/* eslint-disable @typescript-eslint/no-explicit-any -- response bodies are checked field by field */

async function person(t: T, name: string) {
  const { userId, sessionId } = await t.run(async (ctx) => {
    const userId = await ctx.db.insert("users", { name, email: name.toLowerCase() + "@taskeni.test" });
    const sessionId = await ctx.db.insert("authSessions", { userId, expirationTime: Date.now() + 86400e3 });
    return { userId, sessionId };
  });
  return { userId, as: t.withIdentity({ subject: `${userId}|${sessionId}` }) };
}
type Person = Awaited<ReturnType<typeof person>>;
const apply = (who: Person, ops: Op[]) => who.as.mutation(api.sync.apply, { ops: ops as never });
const AT = Date.UTC(2026, 10, 2, 12);
const log = (id: string, userId: string, minutes: number, extra = {}) => ({ id, userId, minutes, at: AT, ...extra });
const task = (id: string, boardId: string, listId: string, extra: Record<string, unknown> = {}): Op => ({
  c: "tasks", id, op: "put",
  f: { boardId, listId, order: 0, title: "Task " + id, assigneeIds: [], labelIds: [], checklists: [], attachments: [], followers: [], done: false, ...extra },
});
const board = (ws: string, id: string, list: string, name: string, visibility: string, memberIds: string[]): Op[] => [
  { c: "boards", id, op: "put", f: { wsId: ws, name, visibility, memberIds, labels: [], listOrder: [list] } },
  { c: "lists", id: list, op: "put", f: { boardId: id, name: "Doing", order: 0 } },
];

async function client(t: T, who: Person, wsId = "ws_a", scope: "read" | "write" = "write") {
  const { token } = await who.as.mutation(api.rest.createToken, { wsId, name: "Crossway", scope });
  return async (method: string, path: string, body?: unknown) => {
    const res = await t.fetch("/api/v1" + path, { method, headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" }, body: body ? JSON.stringify(body) : undefined });
    return { status: res.status, body: (await res.json()) as any };
  };
}

/** Dana owns the workspace; Omar is an admin who isn't on the private Hiring board; Priya is a member; Gus a guest. */
async function setup() {
  const t = makeT();
  const [dana, omar, priya, gus, other] = [await person(t, "Dana"), await person(t, "Omar"), await person(t, "Priya"), await person(t, "Gus"), await person(t, "Olive")];
  await apply(dana, [
    { c: "workspaces", id: "ws_a", op: "put", f: { name: "Agency", timezone: "UTC" } },
    ...board("ws_a", "b_a", "l_a", "Client work", "workspace", [dana.userId]),
    ...board("ws_a", "b_secret", "l_s", "Hiring", "private", [dana.userId]),
  ]);
  await apply(other, [{ c: "workspaces", id: "ws_b", op: "put", f: { name: "Elsewhere" } }, ...board("ws_b", "b_b", "l_b", "Theirs", "workspace", [other.userId])]);
  await t.run(async (ctx) => {
    for (const [p, role] of [[omar, "admin"], [priya, "member"], [gus, "guest"]] as const) await ctx.db.insert("members", { wsId: "ws_a", userId: p.userId, role, joinedAt: Date.now() });
  });
  return { t, dana, omar, priya, gus, other };
}

const sent = (t: T) => t.run(async (ctx) => (await ctx.db.query("webhookDeliveries").collect()).map((d) => ({ hook: d.webhookId as string, ...JSON.parse(d.payload) }) as any));
const brief = (events: any[]) => events.filter((e) => e.type === "time.changed").map((e) => e.data.entries.map((x: any) => [x.change, x.id, x.minutes, x.board.id]));

afterEach(() => { vi.useRealTimers(); vi.unstubAllGlobals(); });

describe("GET /api/v1/time-entries", () => {
  test("gives the time on boards the key can see, without notes or email addresses", async () => {
    const { t, dana, omar } = await setup();
    await apply(dana, [
      task("t1", "b_a", "l_a", { timeLogs: [log("l1", dana.userId, 90, { billable: true, note: "PRIVATE-NOTE" }), log("l0", dana.userId, 0)] }),
      task("t2", "b_secret", "l_s", { timeLogs: [log("l1", dana.userId, 45)] }),
      task("t3", "b_a", "l_a"),
    ]);
    const call = await client(t, omar, "ws_a", "read");
    const { status, body } = await call("GET", "/time-entries");
    expect(status).toBe(200);
    expect(body).toEqual({
      entries: [{
        id: "t1:l1", task: { id: "t1", key: "TSK-1", title: "Task t1" }, board: { id: "b_a", name: "Client work" }, person: { id: dana.userId, name: "Dana" },
        minutes: 90, billable: true, logged_at: "2026-11-02T12:00:00.000Z", version: expect.any(Number),
      }],
      tasks: [{ id: "t1", version: expect.any(Number) }],
      next_cursor: null,
    });
    const own = await (await client(t, dana))("GET", "/time-entries");
    expect(own.body.entries.map((e: any) => e.id)).toEqual(["t1:l1", "t2:l1"]);
  });

  test("another workspace's key, a guest's key and a revoked key get nothing", async () => {
    const { t, dana, gus, other } = await setup();
    await apply(dana, [task("t1", "b_a", "l_a", { timeLogs: [log("l1", dana.userId, 90)] }), { c: "boards", id: "b_a", op: "put", f: { memberIds: [dana.userId, gus.userId] } }]);
    expect((await (await client(t, other, "ws_b"))("GET", "/time-entries")).body).toEqual({ entries: [], tasks: [], next_cursor: null });
    await expect(client(t, other, "ws_a")).rejects.toThrow(/not a member/);
    expect((await (await client(t, gus))("GET", "/time-entries")).status).toBe(403);
    const call = await client(t, dana);
    const [row] = await dana.as.query(api.rest.listTokens, {});
    await dana.as.mutation(api.rest.revokeToken, { id: row.id });
    expect((await call("GET", "/time-entries")).status).toBe(401);
  });

  test("pages through everything, and `since` returns only tasks whose time changed", async () => {
    vi.useFakeTimers({ now: Date.UTC(2026, 11, 1), toFake: ["Date"] });
    const { t, dana } = await setup();
    await apply(dana, Array.from({ length: 5 }, (_, i) => task("t" + i, "b_a", "l_a", { timeLogs: [log("l1", dana.userId, 10 + i)] })));
    const call = await client(t, dana);
    const seen: any[] = [];
    let cursor = "";
    do {
      const { body } = await call("GET", `/time-entries?limit=2${cursor ? "&cursor=" + encodeURIComponent(cursor) : ""}`);
      seen.push(...body.entries);
      cursor = body.next_cursor;
    } while (cursor);
    expect(seen.map((e) => e.minutes)).toEqual([10, 11, 12, 13, 14]);
    const since = Math.max(...seen.map((e) => e.version));

    vi.setSystemTime(Date.UTC(2026, 11, 2));
    expect((await call("GET", "/time-entries?since=" + (since + 60_000))).body.tasks).toEqual([]);
    await apply(dana, [
      { c: "tasks", id: "t0", op: "put", f: { title: "Renamed" } }, // not a change to its time
      { c: "tasks", id: "t1", op: "put", f: { timeLogs: [] } },
      { c: "tasks", id: "t2", op: "put", f: { timeLogs: [log("l1", dana.userId, 99)] } },
      { c: "tasks", id: "t3", op: "del" },
    ]);
    const { body } = await call("GET", "/time-entries?since=" + (since + 60_000));
    // t1 and t3 are named with no entries: the caller drops what it held for them.
    expect(body.tasks.map((x: any) => x.id).sort()).toEqual(["t1", "t2", "t3"]);
    expect(body.entries.map((e: any) => [e.id, e.minutes])).toEqual([["t2:l1", 99]]);
    expect(body.entries[0].version).toBeGreaterThan(since);

    expect((await call("GET", "/time-entries?since=yesterday")).status).toBe(400);
    expect((await call("GET", "/time-entries?limit=-1")).status).toBe(400);
  });
});

describe("time.changed", () => {
  async function listening() {
    const s = await setup();
    const call = await client(s.t, s.omar);
    const made = await call("POST", "/webhooks", { url: "https://crossway.test/in", events: ["time.changed"] });
    expect(made.status).toBe(201);
    return { ...s, call, made: made.body };
  }

  test("says what was added, changed and removed, each with a higher version", async () => {
    const { t, dana } = await listening();
    const put = (f: Record<string, unknown>) => apply(dana, [{ c: "tasks", id: "t1", op: "put", f }]);
    await apply(dana, [task("t1", "b_a", "l_a", { timeLogs: [log("l1", dana.userId, 30)] })]);
    await put({ timeLogs: [log("l1", dana.userId, 30, { billable: true }), log("l2", dana.userId, 5)] });
    await put({ title: "Only the title", timeLogs: [log("l1", dana.userId, 30, { billable: true, note: "x" }), log("l2", dana.userId, 5)] });
    await put({ timeLogs: [log("l2", dana.userId, 5)] });
    const events = await sent(t);
    expect(brief(events)).toEqual([
      [["added", "t1:l1", 30, "b_a"]],
      [["changed", "t1:l1", 30, "b_a"], ["added", "t1:l2", 5, "b_a"]],
      [["removed", "t1:l1", 30, "b_a"]],
    ]);
    const versions = events.map((e) => e.version);
    expect([...new Set(versions)].sort()).toEqual(versions);
    expect(events[0]).toMatchObject({ type: "time.changed", workspace_id: "ws_a", source: "app", actor: { id: dana.userId, name: "Dana" } });
    expect(JSON.stringify(events)).not.toContain("note");
    // The list agrees with the last event.
    const { body } = await (await client(t, dana))("GET", "/time-entries");
    expect(body.entries.map((e: any) => [e.id, e.version])).toEqual([["t1:l2", versions.at(-1)]]);
  });

  test("time goes and comes back with its task, and goes with its board", async () => {
    const { t, dana } = await listening();
    await apply(dana, [task("t1", "b_a", "l_a", { timeLogs: [log("l1", dana.userId, 30)] })]);
    await apply(dana, [{ c: "tasks", id: "t1", op: "del" }]);
    await dana.as.mutation(api.platform.restore, { taskId: "t1" });
    await apply(dana, [{ c: "tasks", id: "t1", op: "del" }]);
    await apply(dana, [task("t1", "b_a", "l_a", { timeLogs: [log("l1", dana.userId, 30)] })]); // Undo
    await apply(dana, [{ c: "boards", id: "b_a", op: "del" }]);
    const events = await sent(t);
    expect(brief(events).map((e) => e[0][0])).toEqual(["added", "removed", "added", "removed", "added", "removed"]);
    const versions = events.map((e) => e.version);
    expect([...new Set(versions)].sort()).toEqual(versions);
    expect(await t.run((ctx) => ctx.db.query("taskVersions").collect())).toEqual([]);
  });

  test("a private board's time never reaches a key whose person isn't on it", async () => {
    const { t, dana } = await listening();
    await apply(dana, [task("t1", "b_secret", "l_s", { timeLogs: [log("l1", dana.userId, 30)] })]);
    expect(await sent(t)).toEqual([]);
    const move = (boardId: string, listId: string) => apply(dana, [{ c: "tasks", id: "t1", op: "put", f: { boardId, listId } }]);
    await move("b_a", "l_a");
    await move("b_secret", "l_s");
    const events = await sent(t);
    expect(brief(events)).toEqual([[["added", "t1:l1", 30, "b_a"]], [["removed", "t1:l1", 30, "b_a"]]]);
    expect(JSON.stringify(events)).not.toContain("Hiring");
  });

  test("a big change is split into events of 200 entries", async () => {
    const { t, dana } = await listening();
    await apply(dana, [task("t1", "b_a", "l_a", { timeLogs: Array.from({ length: 450 }, (_, i) => log("l" + i, dana.userId, 1)) })]);
    expect((await sent(t)).map((e) => e.data.entries.length)).toEqual([200, 200, 50]);
  });

  test("a retry sends the same body, signed afresh", async () => {
    const { t, dana, made } = await listening();
    await apply(dana, [task("t1", "b_a", "l_a", { timeLogs: [log("l1", dana.userId, 30)] })]);
    const calls: { body: string; signature: string }[] = [];
    vi.stubGlobal("fetch", async (_url: string, init: { body: string; headers: Record<string, string> }) => {
      calls.push({ body: init.body, signature: init.headers["Taskeni-Signature"] });
      return new Response("", { status: calls.length === 1 ? 500 : 200 });
    });
    const [d] = await t.run((ctx) => ctx.db.query("webhookDeliveries").collect());
    await t.action(internal.webhooks.deliver, { deliveryId: d._id });
    await t.action(internal.webhooks.deliver, { deliveryId: d._id });
    // (The delivery the save queued may run here as well: every attempt carries the same body.)
    expect(calls.length).toBeGreaterThanOrEqual(2);
    expect(new Set(calls.map((c) => c.body)).size).toBe(1);
    expect(JSON.parse(calls[0].body).id).toMatch(/^evt/);
    const [, ts, v1] = /^t=(\d+),v1=([0-9a-f]{64})$/.exec(calls[1].signature)!;
    expect(await sign(made.secret, Number(ts), calls[1].body)).toBe(v1);
  });
});

describe("webhooks an API token adds", () => {
  test("a token lists and removes only its own", async () => {
    const { t, dana, omar, other } = await setup();
    const { id: settings } = await dana.as.mutation(api.webhooks.create, { wsId: "ws_a", url: "https://a.test/settings", events: ["task.created"] });
    const [mine, theirs, outside] = [await client(t, dana), await client(t, omar), await client(t, other, "ws_b")];
    const { body: hook } = await mine("POST", "/webhooks", { url: "https://a.test/one", events: ["task.created", "time.changed"] });
    expect(hook).toEqual({ id: expect.any(String), url: "https://a.test/one", events: ["task.created", "time.changed"], active: true, created_at: expect.any(String), secret: expect.stringMatching(/^whsec_/) });
    const listed = (await mine("GET", "/webhooks")).body;
    expect(listed.webhooks.map((h: any) => h.id)).toEqual([hook.id]);
    expect(JSON.stringify(listed)).not.toContain("whsec_");
    for (const call of [theirs, outside]) {
      expect((await call("GET", "/webhooks")).body.webhooks).toEqual([]);
      expect((await call("DELETE", "/webhooks/" + hook.id)).status).toBe(404);
    }
    expect((await mine("DELETE", "/webhooks/" + settings)).status).toBe(404);
    expect((await mine("DELETE", "/webhooks/nonsense")).status).toBe(404);
    expect((await mine("DELETE", "/webhooks/" + hook.id)).body).toEqual({ ok: true });
    // Settings shows an owner or admin every webhook, and which token added it.
    await mine("POST", "/webhooks", { url: "https://a.test/two", events: ["time.changed"] });
    const { hooks } = await dana.as.query(api.webhooks.list, { wsId: "ws_a" });
    expect(hooks.map((h) => h.token)).toEqual([null, "Crossway"]);
  });

  test("needs a write token of an owner or admin, an https address and known events", async () => {
    const { t, dana, priya } = await setup();
    const good = { url: "https://a.test/one", events: ["time.changed"] };
    expect((await (await client(t, priya))("POST", "/webhooks", good)).status).toBe(403);
    expect((await (await client(t, dana, "ws_a", "read"))("POST", "/webhooks", good)).status).toBe(403);
    const call = await client(t, dana);
    expect((await call("POST", "/webhooks", { ...good, url: "http://a.test" })).status).toBe(400);
    expect((await call("POST", "/webhooks", { ...good, events: [] })).status).toBe(400);
    expect((await call("POST", "/webhooks", { ...good, events: ["time.changed", "nope"] })).body.error.message).toMatch(/Unknown event nope/);
  });

  test("goes quiet when its person loses the role, and goes away with the token", async () => {
    const { t, dana, omar } = await setup();
    await (await client(t, omar))("POST", "/webhooks", { url: "https://a.test/one", events: ["task.created"] });
    await apply(dana, [task("t1", "b_a", "l_a"), task("t2", "b_secret", "l_s")]);
    expect((await sent(t)).map((e) => e.data.task.id)).toEqual(["t1"]);
    const role = (r: "admin" | "member") => t.run(async (ctx) => {
      const m = await ctx.db.query("members").withIndex("by_ws_and_user", (q) => q.eq("wsId", "ws_a").eq("userId", omar.userId)).unique();
      await ctx.db.patch(m!._id, { role: r });
    });
    await role("member");
    await apply(dana, [task("t3", "b_a", "l_a")]);
    const [waiting] = await t.run((ctx) => ctx.db.query("webhookDeliveries").collect());
    expect(await t.query(internal.webhooks.deliveryData, { deliveryId: waiting._id })).toBeNull();
    expect(await sent(t)).toHaveLength(1);
    await role("admin");
    const [token] = await omar.as.query(api.rest.listTokens, {});
    await omar.as.mutation(api.rest.revokeToken, { id: token.id as Id<"apiTokens"> });
    expect(await t.run((ctx) => ctx.db.query("webhooks").collect())).toEqual([]);
    expect(await sent(t)).toEqual([]);
  });

  test("webhooks from Settings still hear everything they did, now with a version", async () => {
    const { t, dana } = await setup();
    await dana.as.mutation(api.webhooks.create, { wsId: "ws_a", url: "https://a.test/settings", events: ["task.created", "task.moved", "task.updated"] });
    await apply(dana, [...board("ws_a", "b_2", "l_2", "Second", "workspace", [dana.userId]), task("t1", "b_secret", "l_s")]);
    await apply(dana, [{ c: "tasks", id: "t1", op: "put", f: { boardId: "b_2", listId: "l_2" } }]);
    const events = await sent(t);
    expect(events.map((e) => e.type)).toEqual(["task.created", "task.moved", "task.updated"]);
    expect(Object.keys(events[0]).sort()).toEqual(["actor", "created_at", "data", "hook", "id", "source", "type", "version", "workspace_id"]);
    expect(events[0].version < events[1].version && events[1].version < events[2].version).toBe(true);
  });
});

describe("boards from a template", () => {
  test("makes what New board makes in the app, once per key, and finds it by reference", async () => {
    const { t, dana, omar } = await setup();
    const call = await client(t, dana);
    const { templates } = (await call("GET", "/board-templates")).body;
    expect(templates.map((x: any) => x.id)).toEqual(["blank", "sprint", "design", "campaign", "general"]);
    const ask = { template: "campaign", name: " Acme launch ", reference: "client_8142", client_key: "k1" };
    const { status, body } = await call("POST", "/boards", ask);
    expect(status).toBe(201);
    expect(body).toMatchObject({ name: "Acme launch", private: false, reference: "client_8142", description: templates[3].description });
    expect(body.lists.map((l: any) => l.name)).toEqual(templates[3].lists);
    expect(body.labels.map((l: any) => l.name)).toEqual(templates[3].labels);
    const { tasks, row } = await t.run(async (ctx) => ({
      tasks: await ctx.db.query("tasks").withIndex("by_board", (q) => q.eq("boardId", body.id)).collect(),
      row: await ctx.db.query("boards").withIndex("by_cid", (q) => q.eq("cid", body.id)).unique(),
    }));
    expect(tasks.map((x) => x.title)).toEqual(templates[3].tasks);
    expect(tasks.map((x) => x.order)).toEqual([0, 1, 0]);
    expect(row).toMatchObject({ completionListId: body.lists.at(-1).id, creatorId: dana.userId });
    expect(row).not.toHaveProperty("reference"); // the apps' board record is unchanged

    expect((await call("POST", "/boards", ask)).body.id).toBe(body.id);
    const found = async (who: typeof call) => (await who("GET", "/boards?reference=client_8142")).body.boards.map((b: any) => [b.id, b.reference]);
    expect(await found(call)).toEqual([[body.id, "client_8142"]]);
    expect(await found(await client(t, omar))).toEqual([[body.id, "client_8142"]]);
    const all = (await call("GET", "/boards")).body.boards;
    expect(all).toHaveLength(3);
    expect(all.some((b: any) => "reference" in b)).toBe(false);
    await apply(dana, [{ c: "boards", id: body.id, op: "del" }]);
    expect(await t.run((ctx) => ctx.db.query("boardReferences").collect())).toEqual([]);
  });

  test("references stay in their workspace, and guests, read tokens and bad input are refused", async () => {
    const { t, dana, gus, other } = await setup();
    const call = await client(t, dana);
    const good = { template: "blank", name: "Acme", reference: 77, visibility: "private" };
    const made = (await call("POST", "/boards", good)).body;
    expect(made).toMatchObject({ reference: "77", private: true });
    const elsewhere = await client(t, other, "ws_b");
    expect((await elsewhere("GET", "/boards?reference=77")).body.boards).toEqual([]);
    expect((await elsewhere("GET", "/boards/" + made.id)).status).toBe(404);
    const guest = await client(t, gus);
    expect((await guest("POST", "/boards", good)).status).toBe(403);
    await apply(dana, [{ c: "boards", id: made.id, op: "put", f: { memberIds: [dana.userId, gus.userId] } }]);
    expect((await guest("GET", "/boards")).body.boards.map((b: any) => b.id)).toEqual([made.id]);
    expect((await guest("GET", "/boards?reference=77")).body.boards).toEqual([]);
    expect((await (await client(t, dana, "ws_a", "read"))("POST", "/boards", good)).status).toBe(403);
    for (const bad of [{ template: "nope" }, { name: "  " }, { visibility: "public" }, { reference: "x".repeat(201) }]) {
      expect((await call("POST", "/boards", { ...good, ...bad })).status).toBe(400);
    }
  });
});

describe("client approval", () => {
  const PRIVATE = ["SECRET-DESCRIPTION", "SECRET-COMMENT", "SECRET-FILE", "SECRET-ITEM", "SECRET-FIELD", "SECRET-NOTE", "777"];

  async function waiting() {
    const s = await setup();
    const call = await client(s.t, s.omar);
    await call("POST", "/webhooks", { url: "https://crossway.test/in", events: ["task.approval"] });
    await apply(s.dana, [
      task("t1", "b_a", "l_a", {
        title: "Homepage", description: "SECRET-DESCRIPTION", dueDate: "2027-01-08", estimate: 777, followers: [s.priya.userId], custom: { cf: "SECRET-FIELD" },
        checklists: [{ id: "cl", title: "SECRET-ITEM", items: [{ id: "ci", text: "SECRET-ITEM", done: false }] }],
        timeLogs: [log("l1", s.dana.userId, 777, { note: "SECRET-NOTE" })],
      }),
      { c: "comments", id: "c1", op: "put", f: { taskId: "t1", body: "SECRET-COMMENT" } },
    ]);
    await s.t.run(async (ctx) => {
      const t1 = await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", "t1")).unique();
      await ctx.db.patch(t1!._id, { attachments: [{ id: "f1", name: "SECRET-FILE.pdf" }] });
    });
    const put = (clientApproval: unknown, who: Person = s.dana, id = "t1") => apply(who, [{ c: "tasks", id, op: "put", f: { clientApproval } }]);
    const now = () => s.t.run(async (ctx) => (await ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", "t1")).unique())!.clientApproval);
    return { ...s, call, put, now };
  }

  test("asked in the app, answered by API: one event each, and the answer comes back as a comment", async () => {
    const { t, dana, omar, priya, call, put, now } = await waiting();
    await put({ id: "from-the-app", state: "waiting", message: " Please look ", requestedBy: "someone-else", requestedAt: 5 });
    const asked = (await now())!;
    expect(asked).toMatchObject({ state: "waiting", message: "Please look", requestedBy: dana.userId });
    expect(asked.id).not.toBe("from-the-app");
    expect(asked.requestedAt).toBeGreaterThan(5);

    const open = (await call("GET", "/approvals")).body;
    expect(open).toEqual({
      approvals: [{
        task: { id: "t1", key: "TSK-1", title: "Homepage", due_date: "2027-01-08" }, board: { id: "b_a", name: "Client work" },
        approval: { id: asked.id, state: "waiting", message: "Please look", requested_by: "Dana", requested_at: expect.any(String), answered_by: null, answered_at: null },
      }],
      next_cursor: null,
    });

    const answer = { approval: asked.id, answer: "changes_requested", name: "Jo  Client", comment: "Bigger logo" };
    const first = await call("POST", "/tasks/TSK-1/approval/answer", answer);
    expect(first.status).toBe(200);
    expect(first.body.approval).toMatchObject({ state: "changes_requested", answered_by: "Jo Client" });
    // Sent again after a lost response: the same answer, no second comment.
    expect((await call("POST", "/tasks/t1/approval/answer", answer)).body).toEqual(first.body);
    expect((await call("POST", "/tasks/t1/approval/answer", { ...answer, answer: "approved" })).status).toBe(409);
    const { comments, notes } = await t.run(async (ctx) => ({
      comments: (await ctx.db.query("comments").withIndex("by_task", (q) => q.eq("taskId", "t1")).collect()).map((c) => c.body),
      notes: (await ctx.db.query("notifications").collect()).map((n) => n.userId).sort(),
    }));
    expect(comments).toEqual(["SECRET-COMMENT", "Jo Client (client) asked for changes.\n\nBigger logo"]);
    expect(notes).toEqual([dana.userId, priya.userId].sort());
    expect((await call("GET", "/approvals")).body.approvals).toEqual([]);

    const events = await sent(t);
    expect(events.map((e) => [e.type, e.data.approval.state])).toEqual([["task.approval", "waiting"], ["task.approval", "changes_requested"]]);
    expect(events[1].version).toBeGreaterThan(events[0].version);
    expect(events[1].actor.id).toBe(omar.userId);
    for (const said of [events, open, first.body]) for (const x of PRIVATE) expect(JSON.stringify(said)).not.toContain(x);
    expect(Object.keys(events[1].data).sort()).toEqual(["approval", "board", "task"]);
  });

  test("the owner of the key hears about the answer too", async () => {
    const { t, omar, call } = await waiting();
    const { status, body } = await call("POST", "/tasks/t1/approval", { message: "Ready" });
    expect(status).toBe(201);
    expect((await call("POST", "/tasks/t1/approval", {})).status).toBe(409);
    await call("POST", "/tasks/t1/approval/answer", { approval: body.approval.id, answer: "approved" });
    const notes = await t.run((ctx) => ctx.db.query("notifications").collect());
    expect(notes.find((n) => n.userId === omar.userId)).toMatchObject({ read: false, text: "passed on the client’s approval of" });
  });

  test("withdrawing, trashing and asking again: an old request can't be answered", async () => {
    const { t, dana, call, put, now } = await waiting();
    await put({ state: "waiting", message: "" });
    const first = (await now())!.id;
    expect((await call("DELETE", "/tasks/t1/approval")).body).toEqual({ ok: true });
    expect((await call("DELETE", "/tasks/t1/approval")).body).toEqual({ ok: true });
    await put({ state: "waiting", message: "" });
    const second = (await now())!.id;
    expect((await call("POST", "/tasks/t1/approval/answer", { approval: first, answer: "approved" })).status).toBe(409);
    await apply(dana, [{ c: "tasks", id: "t1", op: "del" }]);
    await dana.as.mutation(api.platform.restore, { taskId: "t1" });
    expect(await now()).toBeNull();
    await put({ state: "waiting", message: "" });
    const third = (await now())!.id;
    await apply(dana, [{ c: "boards", id: "b_a", op: "del" }]);
    const states = (await sent(t)).map((e) => [e.data.approval.id, e.data.approval.state]);
    expect(states).toEqual([[first, "waiting"], [first, "cancelled"], [second, "waiting"], [second, "cancelled"], [third, "waiting"], [third, "cancelled"]]);
  });

  test("the app records an answer by hand, but can't invent or rewrite one", async () => {
    const { t, dana, put, now } = await waiting();
    await put({ id: "x", state: "approved", message: "", requestedBy: dana.userId, requestedAt: 1 });
    expect(await now()).toBeNull();
    await put({ state: "waiting", message: "m" });
    const asked = (await now())!;
    await put({ ...asked, id: "other", state: "approved" });
    expect((await now())!.state).toBe("waiting");
    await put({ ...asked, state: "approved", requestedBy: "x", requestedAt: 1 });
    expect(await now()).toMatchObject({ id: asked.id, state: "approved", requestedBy: dana.userId, requestedAt: asked.requestedAt });
    await put({ ...asked, state: "changes_requested" });
    expect((await now())!.state).toBe("approved");
    await put(null); // clearing an old answer says nothing
    expect((await sent(t)).map((e) => e.data.approval.state)).toEqual(["waiting", "approved"]);
    // A new or copied task never arrives waiting.
    await apply(dana, [task("t9", "b_a", "l_a", { clientApproval: { ...asked } })]);
    expect((await t.run((ctx) => ctx.db.query("tasks").withIndex("by_cid", (q) => q.eq("cid", "t9")).unique()))!.clientApproval).toBeUndefined();
    expect(await sent(t)).toHaveLength(2);
  });

  test("guests, read tokens, other workspaces and private boards are refused", async () => {
    const { t, dana, omar, gus, other, call, put, now } = await waiting();
    await apply(dana, [{ c: "boards", id: "b_a", op: "put", f: { memberIds: [dana.userId, gus.userId] } }]);
    await put({ state: "waiting", message: "" });
    const { id } = (await now())!;
    await expect(put(null, gus)).rejects.toThrow(/Guests/);
    const yes = { approval: id, answer: "approved" };
    const guest = await client(t, gus);
    expect((await guest("GET", "/approvals")).status).toBe(403);
    expect((await guest("POST", "/tasks/t1/approval/answer", yes)).status).toBe(403);
    expect((await (await client(t, dana, "ws_a", "read"))("POST", "/tasks/t1/approval/answer", yes)).status).toBe(403);
    const outside = await client(t, other, "ws_b");
    expect((await outside("GET", "/approvals")).body.approvals).toEqual([]);
    expect((await outside("POST", "/tasks/t1/approval/answer", yes)).status).toBe(404);
    expect((await call("POST", "/tasks/t1/approval/answer", { ...yes, answer: "maybe" })).status).toBe(400);
    expect((await now())!.state).toBe("waiting");
    // Moved to a board Omar can't see: for his webhook the request is over, and the board isn't named.
    await apply(dana, [{ c: "tasks", id: "t1", op: "put", f: { boardId: "b_secret", listId: "l_s" } }]);
    expect((await now())!.state).toBe("waiting");
    const last = (await sent(t)).at(-1);
    expect(last.data).toMatchObject({ board: { id: "b_a" }, approval: { id, state: "cancelled" } });
    expect(JSON.stringify(last)).not.toContain("Hiring");
    expect((await (await client(t, omar))("GET", "/approvals")).body.approvals).toEqual([]);
  });
});
