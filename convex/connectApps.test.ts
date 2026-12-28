// @vitest-environment edge-runtime
/// <reference types="vite/client" />
/* "Connect, Allow": another service gets REST API access without a pasted key, for one workspace. */
import { convexTest } from "convex-test";
import { afterEach, describe, expect, test, vi } from "vitest";
import rateLimiterTest from "@convex-dev/rate-limiter/test";
import mcpTest from "@convex-dev/mcp/test";
import presenceTest from "@convex-dev/presence/test";
import { api, components, internal } from "./_generated/api";
import schema from "./schema";

// Read when the modules load: where this backend and the web app live.
vi.hoisted(() => { process.env.CONVEX_SITE_URL = "https://api.taskeni.test"; process.env.APP_URL = "https://app.taskeni.test"; });

const modules = import.meta.glob("./**/*.ts");
/* eslint-disable @typescript-eslint/no-explicit-any -- response bodies are checked field by field */
function makeT() {
  const t = convexTest(schema, modules);
  rateLimiterTest.register(t);
  mcpTest.register(t);
  presenceTest.register(t);
  return t;
}
type T = ReturnType<typeof makeT>;
type Op = { c: string; id: string; op: "put" | "del"; f?: Record<string, unknown> };

async function person(t: T, name: string) {
  const { userId, sessionId } = await t.run(async (ctx) => {
    const userId = await ctx.db.insert("users", { name, email: name.toLowerCase() + "@taskeni.test" });
    return { userId, sessionId: await ctx.db.insert("authSessions", { userId, expirationTime: Date.now() + 86400e3 }) };
  });
  return { userId, as: t.withIdentity({ subject: `${userId}|${sessionId}` }) };
}
type Person = Awaited<ReturnType<typeof person>>;

const VERIFIER = "v".repeat(20) + "-0123456789_abcdefghijklmnop";
const BACK = "https://crossway.test/connected";
async function challenge(v: string) {
  const d = new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(v)));
  return btoa(String.fromCharCode(...d)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}
const form = (f: Record<string, string>) => ({ method: "POST", headers: { "Content-Type": "application/x-www-form-urlencoded" }, body: new URLSearchParams(f).toString() });

