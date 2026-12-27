// @vitest-environment edge-runtime
/// <reference types="vite/client" />
import { convexTest } from "convex-test";
import { afterEach, beforeEach, describe, expect, test, vi } from "vitest";
import rateLimiterTest from "@convex-dev/rate-limiter/test";
import mcpTest from "@convex-dev/mcp/test";
import presenceTest from "@convex-dev/presence/test";
import { exportPKCS8, generateKeyPair } from "jose";
import { api } from "./_generated/api";
import schema from "./schema";

/*
 * Guessing passwords and reset codes is limited whichever way it is tried (Convex Auth advisories
 * GHSA-8294-qrgq-r2pw and GHSA-hmvv-g278-4x95), and passwords saved by older versions still work.
 */

const modules = import.meta.glob("./**/*.ts");
const PASSWORD = "first-pass-1";
const EMAIL = "dana@taskeni.test";
/** "Pâssword-1" as Convex Auth 0.0.96 saved it. */
const OLD_HASH = "9f48263d66cda74e899bbefc5e67ad1d:35412cb1acb1bcd29adf89beb77366c3ff1b3e9266dc69d2c3fe5ced4b5c6b3e5757efa307673a05f4d27728487b40917081b198b7c09a3039fe5158d0dad2b6";

function makeT() {
  const t = convexTest(schema, modules);
  rateLimiterTest.register(t);
  mcpTest.register(t);
  presenceTest.register(t);
  return t;
}
type T = ReturnType<typeof makeT>;

/** Whether auth:signIn lets this in; a refusal may be an error or an answer without tokens. */
const getsIn = async (t: T, params: Record<string, string>, provider: string | undefined = "password") => {
  try {
    return !!(await t.action(api.auth.signIn, { provider, params })).tokens;
  } catch {
    return false;
  }
};
const signIn = (t: T, password: string) => getsIn(t, { flow: "signIn", email: EMAIL, password });
const signUp = (t: T, password: string) => getsIn(t, { flow: "signUp", email: EMAIL, password, name: "Dana" });

let resetCode = "";

beforeEach(async () => {
  // Convex Auth signs session tokens with this key, and the code comes out of the email Taskeni sends.
  const { privateKey } = await generateKeyPair("RS256", { extractable: true });
  vi.stubEnv("JWT_PRIVATE_KEY", await exportPKCS8(privateKey));
  vi.stubEnv("CONVEX_SITE_URL", "https://taskeni.test");
  vi.stubEnv("SITE_URL", "https://taskeni.test");
  vi.stubEnv("RESEND_API_KEY", "re_test");
  resetCode = "";
  vi.stubGlobal("fetch", async (_url: string | URL, init?: RequestInit) => {
    const { text } = JSON.parse(String(init?.body ?? "{}")) as { text?: string };
    resetCode = /\b\d{8}\b/.exec(text ?? "")?.[0] ?? resetCode;
    return new Response(JSON.stringify({ id: "email_1" }), { status: 200 });
  });
});

afterEach(() => {
  vi.unstubAllEnvs();
  vi.unstubAllGlobals();
});

describe("guessing a password", () => {
  test("signing up again with someone's email counts as a guess and locks like signing in", async () => {
    const t = makeT();
    expect(await signUp(t, PASSWORD)).toBe(true);
    for (let i = 0; i < 12; i++) expect(await signUp(t, `wrong-guess-${i}`)).toBe(false);
    // The right password no longer helps a guesser, by either door.
    expect(await signUp(t, PASSWORD)).toBe(false);
    expect(await signIn(t, PASSWORD)).toBe(false);
  });

  test("a few mistakes don't lock anyone out, and sessions already open stay open", async () => {
    const t = makeT();
    await signUp(t, PASSWORD);
    const sessions = () => t.run(async (ctx) => (await ctx.db.query("authSessions").collect()).length);
    expect(await sessions()).toBe(1);
    for (let i = 0; i < 4; i++) expect(await signIn(t, `wrong-guess-${i}`)).toBe(false);
    expect(await signIn(t, PASSWORD)).toBe(true);
    for (let i = 0; i < 12; i++) await signIn(t, `wrong-guess-${i}`);
    expect(await signIn(t, PASSWORD)).toBe(false);
    expect(await sessions()).toBe(2);
  });

  test("a password saved by the older version still signs in", async () => {
    const t = makeT();
    await signUp(t, PASSWORD);
    await t.run(async (ctx) => {
      const a = (await ctx.db.query("authAccounts").collect())[0];
      await ctx.db.patch(a._id, { secret: OLD_HASH });
    });
    expect(await signIn(t, "Password-1")).toBe(false);
    expect(await signIn(t, "Pâssword-1")).toBe(true);
  });
});

describe("guessing a reset code", () => {
  const reset = (t: T, code: string, email = EMAIL) => getsIn(t, { flow: "reset-verification", email, code, newPassword: "second-pass-2" });

  test("the code only works for its own account, through the reset, and before too many wrong ones", async () => {
    const t = makeT();
    await signUp(t, PASSWORD);
    await getsIn(t, { flow: "signUp", email: "eve@taskeni.test", password: PASSWORD, name: "Eve" });
    await getsIn(t, { flow: "reset", email: EMAIL });
    expect(resetCode).toMatch(/^\d{8}$/);
    // Without saying whose code it is there would be nothing to count the guesses against.
    expect(await getsIn(t, { code: resetCode }, undefined)).toBe(false);
    expect(await getsIn(t, { code: resetCode }, "password-reset")).toBe(false);
    expect(await getsIn(t, { flow: "reset", email: EMAIL, code: resetCode })).toBe(false);
    expect(await reset(t, resetCode, "eve@taskeni.test")).toBe(false);
  });

  test("too many wrong codes, and the right one is refused", async () => {
    const t = makeT();
    await signUp(t, PASSWORD);
    await getsIn(t, { flow: "reset", email: EMAIL });
    for (let i = 0; i < 12; i++) expect(await reset(t, String(i).padStart(8, "0"))).toBe(false);
    expect(await reset(t, resetCode)).toBe(false);
  });

  test("the right code sets the new password", async () => {
    const t = makeT();
    await signUp(t, PASSWORD);
    await getsIn(t, { flow: "reset", email: EMAIL });
    expect(await reset(t, "00000000")).toBe(false);
    expect(await reset(t, resetCode)).toBe(true);
    expect(await signIn(t, PASSWORD)).toBe(false);
    expect(await signIn(t, "second-pass-2")).toBe(true);
  });
});
