import { McpServer } from "@convex-dev/mcp";
import { ConvexError, v } from "convex/values";
import { httpRouter, type HttpRouter } from "convex/server";
import { action, httpAction, internalMutation, internalQuery, query } from "./_generated/server";
import type { ActionCtx, QueryCtx } from "./_generated/server";
import { components, internal } from "./_generated/api";
import type { Id } from "./_generated/dataModel";
import { appUrl } from "./lib/email";
import { publicSiteUrl } from "./lib/site";
import { randomToken, sha256Hex } from "./lib/random";
import { audit } from "./lib/audit";
import { getViewer, roleIn, workspaceByCid } from "./lib/viewer";
import { API_SCOPES, grantAccess, workspaceScope } from "./lib/connectedApps";
import { mcp } from "./mcp";

/*
 * "Connect, Allow" for other services (Crossway first): a person presses Connect there, picks a
 * workspace on our /connect page and presses Allow, and the service gets a token for the REST API
 * (docs/API.md) instead of a pasted tk_ key.
 *
 * It is the OAuth server agents already use (convex/mcp.ts, the @convex-dev/mcp component: PKCE,
 * one-time codes, rotating refresh tokens, only hashes stored), at the same addresses. The `resource`
 * says what the access is for: <site>/mcp is agents, and <site>/api/v1 is the REST API. Each side
 * refuses the other's tokens.
 *
 * The component knows nothing about workspaces, so the one chosen is kept in the grant's scopes as
 * "workspace:<id>". Nobody can ask for that scope: it is only added here, after the person chose.
 */

const connect = new McpServer<Id<"users">>(components.mcp, {
  name: "taskeni-api", title: "Taskeni", version: "1.0.0", path: "/api/v1", siteUrl: publicSiteUrl(), consentUrl: appUrl("/connect"),
  scopes: API_SCOPES, tools: {}, deviceFlow: false,
});

/** The `resource` for REST API access. */
export const apiResource = () => connect.resource;

/* ───────── addresses ───────── */

type RawHandler = (ctx: ActionCtx, request: Request) => Promise<Response>;
const rawRoutes = (server: { registerRoutes(http: HttpRouter): void }) => {
  const own = httpRouter();
  server.registerRoutes(own);
  return own.getRoutes().map(([path, method, handler]) => ({ path, method, run: (handler as unknown as { _handler: RawHandler })._handler }));
};
const forApi = (params: URLSearchParams) => (params.get("resource") ?? "").replace(/\/+$/, "") === connect.resource;

/** The agents' routes, with authorize and token also answering for the REST API. */
export function registerConnectRoutes(http: HttpRouter) {
  const api = rawRoutes(connect);
  const apiRoute = (path: string) => api.find((r) => r.path === path && r.method !== "OPTIONS")!.run;
  const apiAuthorize = apiRoute("/api/v1/oauth/authorize");
  const apiToken = apiRoute("/api/v1/oauth/token");
  for (const { path, method, run } of rawRoutes(mcp)) {
    let handler = run;
    if (path === "/mcp/oauth/authorize") {
      handler = async (ctx, req) => {
        const q = new URL(req.url).searchParams;
        if (!forApi(q)) return await run(ctx, req);
        const res = await apiAuthorize(ctx, req);
        const to = res.headers.get("location") ?? "";
        const requestId = to.startsWith(appUrl("/connect") + "?") ? new URL(to).searchParams.get("request") : null;
        // What the component doesn't give back and the Allow page needs to finish (see decide).
        if (requestId) await ctx.runMutation(internal.connectApps.remember, { requestId, codeChallenge: q.get("code_challenge")!, state: q.get("state") ?? undefined });
        return res;
      };
    } else if (path === "/mcp/oauth/token" && method === "POST") {
      handler = async (ctx, req) => {
        const body = await req.text();
        const again = new Request(req.url, { method: "POST", headers: req.headers, body });
        return withoutWorkspaceScope(await (forApi(new URLSearchParams(body)) ? apiToken : run)(ctx, again));
      };
    }
    http.route({ path, method, handler: httpAction(handler) });
  }
  const described = "/.well-known/oauth-protected-resource/api/v1";
  for (const r of api) if (r.path === described) http.route({ path: described, method: r.method, handler: httpAction(r.run) });
}

/** The workspace scope is ours alone: the answer lists the scopes the service can ask for. */
async function withoutWorkspaceScope(res: Response) {
  if (!res.ok || !res.headers.get("content-type")?.includes("application/json")) return res;
  const body = (await res.json()) as { scope?: string };
  if (body.scope) body.scope = body.scope.split(" ").filter((s) => !s.startsWith("workspace:")).join(" ");
  return new Response(JSON.stringify(body), { status: res.status, headers: res.headers });
}

/* ───────── the Allow page (src/app/(app)/connect) ───────── */

const KEEP_MS = 15 * 60_000; // a little longer than the component keeps the request
const EXPIRED = "This request has expired. Press Connect again in the other app.";

export const remember = internalMutation({
  args: { requestId: v.string(), codeChallenge: v.string(), state: v.optional(v.string()) },
  handler: async (ctx, a) => {
    await ctx.db.insert("connectRequests", { ...a, expiresAt: Date.now() + KEEP_MS });
    return null;
  },
});

const remembered = (ctx: QueryCtx, requestId: string) => ctx.db.query("connectRequests").withIndex("by_requestId", (q) => q.eq("requestId", requestId)).unique();

