// @vitest-environment edge-runtime
/// <reference types="vite/client" />
import { convexTest } from "convex-test";
import { afterEach, beforeEach, describe, expect, test, vi } from "vitest";
import rateLimiterTest from "@convex-dev/rate-limiter/test";
import mcpTest from "@convex-dev/mcp/test";
import presenceTest from "@convex-dev/presence/test";
import { exportJWK, generateKeyPair, SignJWT } from "jose";
import { api } from "./_generated/api";
import type { Id } from "./_generated/dataModel";
import schema from "./schema";

/*
 * What a linked phone, tablet or computer can still do after its owner changes the password, resets
 * it by email, signs out everywhere or disconnects it, after an admin signs the person out, and after
 * Google or Apple sign-in takes over an account whose email was never confirmed. Sign-ins go through Convex Auth itself (auth:signIn), as the
 * apps' do: a device token is only dead when it can't be traded for a new session.
 */

const modules = import.meta.glob("./**/*.ts");
const PASSWORD = "first-pass-1";
const NEXT = "second-pass-2";

function makeT() {
  const t = convexTest(schema, modules);
  rateLimiterTest.register(t);
  mcpTest.register(t);
  presenceTest.register(t);
  return t;
}
type T = ReturnType<typeof makeT>;

/** A client signed in with the session a JWT names. */
function clientFor(t: T, jwt: string) {
  const payload = jwt.split(".")[1].replace(/-/g, "+").replace(/_/g, "/");
  const subject = (JSON.parse(atob(payload)) as { sub: string }).sub;
  const [userId, sessionId] = subject.split("|") as [Id<"users">, Id<"authSessions">];
  return { userId, sessionId, as: t.withIdentity({ subject }) };
}

async function passwordSignIn(t: T, params: Record<string, string>) {
  const r = await t.action(api.auth.signIn, { provider: "password", params });
  if (!r.tokens) throw new Error("not signed in");
  return clientFor(t, r.tokens.token);
}

/** A person signed in on the web, with a workspace and a personal API token. */
async function signUp(t: T, name: string) {
  const email = `${name.toLowerCase()}@taskeni.test`;
  const web = await passwordSignIn(t, { flow: "signUp", email, password: PASSWORD, name });
  const wsId = "ws_" + name.toLowerCase();
  await web.as.mutation(api.sync.apply, { ops: [{ c: "workspaces", id: wsId, op: "put", f: { name, timezone: "UTC" } }] as never });
  const { token: apiToken } = await web.as.mutation(api.rest.createToken, { wsId, name: "Script", scope: "write" });
  return { ...web, email, wsId, apiToken };
}
type Person = Awaited<ReturnType<typeof signUp>>;

const link = async (who: Person, deviceId: string, platform: "ios" | "macos" | "android" = "ios") =>
  (await who.as.mutation(api.devices.link, { wsId: who.wsId, deviceId, deviceName: deviceId, platform })).token;

/** The app trades its device token for a session, as it does on launch. Null: the token is refused. */
async function openApp(t: T, token: string) {
  const r = await t.action(api.auth.signIn, { provider: "device", params: { token } });
  if (!r.tokens) return null;
  const app = clientFor(t, r.tokens.token);
  await app.as.mutation(api.devices.confirmDeviceSession, { token });
  return app;
}
const canSignIn = async (t: T, token: string) => (await openApp(t, token)) !== null;
const restStatus = async (t: T, token: string) => (await t.fetch("/api/v1/me", { headers: { Authorization: `Bearer ${token}` } })).status;
const sessionExists = (t: T, id: Id<"authSessions">) => t.run(async (ctx) => (await ctx.db.get(id)) !== null);
const pushTokens = (t: T) => t.run(async (ctx) => (await ctx.db.query("apnsDevices").collect()).map((d) => d.token));

