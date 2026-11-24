import { afterEach, describe, expect, it, vi } from "vitest";
import { FCM_SENDER, WIF_AUDIENCE, fcmAccessToken, fcmBody, isUnregistered, resetFcmToken, sendFcm } from "./fcm";

afterEach(() => resetFcmToken());

const json = (x: unknown, status = 200) => new Response(JSON.stringify(x), { status, headers: { "Content-Type": "application/json" } });

function google(expireTime = new Date(Date.now() + 3600_000).toISOString()) {
  return vi.fn(async (url: string | URL | Request, init?: RequestInit) => {
    const u = String(url);
    if (u === "https://sts.googleapis.com/v1/token") return json({ access_token: "federated", token_type: "Bearer" });
    if (u.includes(":generateAccessToken")) return json({ accessToken: "fcm-access", expireTime });
    throw new Error("unexpected " + u + " " + (init && init.method));
  });
}

describe("fcmAccessToken", () => {
  it("exchanges the Vercel OIDC token through the workload identity pool, then impersonates fcm-sender", async () => {
    const f = google();
    expect(await fcmAccessToken("vercel-oidc", f as never)).toBe("fcm-access");
    const sts = JSON.parse(String(f.mock.calls[0][1]!.body));
    expect(sts).toMatchObject({ audience: WIF_AUDIENCE, subjectToken: "vercel-oidc", subjectTokenType: "urn:ietf:params:oauth:token-type:jwt", scope: "https://www.googleapis.com/auth/cloud-platform" });
    expect(String(f.mock.calls[1][0])).toContain(FCM_SENDER);
    expect((f.mock.calls[1][1]!.headers as Record<string, string>).Authorization).toBe("Bearer federated");
    expect(JSON.parse(String(f.mock.calls[1][1]!.body)).scope).toEqual(["https://www.googleapis.com/auth/firebase.messaging"]);
  });

  it("reuses the token until five minutes before it expires", async () => {
    const now = Date.now();
    const f = google(new Date(now + 3600_000).toISOString());
    await fcmAccessToken("o", f as never, now);
    await fcmAccessToken("o", f as never, now + 50 * 60_000);
    expect(f).toHaveBeenCalledTimes(2);
    await fcmAccessToken("o", f as never, now + 56 * 60_000);
    expect(f).toHaveBeenCalledTimes(4);
  });

  it("says why Google refused, without the token", async () => {
    const f = vi.fn(async () => new Response('{"error":"invalid_grant","error_description":"The audience in ID Token does not match"}', { status: 400 }));
    await expect(fcmAccessToken("secret-oidc", f as never)).rejects.toThrow(/STS refused.*audience/);
    await expect(fcmAccessToken("secret-oidc", f as never)).rejects.not.toThrow(/secret-oidc/);
  });
});

describe("sendFcm", () => {
  it("sends each message and reports gone tokens", async () => {
    const f = vi.fn(async (_u: string | URL | Request, init?: RequestInit) => {
      const token = JSON.parse(String(init!.body)).message.token;
      if (token === "gone_token_aaaaaaaaaaaa") return json({ error: { code: 404, status: "NOT_FOUND", details: [{ errorCode: "UNREGISTERED" }] } }, 404);
      if (token === "busy_token_aaaaaaaaaaaa") return json({ error: { code: 503, status: "UNAVAILABLE" } }, 503);
      return json({ name: "projects/taskeni/messages/1" });
    });
    const base = { title: "TSK-1 Fix it", body: "Dana mentioned you" };
    const r = await sendFcm([{ token: "good_token_aaaaaaaaaaaa", ...base }, { token: "gone_token_aaaaaaaaaaaa", ...base }, { token: "busy_token_aaaaaaaaaaaa", ...base }], "access", f as never);
    expect(r.map((x) => [x.ok, x.unregistered])).toEqual([[true, false], [false, true], [false, false]]);
    expect(String(f.mock.calls[0][0])).toBe("https://fcm.googleapis.com/v1/projects/taskeni/messages:send");
  });

  it("sends a data-only message with the fields the Android app reads", () => {
    const b = fcmBody({ token: "t", title: "T", body: "B", url: "/b/x/t/y", tag: "n_1", badge: 3, taskKey: "TSK-1" });
    expect(b.message.data).toEqual({ title: "T", body: "B", path: "/b/x/t/y", tag: "n_1", taskKey: "TSK-1", badge: "3" });
    expect(b.message).not.toHaveProperty("notification");
    expect(b.message.android).toEqual({ priority: "high", ttl: "3600s", collapse_key: "n_1" });
  });

  it("only drops tokens FCM calls unregistered or invalid", () => {
    expect(isUnregistered(404, "")).toBe(true);
    expect(isUnregistered(400, '{"error":{"message":"The registration token is not a valid FCM registration token"}}')).toBe(true);
    expect(isUnregistered(400, '{"error":{"message":"Invalid JSON payload"}}')).toBe(false);
    expect(isUnregistered(500, "")).toBe(false);
  });
});