/** Dana owns two workspaces; Priya is a member of the first; Olive has her own. */
async function setup() {
  const t = makeT();
  const [dana, priya, olive] = [await person(t, "Dana"), await person(t, "Priya"), await person(t, "Olive")];
  const make = (who: Person, ws: string, name: string) => who.as.mutation(api.sync.apply, {
    ops: ([
      { c: "workspaces", id: ws, op: "put", f: { name, timezone: "UTC" } },
      { c: "boards", id: "b_" + ws, op: "put", f: { wsId: ws, name: name + " board", visibility: "workspace", memberIds: [who.userId], labels: [], listOrder: ["l_" + ws] } },
      { c: "lists", id: "l_" + ws, op: "put", f: { boardId: "b_" + ws, name: "To do", order: 0 } },
    ] satisfies Op[]) as never,
  });
  await make(dana, "ws_a", "Agency");
  await make(dana, "ws_b", "Side project");
  await make(olive, "ws_o", "Elsewhere");
  await t.run((ctx) => ctx.db.insert("members", { wsId: "ws_a", userId: priya.userId, role: "member", joinedAt: Date.now() }));
  const meta = (await (await t.fetch("/.well-known/oauth-protected-resource/api/v1")).json()) as { resource: string; authorization_servers: string[] };
  const server = (await (await t.fetch("/.well-known/oauth-authorization-server")).json()) as any;
  const path = (url: string) => new URL(url).pathname;
  const register = async (redirect_uris = [BACK], extra = {}) => {
    const res = await t.fetch(path(server.registration_endpoint), { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ client_name: "Crossway", redirect_uris, token_endpoint_auth_method: "none", ...extra }) });
    return { status: res.status, body: (await res.json()) as any };
  };
  const { client_id } = (await register()).body;
  const ask = async (over: Record<string, string | undefined> = {}) => {
    const q = { response_type: "code", client_id, redirect_uri: BACK, scope: "tasks:read tasks:write", state: "st&1", code_challenge: await challenge(VERIFIER), code_challenge_method: "S256", resource: meta.resource, ...over };
    const params = new URLSearchParams(Object.entries(q).filter((e): e is [string, string] => e[1] !== undefined));
    const res = await t.fetch(path(server.authorization_endpoint) + "?" + params, { redirect: "manual" });
    return { status: res.status, to: res.headers.get("location") };
  };
  const requestId = async (over = {}) => new URL((await ask(over)).to!).searchParams.get("request")!;
  const token = async (f: Record<string, string>) => {
    const res = await t.fetch(path(server.token_endpoint), form({ client_id, ...f }));
    return { status: res.status, body: (await res.json()) as any };
  };
  const swap = (code: string, over = {}) => token({ grant_type: "authorization_code", code, redirect_uri: BACK, code_verifier: VERIFIER, resource: meta.resource, ...over });
  const allow = async (who: Person, choice: { workspace?: string; write?: boolean } = {}, over = {}) => {
    const { redirectUrl } = await who.as.action(api.connectApps.authorize, { requestId: await requestId(over), approve: true, workspace: "ws_a", write: true, ...choice });
    return new URL(redirectUrl);
  };
  const connect = async (who: Person, choice = {}) => (await swap((await allow(who, choice)).searchParams.get("code")!)).body as { access_token: string; refresh_token: string; expires_in: number; scope: string };
  const call = async (bearer: string, method: string, p: string, body?: unknown) => {
    const res = await t.fetch("/api/v1" + p, { method, headers: { Authorization: "Bearer " + bearer, "Content-Type": "application/json" }, body: body ? JSON.stringify(body) : undefined });
    return { status: res.status, body: (await res.json()) as any };
  };
  return { t, dana, priya, olive, meta, server, path, register, ask, requestId, token, swap, allow, connect, call, client_id };
}

afterEach(() => { vi.useRealTimers(); });