async function registerPush(t: T, token: string, apns: string) {
  const res = await t.fetch("/api/v1/devices/push", {
    method: "POST", headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
    body: JSON.stringify({ platform: "ios", token: apns, environment: "sandbox", bundleId: "app.taskeni.ios" }),
  });
  expect(res.status).toBe(200);
}

/** Apple's signing key, one for the whole file: the app caches the public keys it fetches. */
const appleKey = generateKeyPair("RS256");

/** Sign in with Apple from the iPhone's own sheet, by someone Apple says owns `email`. */
async function appleSignIn(t: T, email: string, sub = "apple-user-1") {
  const nonce = "nonce-nonce-nonce-1";
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(nonce));
  const hashed = Array.from(new Uint8Array(digest), (b) => b.toString(16).padStart(2, "0")).join("");
  const identityToken = await new SignJWT({ email, email_verified: true, nonce: hashed })
    .setProtectedHeader({ alg: "RS256", kid: "apple-1" }).setIssuer("https://appleid.apple.com").setAudience("app.taskeni.ios")
    .setSubject(sub).setIssuedAt().setExpirationTime("5m").sign((await appleKey).privateKey);
  const r = await t.action(api.auth.signIn, { provider: "apple-native", params: { identityToken, nonce } });
  if (!r.tokens) throw new Error("not signed in");
  return clientFor(t, r.tokens.token);
}

/** An admin: on ADMIN_EMAILS, with two-step verification on and passed for this session. */
async function signUpAdmin(t: T) {
  const boss = await signUp(t, "Admin");
  await t.run(async (ctx) => {
    const secrets = await ctx.db.query("userSecrets").withIndex("by_user", (q) => q.eq("userId", boss.userId)).first();
    const on = { totpSecret: "JBSWY3DPEHPK3PXP", totpEnabledAt: Date.now() };
    if (secrets) await ctx.db.patch(secrets._id, on);
    else await ctx.db.insert("userSecrets", { userId: boss.userId, ...on });
    await ctx.db.insert("sessionMfa", { sessionId: boss.sessionId, verifiedAt: Date.now() });
  });
  return boss;
}

let resetCode = "";
beforeEach(async () => {
  const pair = await crypto.subtle.generateKey({ name: "RSASSA-PKCS1-v1_5", modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: "SHA-256" }, true, ["sign", "verify"]);
  const der = new Uint8Array(await crypto.subtle.exportKey("pkcs8", pair.privateKey));
  vi.stubEnv("JWT_PRIVATE_KEY", `-----BEGIN PRIVATE KEY-----\n${btoa(String.fromCharCode(...der))}\n-----END PRIVATE KEY-----`);
  vi.stubEnv("CONVEX_SITE_URL", "https://taskeni.test");
  vi.stubEnv("SITE_URL", "https://taskeni.test");
  vi.stubEnv("RESEND_API_KEY", "re_test");
  vi.stubEnv("ADMIN_EMAILS", "admin@taskeni.test");
  resetCode = "";
  const appleJwk = { ...(await exportJWK((await appleKey).publicKey)), kid: "apple-1", alg: "RS256", use: "sig" };
  // Apple: its public keys. Resend: accept every message, and keep the code from the reset email.
  vi.stubGlobal("fetch", async (url: string | URL, init?: RequestInit) => {
    if (String(url) === "https://appleid.apple.com/auth/keys") return new Response(JSON.stringify({ keys: [appleJwk] }), { status: 200 });
    const { text } = JSON.parse(String(init?.body ?? "{}")) as { text?: string };
    resetCode = /\b\d{8}\b/.exec(text ?? "")?.[0] ?? resetCode;
    return new Response(JSON.stringify({ id: "email_1" }), { status: 200 });
  });
});
afterEach(() => {
  vi.unstubAllGlobals();
  vi.unstubAllEnvs();
});

