// @vitest-environment edge-runtime
/// <reference types="vite/client" />
import { convexTest } from "convex-test";
import { describe, expect, test, vi } from "vitest";
import rateLimiterTest from "@convex-dev/rate-limiter/test";
import mcpTest from "@convex-dev/mcp/test";
import presenceTest from "@convex-dev/presence/test";
import { McpServer } from "@convex-dev/mcp";
import { components } from "./_generated/api";
import type { Id } from "./_generated/dataModel";
import schema from "./schema";

// The custom domain in front of the deployment's own …convex.site host, set before ./mcp loads.
const PUBLIC = "https://mcp.taskeni.app";
const CONVEX = "https://intent-heron-742.convex.site";
vi.hoisted(() => {
  process.env.PUBLIC_SITE_URL = "https://mcp.taskeni.app/";
  process.env.CONVEX_SITE_URL = "https://intent-heron-742.convex.site";
});

const modules = import.meta.glob("./**/*.ts");

function makeT() {
  const t = convexTest(schema, modules);
  rateLimiterTest.register(t);
  mcpTest.register(t);
  presenceTest.register(t);
  return t;
}

// mintApiKey is private in the types; the app reaches it through mcp.api().createApiKey.
type Minter = { mintApiKey(ctx: unknown, userId: Id<"users">, args: { name: string }): Promise<{ apiKey: string; url: string }> };
const mint = (server: unknown, ctx: unknown, userId: Id<"users">, name: string) => (server as Minter).mintApiKey(ctx, userId, { name });

const list = (key?: string) => ({
  method: "POST",
  headers: { "Content-Type": "application/json", Accept: "application/json, text/event-stream", ...(key ? { Authorization: `Bearer ${key}` } : {}) },
  body: JSON.stringify({ jsonrpc: "2.0", id: 1, method: "tools/list", params: {} }),
});

describe("public site URL", () => {
  test("OAuth discovery reports the custom domain", async () => {
    const t = makeT();
    const prm = await (await t.fetch("/.well-known/oauth-protected-resource/mcp")).json();
    expect(prm.resource).toBe(`${PUBLIC}/mcp`);
    expect(prm.authorization_servers).toEqual([PUBLIC]);
    expect(await (await t.fetch("/.well-known/oauth-protected-resource")).json()).toEqual(prm);

    const asm = await (await t.fetch("/.well-known/oauth-authorization-server")).json();
    expect(asm.issuer).toBe(PUBLIC);
    for (const k of ["authorization_endpoint", "token_endpoint", "registration_endpoint", "revocation_endpoint"]) {
      expect(asm[k]).toMatch(new RegExp(`^${PUBLIC}/mcp/oauth/`));
    }

    const res = await t.fetch("/mcp", list());
    expect(res.status).toBe(401);
    expect(res.headers.get("WWW-Authenticate")).toContain(`resource_metadata="${PUBLIC}/.well-known/oauth-protected-resource/mcp"`);
  });

  test("new API keys are for the custom domain; keys made on the convex.site URL keep working", async () => {
    const t = makeT();
    const { mcp } = await import("./mcp");
    const userId = await t.run((ctx) => ctx.db.insert("users", { name: "Ada", email: "ada@taskeni.test" }));
    const legacyServer = new McpServer<Id<"users">>(components.mcp, { name: "taskeni", version: "1.0.0", consentUrl: "https://app.taskeni.app/connect", siteUrl: CONVEX, tools: {} });
    const otherServer = new McpServer<Id<"users">>(components.mcp, { name: "taskeni", version: "1.0.0", consentUrl: "https://app.taskeni.app/connect", siteUrl: "https://elsewhere.example", tools: {} });
    const fresh = await t.run((ctx) => mint(mcp, ctx, userId, "new"));
    const legacy = await t.run((ctx) => mint(legacyServer, ctx, userId, "old"));
    const other = await t.run((ctx) => mint(otherServer, ctx, userId, "other"));
    expect(fresh.url).toBe(`${PUBLIC}/mcp`);

    expect((await t.fetch("/mcp", list(fresh.apiKey))).status).toBe(200);
    expect((await t.fetch("/mcp", list(legacy.apiKey))).status).toBe(200);
    expect((await t.fetch("/mcp", list(other.apiKey))).status).toBe(401);
  });
});
