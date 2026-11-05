// @vitest-environment edge-runtime
/// <reference types="vite/client" />
import { convexTest } from "convex-test";
import { afterEach, beforeEach, describe, expect, test, vi } from "vitest";
import rateLimiterTest from "@convex-dev/rate-limiter/test";
import mcpTest from "@convex-dev/mcp/test";
import presenceTest from "@convex-dev/presence/test";
import { api, internal } from "./_generated/api";
import schema from "./schema";

const modules = import.meta.glob("./**/*.ts");

function makeT() {
  const t = convexTest(schema, modules);
  rateLimiterTest.register(t);
  mcpTest.register(t);
  presenceTest.register(t);
  return t;
}
type T = ReturnType<typeof makeT>;

/** A signed-in person; `twoFactor` sets up two-step verification and passes it for this session. */
async function person(t: T, name: string, { twoFactor = false } = {}) {
  const { userId, sessionId } = await t.run(async (ctx) => {
    const userId = await ctx.db.insert("users", { name, email: name.toLowerCase() + "@taskeni.test" });
    const sessionId = await ctx.db.insert("authSessions", { userId, expirationTime: Date.now() + 86400e3 });
    if (twoFactor) {
      await ctx.db.insert("userSecrets", { userId, totpSecret: "JBSWY3DPEHPK3PXP", totpEnabledAt: Date.now() });
      await ctx.db.insert("sessionMfa", { sessionId, verifiedAt: Date.now() });
    }
    return { userId, sessionId };
  });
  return { userId, as: t.withIdentity({ subject: `${userId}|${sessionId}` }) };
}

const audits = (t: T) => t.run((ctx) => ctx.db.query("adminAudit").take(100));

beforeEach(() => {
  vi.useFakeTimers();
  vi.stubEnv("ADMIN_EMAILS", "boss@taskeni.test");
  vi.stubEnv("SUPPORT_EMAIL_TO", "operator@taskeni.test");
  vi.stubEnv("INBOUND_EMAIL_DOMAIN", "taskeni.test");
  vi.stubEnv("EMAIL_FROM", "Taskeni <hello@taskeni.test>");
  vi.stubEnv("RESEND_API_KEY", "");
  // Nothing may leave the test: any real network call fails it.
  vi.stubGlobal("fetch", vi.fn(async () => { throw new Error("no network in tests"); }));
});
afterEach(() => {
  vi.useRealTimers();
  vi.unstubAllEnvs();
  vi.unstubAllGlobals();
});

const contact = (t: T, body: Record<string, unknown>) =>
  t.fetch("/contact", { method: "POST", headers: { origin: "https://taskeni.app", "content-type": "application/json" }, body: JSON.stringify(body) });