describe("connecting", () => {
  test("Connect, choose a workspace, Allow: the access works like a key for that workspace", async () => {
    const s = await setup();
    expect(s.meta.resource).toMatch(/\/api\/v1$/);
    expect(s.meta.authorization_servers).toEqual([s.server.issuer]);
    const id = await s.requestId();
    expect(await s.dana.as.query(api.connectApps.getRequest, { requestId: id })).toMatchObject({
      status: "pending", clientName: "Crossway", redirectUri: BACK, write: true, workspaces: [{ id: "ws_a", name: "Agency" }, { id: "ws_b", name: "Side project" }],
    });
    expect(await s.t.query(api.connectApps.getRequest, { requestId: id })).toBeNull(); // signed out

    const back = await s.allow(s.dana, { workspace: "ws_b" });
    expect(back.origin + back.pathname).toBe(BACK);
    expect(back.searchParams.get("state")).toBe("st&1");
    expect(back.searchParams.get("iss")).toBe(s.server.issuer);
    const { status, body } = await s.swap(back.searchParams.get("code")!);
    expect(status).toBe(200);
    expect(body).toEqual({ access_token: expect.stringMatching(/^mcp_at_/), token_type: "Bearer", expires_in: 3600, refresh_token: expect.stringMatching(/^mcp_rt_/), scope: "tasks:read tasks:write" });

    expect((await s.call(body.access_token, "GET", "/me")).body).toMatchObject({ id: s.dana.userId, workspace: { id: "ws_b", name: "Side project" } });
    expect((await s.call(body.access_token, "GET", "/boards")).body.boards.map((b: any) => b.id)).toEqual(["b_ws_b"]);
    expect((await s.call(body.access_token, "GET", "/boards/b_ws_a")).status).toBe(404);
    expect((await s.call(body.access_token, "GET", "/time-entries")).body).toEqual({ entries: [], tasks: [], next_cursor: null });
    expect((await s.call(body.access_token, "GET", "/team")).status).toBe(200);
    expect((await s.call(body.access_token, "POST", "/boards", { template: "blank", name: "Acme", reference: "c1" })).status).toBe(201);
    // The same answers as a key made in Settings.
    const { token: key } = await s.dana.as.mutation(api.rest.createToken, { wsId: "ws_b", name: "k", scope: "write" });
    for (const p of ["/me", "/time-entries", "/boards?reference=c1"]) expect(await s.call(key, "GET", p)).toEqual(await s.call(body.access_token, "GET", p));
  });

  test("unticking write still connects, for reading only; asking only to read never gives more", async () => {
    const s = await setup();
    const read = await s.connect(s.dana, { write: false });
    expect(read.scope).toBe("tasks:read");
    for (const p of ["/me", "/time-entries", "/team", "/boards"]) expect((await s.call(read.access_token, "GET", p)).status).toBe(200);
    expect((await s.call(read.access_token, "POST", "/boards", { template: "blank", name: "x" })).status).toBe(403);
    const code = (await s.allow(s.dana, { write: true }, { scope: "tasks:read" })).searchParams.get("code")!;
    expect((await s.swap(code)).body.scope).toBe("tasks:read");
  });

  test("Cancel goes back with a refusal, and a request is settled once", async () => {
    const s = await setup();
    const requestId = await s.requestId();
    const { redirectUrl } = await s.dana.as.action(api.connectApps.authorize, { requestId, approve: false });
    expect(Object.fromEntries(new URL(redirectUrl).searchParams)).toEqual({ error: "access_denied", state: "st&1", iss: s.server.issuer });
    await expect(s.dana.as.action(api.connectApps.authorize, { requestId, approve: true, workspace: "ws_a" })).rejects.toThrow(/expired/);
    expect(await s.dana.as.query(api.connectApps.getRequest, { requestId })).toMatchObject({ status: "denied" });
  });

  test("only for a workspace the person is in, and not while they owe the two-step code", async () => {
    const s = await setup();
    const requestId = await s.requestId();
    const go = (who: Person, workspace?: string) => who.as.action(api.connectApps.authorize, { requestId, approve: true, workspace });
    await expect(go(s.dana, "ws_o")).rejects.toThrow(/workspace/);
    await expect(go(s.dana)).rejects.toThrow(/workspace/);
    await expect(s.t.action(api.connectApps.authorize, { requestId, approve: true, workspace: "ws_a" })).rejects.toThrow(/Sign in/);
    await s.t.run((ctx) => ctx.db.insert("userSecrets", { userId: s.dana.userId, totpSecret: "x" } as never));
    await expect(go(s.dana, "ws_a")).rejects.toThrow(/Sign in/);
    // The agents' Allow can't be used to skip the choice: what it gives has no workspace, so it opens nothing.
    const { redirectUrl } = await s.priya.as.action(api.mcp.authorize, { requestId, approve: true });
    const { body } = await s.swap(new URL(redirectUrl!).searchParams.get("code")!);
    expect((await s.call(body.access_token, "GET", "/me")).status).toBe(401);
  });

  test("registration and redirects are strict", async () => {
    const s = await setup();
    expect((await s.register(["http://localhost:5173/connected"])).status).toBe(201);
    for (const bad of ["http://crossway.test/connected", "javascript:alert(1)", BACK + "#x"]) expect((await s.register([bad])).status).toBe(400);
    expect((await s.register([BACK], { token_endpoint_auth_method: "client_secret_basic" })).status).toBe(400);
    // Not the registered address: an error page, never a redirect.
    expect(await s.ask({ redirect_uri: BACK + "/other" })).toMatchObject({ status: 400, to: null });
    expect(await s.ask({ client_id: "nobody" })).toMatchObject({ status: 400, to: null });
    const refused = async (over: Record<string, string | undefined>) => new URL((await s.ask(over)).to!).searchParams.get("error");
    expect(await refused({ code_challenge: undefined })).toBe("invalid_request");
    expect(await refused({ code_challenge_method: "plain" })).toBe("invalid_request");
    expect(await refused({ resource: "https://elsewhere.test/api/v1" })).toBe("invalid_target");
    expect(await refused({ scope: "tasks:read workspace:ws_o" })).toBe("invalid_scope");
  });
});

