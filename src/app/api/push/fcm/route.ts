import { createHash, timingSafeEqual } from "node:crypto";
import { fcmAccessToken, sendFcm, type FcmMessage } from "@/server/fcm";

/*
 * Convex's FCM relay (src/server/fcm.ts): Convex (convex/pushNode.ts) posts the Android
 * notifications for a person here, because only a Vercel production deployment can prove itself
 * to Google without a key. Authenticated with the shared secret FCM_RELAY_SECRET (Vercel
 * production env and Convex prod env). Answers which tokens are gone so Convex can drop them.
 *
 * POST { messages: [{ token, title, body, url?, tag?, badge?, taskKey? }] } (at most 100)
 *   → { results: [{ token, ok, unregistered, status }] }
 */
// Node runtime (the default; `runtime` can't be set with cacheComponents): it needs node:crypto.
const MAX = 100;
const digest = (s: string) => createHash("sha256").update(s).digest();

function authorized(req: Request): boolean {
  const secret = process.env.FCM_RELAY_SECRET;
  const given = (req.headers.get("authorization") ?? "").replace(/^Bearer\s+/i, "");
  if (!secret || secret.length < 32 || !given) return false;
  return timingSafeEqual(digest(given), digest(secret));
}

const str = (x: unknown, max: number) => (typeof x === "string" ? x.slice(0, max) : undefined);

function parse(body: unknown): FcmMessage[] | null {
  const list = body && typeof body === "object" ? (body as { messages?: unknown }).messages : null;
  if (!Array.isArray(list) || !list.length || list.length > MAX) return null;
  const out: FcmMessage[] = [];
  for (const raw of list) {
    const m = (raw && typeof raw === "object" ? raw : {}) as Record<string, unknown>;
    const token = str(m.token, 4096);
    if (!token || !/^[A-Za-z0-9_:.-]{20,4096}$/.test(token)) return null;
    out.push({
      token, title: str(m.title, 200) ?? "Taskeni", body: str(m.body, 1000) ?? "", url: str(m.url, 500),
      tag: str(m.tag, 100), badge: typeof m.badge === "number" ? m.badge : undefined, taskKey: str(m.taskKey, 40) ?? null,
    });
  }
  return out;
}

export async function POST(req: Request) {
  if (!authorized(req)) return Response.json({ error: "unauthorized" }, { status: 401 });
  let body: unknown;
  try { body = await req.json(); } catch { body = null; }
  const messages = parse(body);
  if (!messages) return Response.json({ error: `Send { messages: [...] } with 1 to ${MAX} valid tokens.` }, { status: 400 });
  // Vercel passes the deployment's OIDC token on each request (and in the env during builds).
  const oidc = req.headers.get("x-vercel-oidc-token") || process.env.VERCEL_OIDC_TOKEN;
  if (!oidc) return Response.json({ error: "No Vercel OIDC token: FCM sends only work on a Vercel deployment with OIDC on." }, { status: 503 });
  let access: string;
  try {
    access = await fcmAccessToken(oidc);
  } catch (e) {
    console.error("fcm relay: couldn't get a Google token:", String(e).slice(0, 400));
    return Response.json({ error: "Google refused the token exchange." }, { status: 502 });
  }
  const results = await sendFcm(messages, access);
  for (const r of results) if (!r.ok && !r.unregistered) console.warn("fcm send failed", r.status, r.error);
  return Response.json({ results: results.map(({ token, ok, unregistered, status }) => ({ token, ok, unregistered, status })) }, { headers: { "Cache-Control": "no-store" } });
}