describe("support inbox", () => {
  test("a contact-form message is stored open, and forwarding without an API key is logged as skipped", async () => {
    const t = makeT();
    const r = await contact(t, { name: "Jane", email: "Jane@Example.com", topic: "pro", message: "Hello there,\nhow do seats work?" });
    expect(r.status).toBe(200);
    await t.finishAllScheduledFunctions(vi.runAllTimers);

    const msgs = await t.run((ctx) => ctx.db.query("supportMessages").take(10));
    expect(msgs).toHaveLength(1);
    expect(msgs[0]).toMatchObject({ source: "contact", fromEmail: "jane@example.com", fromName: "Jane", topic: "Pro plan", status: "open", text: "Hello there,\nhow do seats work?" });

    const log = await t.run((ctx) => ctx.db.query("emailLog").take(10));
    expect(log).toHaveLength(1);
    expect(log[0]).toMatchObject({ to: "operator@taskeni.test", kind: "support", status: "skipped" });
    expect(fetch).not.toHaveBeenCalled();
  });

  test("admins list, note, close and reopen messages; others can't; every change is audited", async () => {
    const t = makeT();
    const boss = await person(t, "Boss", { twoFactor: true });
    const dana = await person(t, "Dana", { twoFactor: true });
    await contact(t, { email: "a@example.com", topic: "support", message: "First message here." });
    await contact(t, { email: "b@example.com", topic: "security", message: "Second message here." });

    await expect(dana.as.query(api.admin.ops.supportList, { status: "open" })).rejects.toThrow(/Not found/);
    const list = await boss.as.query(api.admin.ops.supportList, { status: "open" });
    expect(list.openCount).toBe(2);
    expect((await boss.as.query(api.admin.ops.supportList, { status: "all", search: "b@ex" })).rows).toHaveLength(1);

    const id = list.rows.find((m) => m.fromEmail === "a@example.com")!.id;
    await boss.as.mutation(api.admin.ops.supportSaveNote, { id, note: "Asked about seats" });
    await boss.as.mutation(api.admin.ops.supportSetStatus, { id, status: "closed" });
    expect((await boss.as.query(api.admin.ops.supportList, { status: "open" })).openCount).toBe(1);
    expect(await boss.as.query(api.admin.ops.supportGet, { id })).toMatchObject({ status: "closed", note: "Asked about seats" });
    await expect(dana.as.mutation(api.admin.ops.supportSetStatus, { id, status: "open" })).rejects.toThrow(/Not found/);
    expect((await audits(t)).map((a) => a.action).sort()).toEqual(["support.close", "support.note"]);
  });

  test("a reply is sent from support@ with the exact text and a branded HTML part, marks the message replied and is audited", async () => {
    const t = makeT();
    const boss = await person(t, "Boss", { twoFactor: true });
    await contact(t, { email: "jane@example.com", topic: "support", message: "Help with my board." });
    const id = (await boss.as.query(api.admin.ops.supportList, { status: "open" })).rows[0].id;

    // No API key: the reply fails loudly and nothing is marked.
    await expect(boss.as.action(api.admin.ops.supportReply, { id, text: "Hi Jane", close: false })).rejects.toThrow(/isn't set up/);
    expect((await boss.as.query(api.admin.ops.supportGet, { id }))?.repliedAt).toBeNull();

    vi.stubEnv("RESEND_API_KEY", "re_test");
    const sent: Record<string, unknown>[] = [];
    vi.stubGlobal("fetch", vi.fn(async (_url: string, init: RequestInit = {}) => {
      sent.push(JSON.parse(String(init.body)));
      return new Response(JSON.stringify({ id: "em_1" }), { status: 200 });
    }));
    await boss.as.action(api.admin.ops.supportReply, { id, text: "Hi Jane,\nfixed it.", close: true });
    expect(sent).toHaveLength(1);
    expect(sent[0]).toMatchObject({ from: "Taskeni Support <support@taskeni.test>", to: ["jane@example.com"], reply_to: "support@taskeni.test", subject: "Re: Your message to Taskeni (Support)", text: "Hi Jane,\nfixed it." });
    expect(sent[0].html).toContain("Hi Jane,<br>fixed it.");
    expect(sent[0].html).toContain("brand/email/taskeni-logo.png");
    const m = await boss.as.query(api.admin.ops.supportGet, { id });
    expect(m?.repliedAt).toBeTypeOf("number");
    expect(m?.status).toBe("closed");
    expect((await audits(t)).map((a) => a.action)).toContain("support.reply");
    const log = await t.run((ctx) => ctx.db.query("emailLog").withIndex("by_resend_id", (q) => q.eq("resendId", "em_1")).unique());
    expect(log).toMatchObject({ kind: "support-reply", status: "sent", to: "jane@example.com" });
  });
});

describe("email log", () => {
  test("delivery events move a row forward and never back; unknown ids are recorded", async () => {
    const t = makeT();
    const boss = await person(t, "Boss", { twoFactor: true });
    await t.mutation(internal.admin.ops.logEmail, { to: "x@example.com", kind: "invite", subject: "Join", status: "sent", resendId: "r1" });
    await t.mutation(internal.admin.ops.emailEvent, { type: "email.bounced", resendId: "r1" });
    await t.mutation(internal.admin.ops.emailEvent, { type: "email.delivered", resendId: "r1" });
    await t.mutation(internal.admin.ops.emailEvent, { type: "email.sent", resendId: "r2", to: "y@example.com", subject: "Digest", kind: "digest" });
    const res = await boss.as.query(api.admin.ops.emailList, { now: Date.now() });
    expect(res.rows.find((r) => r.resendId === "r1")).toMatchObject({ status: "bounced", error: "The address bounced." });
    expect(res.rows.find((r) => r.resendId === "r2")).toMatchObject({ status: "sent", kind: "digest", to: "y@example.com" });
    expect(res.week.bounced).toBe(1);
    expect((await boss.as.query(api.admin.ops.emailList, { now: Date.now(), status: "bounced" })).rows).toHaveLength(1);
    expect((await boss.as.query(api.admin.ops.emailList, { now: Date.now(), search: "y@" })).rows).toHaveLength(1);
  });
});

describe("switches", () => {
  test("only admins can flip a switch; changes are merged and audited", async () => {
    const t = makeT();
    const boss = await person(t, "Boss", { twoFactor: true });
    const dana = await person(t, "Dana", { twoFactor: true });
    await expect(dana.as.mutation(api.admin.ops.setFlag, { key: "signups", on: false })).rejects.toThrow(/Not found/);
    await boss.as.mutation(api.admin.ops.setFlag, { key: "signups", on: false });
    await boss.as.mutation(api.admin.ops.setFlag, { key: "ai", on: false });
    const s = await boss.as.query(api.admin.ops.settings, { now: Date.now() });
    expect(Object.fromEntries(s.flags.map((f) => [f.key, f.on]))).toEqual({ signups: false, ai: false, emailToTask: true, checkout: true });
    const a = await audits(t);
    expect(a.map((x) => x.action)).toEqual(["switch.set", "switch.set"]);
    expect(a[0]).toMatchObject({ target: "signups", detail: "Sign-ups: on → off", adminEmail: "boss@taskeni.test" });
  });

  test("with sign-ups off, new accounts are refused", async () => {
    const t = makeT();
    const boss = await person(t, "Boss", { twoFactor: true });
    await boss.as.mutation(api.admin.ops.setFlag, { key: "signups", on: false });
    const signUp = () => t.action(api.auth.signIn, { provider: "password", params: { email: "new@example.com", password: "abcd1234", flow: "signUp" } });
    await expect(signUp()).rejects.toThrow(/sign-ups are paused/i);
    const made = await t.run((ctx) => ctx.db.query("users").filter((q) => q.eq(q.field("email"), "new@example.com")).first());
    expect(made).toBeNull();
  });
});

describe("announcement", () => {
  test("publish, read publicly, expire and clear", async () => {
    const t = makeT();
    const boss = await person(t, "Boss", { twoFactor: true });
    const now = Date.now();
    await expect(boss.as.mutation(api.admin.ops.setAnnouncement, { text: "x".repeat(201), tone: "info" })).rejects.toThrow(/200 characters/);
    await expect(boss.as.mutation(api.admin.ops.setAnnouncement, { text: "Hi", tone: "info", link: "http://example.com" })).rejects.toThrow(/https/);
    await boss.as.mutation(api.admin.ops.setAnnouncement, { text: "Maintenance tonight", tone: "warning", link: "https://status.taskeni.app", until: now + 3600e3 });

    expect(await t.query(api.pricing.announcement, { now })).toEqual({ text: "Maintenance tonight", tone: "warning", link: "https://status.taskeni.app/", until: now + 3600e3 });
    expect(await t.query(api.pricing.announcement, { now: now + 7200e3 })).toBeNull();
    expect((await boss.as.query(api.admin.ops.settings, { now: now + 7200e3 })).announcement).toMatchObject({ expired: true });

    await boss.as.mutation(api.admin.ops.clearAnnouncement, {});
    expect(await t.query(api.pricing.announcement, { now })).toBeNull();
    expect((await audits(t)).map((a) => a.action)).toEqual(["announcement.publish", "announcement.clear"]);
  });
});

describe("jobs and webhooks", () => {
  test("admins see scheduled functions and failed webhook deliveries, and can retry one", async () => {
    const t = makeT();
    const boss = await person(t, "Boss", { twoFactor: true });
    const { deliveryId } = await t.run(async (ctx) => {
      const webhookId = await ctx.db.insert("webhooks", { wsId: "ws_a", url: "https://hooks.example.com/x?token=secret", secret: "s", events: ["task.created"], active: true, createdBy: "u", createdAt: Date.now() });
      const deliveryId = await ctx.db.insert("webhookDeliveries", { wsId: "ws_a", webhookId, event: "task.created", payload: "{}", status: "failed", attempts: 6, responseCode: 500, lastError: "HTTP 500", at: Date.now() });
      await ctx.scheduler.runAfter(60e3, internal.admin.ops.pruneEmailLog, {});
      return { deliveryId };
    });
    const w = await boss.as.query(api.admin.ops.webhookFailures, {});
    expect(w.failures).toHaveLength(1);
    expect(w.failures[0]).toMatchObject({ host: "hooks.example.com", event: "task.created", attempts: 6, responseCode: 500, canRetry: true });
    expect(w.hooks[0]).toMatchObject({ host: "hooks.example.com", failures: 1 });

    const j = await boss.as.query(api.admin.ops.jobs, { now: Date.now() });
    expect(j.counts.pending).toBeGreaterThanOrEqual(1);
    expect(j.rows.some((r) => r.name.includes("pruneEmailLog"))).toBe(true);

    await boss.as.mutation(api.admin.ops.retryWebhookDelivery, { id: deliveryId });
    expect((await t.run((ctx) => ctx.db.get(deliveryId)))?.status).toBe("pending");
    await expect(boss.as.mutation(api.admin.ops.retryWebhookDelivery, { id: deliveryId })).rejects.toThrow(/Only failed/);
    expect((await audits(t)).map((a) => a.action)).toEqual(["webhook.retry"]);
  });
});