describe("codes and tokens", () => {
  test("a code works once, with its own verifier and address, for a minute", async () => {
    const s = await setup();
    const code = async () => (await s.allow(s.dana)).searchParams.get("code")!;
    expect((await s.swap(await code(), { code_verifier: "w".repeat(43) })).status).toBe(400);
    expect((await s.swap(await code(), { redirect_uri: "https://crossway.test/other" })).status).toBe(400);
    const good = await code();
    expect((await s.swap(good)).status).toBe(200);
    expect((await s.swap(good)).status).toBe(400);
    const late = await code();
    vi.useFakeTimers({ now: Date.now() + 5 * 60_000, toFake: ["Date"] });
    expect((await s.swap(late)).status).toBe(400);
  });

  test("access lasts an hour, renewing replaces both tokens, and an old one used again ends the connection", async () => {
    const start = Date.now();
    vi.useFakeTimers({ now: start, toFake: ["Date"] });
    const s = await setup();
    const one = await s.connect(s.dana);
    const renew = (refresh_token: string) => s.token({ grant_type: "refresh_token", refresh_token, resource: s.meta.resource });
    vi.setSystemTime(start + 61 * 60_000);
    expect((await s.call(one.access_token, "GET", "/me")).status).toBe(401);
    vi.setSystemTime(start + 29 * 86400e3);
    const two = (await renew(one.refresh_token)).body;
    expect(two).toMatchObject({ scope: "tasks:read tasks:write", expires_in: 3600 });
    vi.setSystemTime(start + 57 * 86400e3); // 28 days after that use
    const three = (await s.token({ grant_type: "refresh_token", refresh_token: two.refresh_token })).body; // `resource` is optional here
    expect(three.scope).toBe("tasks:read tasks:write");
    expect((await s.call(three.access_token, "GET", "/me")).body.workspace.id).toBe("ws_a");
    expect((await renew(two.refresh_token)).status).toBe(400);
    expect((await s.call(three.access_token, "GET", "/me")).status).toBe(401);
  });

  test("it ends when the service gives it back, the person disconnects, or they leave the workspace", async () => {
    const s = await setup();
    const works = async (x: { access_token: string }) => (await s.call(x.access_token, "GET", "/me")).status === 200;
    const [a, b, c, d] = [await s.connect(s.dana), await s.connect(s.dana), await s.connect(s.priya), await s.connect(s.dana)];
    expect((await s.t.fetch(s.path(s.server.revocation_endpoint), form({ token: a.refresh_token }))).status).toBe(200);
    expect(await works(a)).toBe(false);
    const rows = await s.dana.as.query(api.mcp.listConnections, {});
    expect(rows.map((r) => [r.name, r.workspace, r.scopes.join()])).toEqual([["Crossway", "Agency", "tasks:read,tasks:write"], ["Crossway", "Agency", "tasks:read,tasks:write"]]);
    await s.dana.as.mutation(api.mcp.revokeConnection, { id: rows[1].id });
    expect([await works(b), await works(d)]).toEqual([false, true]);
    expect((await s.call(d.access_token, "POST", "/token/revoke")).body).toEqual({ ok: true });
    expect(await works(d)).toBe(false);
    expect(await works(c)).toBe(true);
    await s.t.run(async (ctx) => {
      const m = await ctx.db.query("members").withIndex("by_ws_and_user", (q) => q.eq("wsId", "ws_a").eq("userId", s.priya.userId)).unique();
      await ctx.db.delete(m!._id);
    });
    expect(await works(c)).toBe(false);
  });

  test("agents' access and API access don't open each other's door, and nothing is kept readable", async () => {
    const s = await setup();
    const app = await s.connect(s.dana);
    const mcpCall = (bearer: string) => s.t.fetch("/mcp", { method: "POST", headers: { Authorization: "Bearer " + bearer, "Content-Type": "application/json", Accept: "application/json, text/event-stream" }, body: JSON.stringify({ jsonrpc: "2.0", id: 1, method: "tools/list" }) });
    expect((await mcpCall(app.access_token)).status).toBe(401);
    const { apiKey } = await s.dana.as.action(api.mcp.createApiKey, { name: "agent" });
    expect((await mcpCall(apiKey)).status).toBe(200);
    expect((await s.call(apiKey, "GET", "/me")).status).toBe(401);
    // An agent's own sign-in, with no `resource`, is as before.
    const requestId = await s.requestId({ resource: undefined });
    expect(await s.dana.as.query(api.connectApps.getRequest, { requestId })).toBeNull();
    const { redirectUrl } = await s.dana.as.action(api.mcp.authorize, { requestId, approve: true });
    const agent = (await s.token({ grant_type: "authorization_code", code: new URL(redirectUrl!).searchParams.get("code")!, redirect_uri: BACK, code_verifier: VERIFIER })).body;
    expect((await mcpCall(agent.access_token)).status).toBe(200);
    expect((await s.call(agent.access_token, "GET", "/me")).status).toBe(401);
    for (const secret of [app.refresh_token, app.access_token]) expect((await s.call(secret + "x", "GET", "/me")).status).toBe(401);
    expect((await s.call(app.refresh_token, "GET", "/me")).status).toBe(401);
    const kept = JSON.stringify([await s.t.query(components.mcp.grants.list, { userId: s.dana.userId }), await s.t.run((ctx) => ctx.db.query("connectRequests").collect()), await s.t.run((ctx) => ctx.db.query("auditLog").collect())]);
    expect(kept).not.toMatch(/mcp_(at|rt|ac)_/);
  });
});