/** A service's request, with the workspaces I can choose from; null when it isn't one (an agent's, or expired). */
export const getRequest = query({
  args: { requestId: v.string() },
  handler: async (ctx, { requestId }) => {
    const viewer = await getViewer(ctx);
    if (!viewer || viewer.mfaLocked) return null;
    const row = await remembered(ctx, requestId);
    if (!row) return null;
    const request = await ctx.runQuery(components.mcp.oauth.getAuthRequest, { requestId });
    if (!request) return { status: "expired" as const };
    const workspaces: { id: string; name: string }[] = [];
    for (const m of await ctx.db.query("members").withIndex("by_user", (q) => q.eq("userId", viewer.userId)).take(200)) {
      const ws = await workspaceByCid(ctx, m.wsId);
      if (ws) workspaces.push({ id: ws.cid, name: ws.name });
    }
    return {
      status: row.decided ?? request.status,
      clientName: request.clientName ?? "An app",
      redirectUri: request.redirectUri ?? "",
      write: request.scopes.includes("tasks:write"),
      descriptions: { read: API_SCOPES["tasks:read"], write: API_SCOPES["tasks:write"] },
      workspaces,
      currentWorkspaceId: viewer.user.currentWorkspaceId ?? null,
    };
  },
});

/** Allow or Cancel. Returns where to send the browser: back to the service, with a code or a refusal. */
export const authorize = action({
  args: { requestId: v.string(), approve: v.boolean(), workspace: v.optional(v.string()), write: v.optional(v.boolean()) },
  handler: async (ctx, a): Promise<{ redirectUrl: string }> => {
    const code = "mcp_ac_" + randomToken(32);
    const to: { redirectUri: string; state?: string } = await ctx.runMutation(internal.connectApps.decide, {
      ...a, newRequestId: "mcp_req_" + randomToken(16), codeHash: await sha256Hex(code),
    });
    const url = new URL(to.redirectUri);
    if (a.approve) url.searchParams.set("code", code);
    else url.searchParams.set("error", "access_denied");
    if (to.state !== undefined) url.searchParams.set("state", to.state);
    url.searchParams.set("iss", connect.issuer);
    return { redirectUrl: url.toString() };
  },
});

/**
 * Approving can't change a request in the component, so Allow makes a second one that holds what the
 * person chose (the workspace, and write only if left ticked), approves that and closes the first.
 * All in one transaction.
 */
export const decide = internalMutation({
  args: { requestId: v.string(), approve: v.boolean(), workspace: v.optional(v.string()), write: v.optional(v.boolean()), newRequestId: v.string(), codeHash: v.string() },
  handler: async (ctx, a) => {
    const viewer = await getViewer(ctx);
    if (!viewer || viewer.mfaLocked) throw new ConvexError("Sign in to continue.");
    const { userId } = viewer;
    const row = await remembered(ctx, a.requestId);
    const request = row && !row.decided ? await ctx.runQuery(components.mcp.oauth.getAuthRequest, { requestId: a.requestId }) : null;
    if (!row || !request || request.status !== "pending" || !request.redirectUri) throw new ConvexError(EXPIRED);
    const settle = (requestId: string, approved: boolean) => ctx.runMutation(components.mcp.oauth.decideAuthRequest, {
      requestId, userId, approved, ...(approved ? { codeHash: a.codeHash } : {}), codeTtlMs: 60_000,
    });
    if (a.approve) {
      const wsId = a.workspace ?? "";
      if (!(await roleIn(ctx, wsId, userId))) throw new ConvexError("Choose a workspace you belong to.");
      const write = !!a.write && request.scopes.includes("tasks:write");
      const made = await ctx.runMutation(components.mcp.oauth.createAuthRequest, {
        requestId: a.newRequestId, clientId: request.clientId, redirectUri: request.redirectUri, codeChallenge: row.codeChallenge, state: row.state,
        scopes: ["tasks:read", ...(write ? ["tasks:write"] : []), workspaceScope(wsId)], resource: connect.resource, ttlMs: 60_000,
      });
      if (!made.ok) throw new ConvexError("Too many requests. Try again in a minute.");
      await settle(a.newRequestId, true);
      await audit(ctx, { wsId, actorId: userId, action: "api_token.created", targetName: request.clientName ?? "An app", meta: { scope: write ? "write" : "read", connected: true } });
    }
    await settle(a.requestId, false);
    await ctx.db.patch(row._id, { decided: a.approve ? "approved" : "denied" });
    return { redirectUri: request.redirectUri, state: row.state };
  },
});

export const prune = internalMutation({
  args: {},
  handler: async (ctx) => {
    for (const r of await ctx.db.query("connectRequests").withIndex("by_expiresAt", (q) => q.lt("expiresAt", Date.now())).take(1000)) await ctx.db.delete(r._id);
    return null;
  },
});

/* ───────── using the access (convex/rest.ts) ───────── */

/** Who an access token acts for on the REST API, or null. `now` keeps an expired token from being answered from cache. */
export const authenticate = internalQuery({
  args: { hash: v.string(), now: v.number() },
  handler: async (ctx, { hash, now }) => {
    const info = await ctx.runQuery(components.mcp.tokens.verify, { hash, now });
    // Agents' tokens and keys are for /mcp, not for here.
    if (!info || info.kind !== "access" || info.resource !== connect.resource) return null;
    const access = grantAccess(info.scopes);
    const userId = ctx.db.normalizeId("users", info.userId);
    const user = userId && (await ctx.db.get(userId));
    if (!access || !user || user.deleted || user.suspendedAt || !(await roleIn(ctx, access.wsId, user._id))) return null;
    return { grantId: info.grantId as string, userId: user._id, ...access, stale: info.stale };
  },
});