describe("changing the password", () => {
  test("on the web, linked devices can't sign in again and stop getting notifications", async () => {
    const t = makeT();
    const dana = await signUp(t, "Dana");
    const phone = await link(dana, "phone-0001");
    const app = (await openApp(t, phone))!;
    await registerPush(t, phone, "a".repeat(64));

    await dana.as.action(api.account.changePassword, { current: PASSWORD, next: NEXT });

    expect(await canSignIn(t, phone)).toBe(false);
    expect(await restStatus(t, phone)).toBe(401);
    expect(await sessionExists(t, app.sessionId)).toBe(false);
    expect(await pushTokens(t)).toEqual([]);
    expect(await sessionExists(t, dana.sessionId)).toBe(true);
  });

  test("in the phone app, that phone stays signed in and the other devices don't", async () => {
    const t = makeT();
    const dana = await signUp(t, "Dana");
    const phone = await link(dana, "phone-0001");
    const mac = await link(dana, "mac-00001", "macos");
    const app = (await openApp(t, phone))!;
    await registerPush(t, phone, "a".repeat(64));
    await registerPush(t, mac, "b".repeat(64));

    await app.as.action(api.account.changePassword, { current: PASSWORD, next: NEXT });

    expect(await canSignIn(t, mac)).toBe(false);
    expect(await sessionExists(t, app.sessionId)).toBe(true);
    expect(await canSignIn(t, phone)).toBe(true);
    expect(await restStatus(t, phone)).toBe(200);
    expect(await pushTokens(t)).toEqual(["a".repeat(64)]);
  });

  test("in the Mac app's window, a web session that names its device, that Mac stays linked", async () => {
    const t = makeT();
    const dana = await signUp(t, "Dana");
    const mac = await link(dana, "mac-00001", "macos");
    const phone = await link(dana, "phone-0001");

    await dana.as.action(api.account.changePassword, { current: PASSWORD, next: NEXT, deviceId: "mac-00001" });

    expect(await canSignIn(t, phone)).toBe(false);
    expect(await restStatus(t, mac)).toBe(200);
  });

  test("personal API tokens and other people's devices are left alone", async () => {
    const t = makeT();
    const dana = await signUp(t, "Dana");
    const priya = await signUp(t, "Priya");
    const priyasPhone = await link(priya, "phone-0002");

    await dana.as.action(api.account.changePassword, { current: PASSWORD, next: NEXT });

    expect(await restStatus(t, dana.apiToken)).toBe(200);
    expect(await canSignIn(t, priyasPhone)).toBe(true);
  });

  test("a wrong current password disconnects nothing", async () => {
    const t = makeT();
    const dana = await signUp(t, "Dana");
    const phone = await link(dana, "phone-0001");
    await expect(dana.as.action(api.account.changePassword, { current: "nope-nope-1", next: NEXT })).rejects.toThrow(/current password/);
    expect(await canSignIn(t, phone)).toBe(true);
  });

  test("a device linked after hundreds of earlier links is still found", async () => {
    const t = makeT();
    const dana = await signUp(t, "Dana");
    await t.run(async (ctx) => {
      for (let i = 0; i < 250; i++) {
        await ctx.db.insert("apiTokens", { userId: dana.userId, wsId: dana.wsId, name: "Old", hash: "old" + i, prefix: "tk_old", scope: "write", createdAt: 1, revokedAt: 2, deviceId: "phone-0001", platform: "ios" });
      }
    });
    const phone = await link(dana, "phone-0001");
    await dana.as.action(api.account.changePassword, { current: PASSWORD, next: NEXT });
    expect(await canSignIn(t, phone)).toBe(false);
  });
});