describe("what a connected app can do", () => {
  test("its webhooks are its own, stop when it is disconnected, and make room", async () => {
    const s = await setup();
    const [one, two] = [await s.connect(s.dana), await s.connect(s.dana)];
    const made = await s.call(one.access_token, "POST", "/webhooks", { url: "https://crossway.test/in", events: ["task.created"] });
    expect(made.status).toBe(201);
    expect((await s.call(two.access_token, "GET", "/webhooks")).body.webhooks).toEqual([]);
    expect((await s.call(two.access_token, "DELETE", "/webhooks/" + made.body.id)).status).toBe(404);
    expect((await s.dana.as.query(api.webhooks.list, { wsId: "ws_a" })).hooks[0]).toMatchObject({ token: null, app: "Crossway" });
    const deliveries = async () => {
      await s.call(two.access_token, "POST", "/tasks", { board: "b_ws_a", title: "x" });
      return (await s.t.run((ctx) => ctx.db.query("webhookDeliveries").collect())).length;
    };
    expect(await deliveries()).toBe(1);
    await s.call(one.access_token, "POST", "/token/revoke");
    expect(await deliveries()).toBe(1);
    await s.call(two.access_token, "POST", "/webhooks", { url: "https://crossway.test/in2", events: ["task.created"] });
    expect((await s.t.run((ctx) => ctx.db.query("webhooks").collect())).map((h) => h.url)).toEqual(["https://crossway.test/in2"]);
    // Only owners and admins, as with a key.
    const member = await s.connect(s.priya);
    expect((await s.call(member.access_token, "POST", "/webhooks", { url: "https://x.test", events: ["task.created"] })).status).toBe(403);
  });

  test("push registrations and private 1:1 notes stay out of reach", async () => {
    const s = await setup();
    const app = await s.connect(s.dana);
    expect((await s.call(app.access_token, "GET", `/team/people/${s.priya.userId}/notes`)).status).toBe(403);
    expect((await s.call(app.access_token, "POST", "/devices/push", { token: "x" })).status).toBe(403);
  });

  test("old requests are cleared", async () => {
    const s = await setup();
    await s.requestId();
    vi.useFakeTimers({ now: Date.now() + 3600e3, toFake: ["Date"] });
    await s.t.mutation(internal.connectApps.prune, {});
    expect(await s.t.run((ctx) => ctx.db.query("connectRequests").collect())).toEqual([]);
  });
});
