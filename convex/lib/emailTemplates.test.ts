// @vitest-environment edge-runtime
import { afterEach, describe, expect, test, vi } from "vitest";
import * as T from "./emailTemplates";
import { senderAddress } from "./email";

const app = "https://app.taskeni.app";
const prefs = { settingsUrl: `${app}/settings/notifications`, unsubscribeUrl: `${app}/unsubscribe?t=tok` };
const task = { key: "WEB-1", title: "Ship it", board: "Website", due: null, url: `${app}/b/b1/t/t1` };

/** One sample of every email Taskeni sends. */
const all: Record<string, T.RenderedEmail> = {
  invite: T.inviteEmail({ inviterName: "Maya", workspaceName: "Northwind", role: "admin", url: `${app}/invite/abc`, expiresDays: 7 }),
  verify: T.verifyEmail({ name: "Sam", url: `${app}/verify?token=xyz` }),
  reset: T.resetCodeEmail({ code: "12345678", minutes: 15 }),
  notification: T.notificationEmail({ actor: "Maya", text: "assigned you to", task: "WEB-1 Ship it", url: task.url, ...prefs }),
  digest: T.digestEmail({ name: "Sam", dateLabel: "Thursday, November 5", overdue: [task], today: [], notes: [], homeUrl: `${app}/home`, ...prefs }),
  formReceipt: T.formReceiptEmail({ boardName: "IT", title: "New laptop", key: "IT-1", formTitle: "Help desk" }),
  formDone: T.formDoneEmail({ title: "New laptop", key: "IT-1", formTitle: "Help desk" }),
  inbound: T.inboundReplyEmail({ title: "Report", key: "FIN-1", boardName: "Finance", url: task.url }),
  teamAlert: T.teamAlertEmail({ workspace: "Northwind", alerts: ["Jordan has 6 overdue tasks"], teamUrl: `${app}/team`, ...prefs }),
  teamDigest: T.teamDigestEmail({ name: "Alex", workspace: "Northwind", dateLabel: "Week of Nov 2", summary: "12 tasks done", support: [], risk: [], teamUrl: `${app}/team`, ...prefs }),
  supportReply: T.supportReplyEmail({ subject: "Re: Help", body: "Hi Jane,\nfixed it.\n\nFaisal" }),
  supportForward: T.supportForwardEmail({ subject: "[Billing] Jane", text: "From: Jane <jane@example.com>\n\nHello" }),
};

describe("shared layout", () => {
  test.each(Object.entries(all))("%s names the operator and its postal address", (name, m) => {
    // A support reply's plain text is the reply itself, like a personal email; its HTML has the footer.
    for (const part of name === "supportReply" ? [m.html] : [m.html, m.text]) {
      expect(part).toContain("Space Cherries LLC");
      expect(part).toContain("5242 Elbetee Lane, Alexandria, VA 22312, USA");
    }
  });
  test.each(Object.entries(all))("%s uses the layout and has a plain-text part", (_name, m) => {
    expect(m.subject.length).toBeGreaterThan(0);
    expect(m.html).toMatch(/^<!doctype html>/);
    expect(m.html).toContain(`src="${T.LOGO_URL}"`);
    expect(m.html).toContain('alt="Taskeni"');
    expect(m.html).toContain('<meta name="color-scheme" content="light">');
    expect(m.html).toContain("<!--[if mso]>");
    expect(m.html).toContain("support@taskeni.app");
    expect(m.html).not.toMatch(/<svg|data:image/);
    // At most one primary button.
    expect((m.html.match(/class="tk-btn"/g) ?? []).length).toBeLessThanOrEqual(1);
    expect(m.text.trim().length).toBeGreaterThan(0);
    expect(m.text).not.toMatch(/<\/?(a|p|br|strong|span|table|tr|td|div|h1)\b/i);
  });

  test("the hosted logo is the PNG in public/brand/email", () => {
    expect(T.LOGO_URL).toBe("https://app.taskeni.app/brand/email/taskeni-logo.png");
  });

  test("customer emails carry Help · Privacy · Terms; the internal support forward doesn't", () => {
    for (const [name, m] of Object.entries(all)) {
      expect(m.html.includes("https://taskeni.app/legal/privacy"), name).toBe(name !== "supportForward");
    }
  });

  test("user text is escaped in HTML", () => {
    const m = T.formReceiptEmail({ boardName: "<b>IT</b>", title: `"><script>x</script>`, key: "IT-1", formTitle: "A & B" });
    expect(m.html).not.toContain("<script>");
    expect(m.html).toContain("&lt;script&gt;");
    expect(m.html).toContain("A &amp; B");
    expect(m.text).toContain(`"><script>x</script>`);
  });

  test("the plain text has the action link and the footer", () => {
    expect(all.invite.text).toContain(`Accept invitation: ${app}/invite/abc`);
    expect(all.invite.text).toContain("Help: https://taskeni.app/help");
    expect(all.digest.text).toContain(`Unsubscribe: ${prefs.unsubscribeUrl}`);
    expect(all.reset.text).toContain("12345678");
  });
});