describe("signing out everywhere", () => {
  test("on the web, every linked device is disconnected and personal API tokens keep working", async () => {
    const t = makeT();
    const dana = await signUp(t, "Dana");
    const phone = await link(dana, "phone-0001");
    const mac = await link(dana, "mac-00001", "macos");
    const app = (await openApp(t, phone))!;
    await registerPush(t, phone, "a".repeat(64));

    await dana.as.action(api.account.signOutOtherSessions, {});

    expect(await canSignIn(t, phone)).toBe(false);
    expect(await canSignIn(t, mac)).toBe(false);
    expect(await sessionExists(t, app.sessionId)).toBe(false);
    expect(await pushTokens(t)).toEqual([]);
    expect(await restStatus(t, dana.apiToken)).toBe(200);
  });

  test("in a phone app, the others go first; the phone then ends its own link", async () => {
    const t = makeT();
    const dana = await signUp(t, "Dana");
    const phone = await link(dana, "phone-0001");
    const tablet = await link(dana, "tablet-001", "android");
    const app = (await openApp(t, phone))!;

    await app.as.action(api.account.signOutOtherSessions, {});
    expect(await canSignIn(t, tablet)).toBe(false);
    expect(await sessionExists(t, dana.sessionId)).toBe(false);
    expect(await sessionExists(t, app.sessionId)).toBe(true);
    expect(await canSignIn(t, phone)).toBe(true);

    // AppModel.signOut (iOS) and Unlink: the app revokes its own token.
    await t.fetch("/api/v1/token/revoke", { method: "POST", headers: { Authorization: `Bearer ${phone}` } });
    expect(await canSignIn(t, phone)).toBe(false);
    expect(await sessionExists(t, app.sessionId)).toBe(false);
  });
});

describe("resetting the password by email", () => {
  test("disconnects every linked device; the new session and personal API tokens stay", async () => {
    const t = makeT();
    const dana = await signUp(t, "Dana");
    const phone = await link(dana, "phone-0001");
    const app = (await openApp(t, phone))!;
    await registerPush(t, phone, "a".repeat(64));

    await t.action(api.auth.signIn, { provider: "password", params: { flow: "reset", email: dana.email } });
    expect(resetCode).toMatch(/^\d{8}$/);
    await expect(passwordSignIn(t, { flow: "reset-verification", email: dana.email, code: "00000000", newPassword: NEXT })).rejects.toThrow();
    expect(await canSignIn(t, phone)).toBe(true);

    const fresh = await passwordSignIn(t, { flow: "reset-verification", email: dana.email, code: resetCode, newPassword: NEXT });

    expect(await canSignIn(t, phone)).toBe(false);
    expect(await sessionExists(t, app.sessionId)).toBe(false);
    expect(await pushTokens(t)).toEqual([]);
    expect(await sessionExists(t, fresh.sessionId)).toBe(true);
    expect(await restStatus(t, dana.apiToken)).toBe(200);
  });
});

describe("an admin signing someone out everywhere", () => {
  test("disconnects their linked devices; their API tokens and other people's devices stay", async () => {
    const t = makeT();
    const boss = await signUpAdmin(t);
    const dana = await signUp(t, "Dana");
    const priya = await signUp(t, "Priya");
    const phone = await link(dana, "phone-0001");
    const priyasPhone = await link(priya, "phone-0002");
    const app = (await openApp(t, phone))!;
    await registerPush(t, phone, "a".repeat(64));

    // Sessions: Dana's on the web and the phone app's.
    expect(await boss.as.mutation(api.admin.users.signOutEverywhere, { userId: dana.userId })).toBe(2);

    expect(await canSignIn(t, phone)).toBe(false);
    expect(await restStatus(t, phone)).toBe(401);
    expect(await sessionExists(t, app.sessionId)).toBe(false);
    expect(await sessionExists(t, dana.sessionId)).toBe(false);
    expect(await pushTokens(t)).toEqual([]);
    expect(await restStatus(t, dana.apiToken)).toBe(200);
    expect(await canSignIn(t, priyasPhone)).toBe(true);
    const log = await t.run((ctx) => ctx.db.query("adminAudit").withIndex("by_at").order("desc").first());
    expect(log).toMatchObject({ action: "user.signout", detail: "dana@taskeni.test: 2 sessions ended, 1 linked device disconnected" });
  });
});

