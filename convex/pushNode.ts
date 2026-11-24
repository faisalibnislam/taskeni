"use node";
import webpush from "web-push";
import http2 from "node:http2";
import { createSign } from "node:crypto";
import { v } from "convex/values";
import { env, internalAction } from "./_generated/server";
import type { ActionCtx } from "./_generated/server";
import { internal } from "./_generated/api";

/** Sends one notification to every browser, Apple app and Android app the person allowed. Gone ones are removed. */
export const send = internalAction({
  args: { cid: v.string() },
  handler: async (ctx, { cid }) => {
    const d = await ctx.runQuery(internal.push.payloadFor, { cid });
    if (!d) return null;
    if (env.VAPID_PUBLIC_KEY && env.VAPID_PRIVATE_KEY && d.subs.length) {
      webpush.setVapidDetails(env.VAPID_SUBJECT || "mailto:hello@taskeni.app", env.VAPID_PUBLIC_KEY, env.VAPID_PRIVATE_KEY);
      const body = JSON.stringify(d.payload);
      for (const s of d.subs) {
        try {
          await webpush.sendNotification({ endpoint: s.endpoint, keys: s.keys }, body, { TTL: 3600, urgency: "normal" });
        } catch (e) {
          const code = (e as { statusCode?: number }).statusCode;
          if (code === 404 || code === 410) await ctx.runMutation(internal.push.dropSubscription, { id: s.id });
          else console.warn("push failed", code);
        }
      }
    }
    if (d.apple.length && env.APNS_KEY_ID && env.APNS_TEAM_ID && env.APNS_PRIVATE_KEY) {
      const payload = JSON.stringify({
        aps: { alert: { title: d.payload.title, body: d.payload.body }, sound: "default", badge: d.payload.badge, category: "TASK", "thread-id": d.taskKey ?? "inbox" },
        path: d.payload.url,
        taskKey: d.taskKey,
      });
      const jwt = await apnsJwt(ctx);
      for (const env_ of ["production", "sandbox"] as const) {
        const devices = d.apple.filter((x) => x.environment === env_);
        if (!devices.length) continue;
        const session = http2.connect(env_ === "production" ? "https://api.push.apple.com" : "https://api.sandbox.push.apple.com");
        try {
          for (const dev of devices) {
            const r = await post(session, `/3/device/${dev.token}`, {
              authorization: `bearer ${jwt}`, "apns-topic": dev.bundleId, "apns-push-type": "alert", "apns-priority": "10",
              "apns-collapse-id": d.payload.tag.slice(0, 64),
            }, payload);
            // 410 = the app was removed; 400 BadDeviceToken = token from the other environment or garbage.
            if (r.status === 410 || (r.status === 400 && /BadDeviceToken|DeviceTokenNotForTopic/.test(r.body))) await ctx.runMutation(internal.devices.dropApns, { token: dev.token });
            else if (r.status !== 200) console.warn("apns failed", r.status, r.body.slice(0, 200));
          }
        } finally {
          session.close();
        }
      }
    }
    if (d.fcm.length && env.FCM_RELAY_SECRET) await sendFcm(ctx, d);
    return null;
  },
});

type Payload = { fcm: string[]; taskKey: string | null; payload: { title: string; body: string; url: string; tag: string; badge: number } };

/*
 * Android: Google only trusts the Vercel production deployment (workload identity federation, no
 * key), so the web app's relay sends for us (src/app/api/push/fcm/route.ts). Tokens FCM calls
 * unregistered are dropped; other failures are only logged.
 */
async function sendFcm(ctx: ActionCtx, d: Payload) {
  const url = env.FCM_RELAY_URL || "https://app.taskeni.app/api/push/fcm";
  const messages = d.fcm.map((token) => ({ token, ...d.payload, taskKey: d.taskKey }));
  try {
    const res = await fetch(url, {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${env.FCM_RELAY_SECRET}` },
      body: JSON.stringify({ messages }),
      signal: AbortSignal.timeout(20_000),
    });
    if (!res.ok) {
      console.warn("fcm relay failed", res.status, (await res.text()).slice(0, 200));
      return;
    }
    const { results } = (await res.json()) as { results?: { token: string; ok: boolean; unregistered: boolean; status: number }[] };
    for (const r of results ?? []) {
      if (r.unregistered) await ctx.runMutation(internal.devices.dropApns, { token: r.token });
      else if (!r.ok) console.warn("fcm send failed", r.status);
    }
  } catch (e) {
    console.warn("fcm relay unreachable", String(e).slice(0, 200));
  }
}

function post(session: http2.ClientHttp2Session, path: string, headers: Record<string, string>, body: string) {
  return new Promise<{ status: number; body: string }>((resolve, reject) => {
    const req = session.request({ ":method": "POST", ":path": path, "content-type": "application/json", ...headers });
    let status = 0;
    let out = "";
    req.setTimeout(15_000, () => req.close(http2.constants.NGHTTP2_CANCEL));
    req.on("response", (h) => { status = Number(h[":status"]); });
    req.setEncoding("utf8");
    req.on("data", (c: string) => { out += c; });
    req.on("end", () => resolve({ status, body: out }));
    req.on("error", reject);
    req.end(body);
  });
}

/*
 * APNs provider token: an ES256 JWT that Apple accepts for up to an hour and lets us replace at
 * most every 20 minutes, so it's kept in serverCache and reused for 45 minutes.
 */
async function apnsJwt(ctx: ActionCtx) {
  const key = `apns:${env.APNS_KEY_ID}`;
  const cached = await ctx.runQuery(internal.devices.cached, { key });
  const now = Date.now();
  if (cached && now - cached.at < 45 * 60_000) return cached.value;
  const b64 = (x: object | Buffer) => Buffer.from(x instanceof Buffer ? x : JSON.stringify(x)).toString("base64url");
  const head = b64({ alg: "ES256", kid: env.APNS_KEY_ID });
  const claims = b64({ iss: env.APNS_TEAM_ID, iat: Math.floor(now / 1000) });
  const pem = env.APNS_PRIVATE_KEY!.includes("BEGIN") ? env.APNS_PRIVATE_KEY! : `-----BEGIN PRIVATE KEY-----\n${env.APNS_PRIVATE_KEY}\n-----END PRIVATE KEY-----`;
  const sig = createSign("SHA256").update(`${head}.${claims}`).sign({ key: pem.replace(/\\n/g, "\n"), dsaEncoding: "ieee-p1363" });
  const jwt = `${head}.${claims}.${b64(sig)}`;
  await ctx.runMutation(internal.devices.putCached, { key, value: jwt, at: now });
  return jwt;
}