describe("templates", () => {
  test("invite names the inviter, workspace and role, with a pasteable link", () => {
    const m = all.invite;
    expect(m.subject).toBe("Maya invited you to Northwind on Taskeni");
    expect(m.html).toContain("as an admin");
    expect(m.html).toContain("Button not working?");
    expect(m.html).toContain(`href="${app}/invite/abc"`);
  });

  test("reset shows the code prominently and has no button", () => {
    expect(all.reset.subject).toBe("Your Taskeni password reset code: 12345678");
    expect(all.reset.html).toContain(">12345678</td>");
    expect(all.reset.html).not.toContain('class="tk-btn"');
  });

  test("notification reads as a sentence and links settings and unsubscribe", () => {
    const m = all.notification;
    expect(m.html).toContain("Maya assigned you to this task</h1>");
    expect(m.html).toContain(`href="${prefs.unsubscribeUrl}"`);
    expect(m.html).toContain(`href="${prefs.settingsUrl}"`);
    expect(T.withObject("marked this complete")).toBe("marked this complete");
    expect(T.withObject("commented on")).toBe("commented on this task");
  });

  test("digest counts only what's there", () => {
    expect(all.digest.subject).toBe("Your Taskeni day: 1 overdue");
    expect(all.digest.html).toContain("Overdue · 1");
    expect(all.digest.html).not.toContain("Due today");
  });

  test("team digest with nothing to flag says so", () => {
    expect(all.teamDigest.html).toContain("No one needs support and no board is at risk.");
  });

  test("support reply keeps the exact text and the writer's line breaks", () => {
    expect(all.supportReply.text).toBe("Hi Jane,\nfixed it.\n\nFaisal");
    expect(all.supportReply.html).toContain("Hi Jane,<br>fixed it.");
    expect(all.supportReply.html).not.toContain("<h1");
  });

  test("each email has the agreed sender", () => {
    const senders = Object.fromEntries(Object.entries(all).map(([k, m]) => [k, m.sender]));
    expect(senders).toEqual({
      invite: "hello", verify: "no-reply", reset: "no-reply",
      notification: "notifications", digest: "notifications", teamAlert: "notifications", teamDigest: "notifications",
      formReceipt: "no-reply", formDone: "no-reply", inbound: "no-reply",
      supportReply: "hello", supportForward: "hello",
    });
  });
});

describe("senderAddress", () => {
  afterEach(() => vi.unstubAllEnvs());

  test("uses EMAIL_FROM's domain for notifications@ and no-reply@", () => {
    vi.stubEnv("EMAIL_FROM", "Taskeni <hello@taskeni.app>");
    expect(senderAddress("hello")).toBe("Taskeni <hello@taskeni.app>");
    expect(senderAddress()).toBe("Taskeni <hello@taskeni.app>");
    expect(senderAddress("notifications")).toBe("Taskeni <notifications@taskeni.app>");
    expect(senderAddress("no-reply")).toBe("Taskeni <no-reply@taskeni.app>");
  });

  test("falls back to EMAIL_FROM without a real domain", () => {
    vi.stubEnv("EMAIL_FROM", "");
    expect(senderAddress("notifications")).toBe("Taskeni <onboarding@resend.dev>");
    vi.stubEnv("EMAIL_FROM", "Taskeni <onboarding@resend.dev>");
    expect(senderAddress("no-reply")).toBe("Taskeni <onboarding@resend.dev>");
  });
});