describe("disconnecting one device in Settings", () => {
  const rowFor = async (who: Person, name: string) => (await who.as.query(api.rest.listTokens, {})).find((r) => r.name.startsWith(name))!.id;

  test("signs that app out and stops its notifications; the other device stays", async () => {
    const t = makeT();
    const dana = await signUp(t, "Dana");
    const phone = await link(dana, "phone-0001");
    const mac = await link(dana, "mac-00001", "macos");
    const app = (await openApp(t, phone))!;
    const macApp = (await openApp(t, mac))!;
    await registerPush(t, phone, "a".repeat(64));
    await registerPush(t, mac, "b".repeat(64));

    await dana.as.mutation(api.rest.revokeToken, { id: await rowFor(dana, "phone-0001") });

    expect(await canSignIn(t, phone)).toBe(false);
    expect(await sessionExists(t, app.sessionId)).toBe(false);
    expect(await pushTokens(t)).toEqual(["b".repeat(64)]);
    expect(await sessionExists(t, macApp.sessionId)).toBe(true);
    expect(await canSignIn(t, mac)).toBe(true);
    expect(await sessionExists(t, dana.sessionId)).toBe(true);
  });

  test("ends the newest session of an app that has signed in many times", async () => {
    const t = makeT();
    const dana = await signUp(t, "Dana");
    const phone = await link(dana, "phone-0001");
    const id = await rowFor(dana, "phone-0001");
    await t.run(async (ctx) => {
      for (let i = 0; i < 60; i++) {
        const sessionId = await ctx.db.insert("authSessions", { userId: dana.userId, expirationTime: Date.now() + 1000 });
        await ctx.db.insert("deviceSessions", { sessionId, apiTokenId: id, createdAt: 1 });
      }
    });
    const app = (await openApp(t, phone))!;
    await dana.as.mutation(api.rest.revokeToken, { id });
    expect(await sessionExists(t, app.sessionId)).toBe(false);
  });

  test("someone else's device can't be disconnected", async () => {
    const t = makeT();
    const dana = await signUp(t, "Dana");
    const priya = await signUp(t, "Priya");
    const phone = await link(dana, "phone-0001");
    await priya.as.mutation(api.rest.revokeToken, { id: await rowFor(dana, "phone-0001") });
    expect(await canSignIn(t, phone)).toBe(true);
  });
});

describe("Apple or Google confirming the email of an existing account", () => {
  test("never confirmed before: the earlier person's devices and API tokens stop working", async () => {
    const t = makeT();
    const squatter = await signUp(t, "Dana");
    const phone = await link(squatter, "phone-0001");
    const app = (await openApp(t, phone))!;
    await registerPush(t, phone, "a".repeat(64));

    const owner = await appleSignIn(t, squatter.email);

    expect(owner.userId).toBe(squatter.userId);
    expect(await sessionExists(t, owner.sessionId)).toBe(true);
    expect(await sessionExists(t, squatter.sessionId)).toBe(false);
    expect(await canSignIn(t, phone)).toBe(false);
    expect(await sessionExists(t, app.sessionId)).toBe(false);
    expect(await pushTokens(t)).toEqual([]);
    expect(await restStatus(t, phone)).toBe(401);
    expect(await restStatus(t, squatter.apiToken)).toBe(401);
  });

  test("already confirmed: it's the same person, so nothing is disconnected", async () => {
    const t = makeT();
    const dana = await signUp(t, "Dana");
    await t.run((ctx) => ctx.db.patch(dana.userId, { emailVerificationTime: 1 }));
    const phone = await link(dana, "phone-0001");

    const again = await appleSignIn(t, dana.email);

    expect(again.userId).toBe(dana.userId);
    expect(await sessionExists(t, dana.sessionId)).toBe(true);
    expect(await canSignIn(t, phone)).toBe(true);
    expect(await restStatus(t, dana.apiToken)).toBe(200);
  });
});
