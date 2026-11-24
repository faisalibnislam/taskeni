/*
 * Firebase Cloud Messaging without a service-account key (the Google org forbids keys).
 *
 * The production Vercel deployment's OIDC token is exchanged at Google STS through the workload
 * identity pool `vercel` (project taskeni, 325676890594), which only trusts
 * owner:faisalibnislam:project:taskeni:environment:production. The federated token then
 * impersonates fcm-sender@taskeni.iam.gserviceaccount.com (roles/firebasecloudmessaging.admin
 * only) for a one-hour access token, kept until five minutes before it expires, and sends through
 * the FCM HTTP v1 API. Convex asks for sends through src/app/api/push/fcm/route.ts.
 */

export const GCP_PROJECT_NUMBER = "325676890594";
export const FCM_PROJECT_ID = "taskeni";
export const FCM_SENDER = "fcm-sender@taskeni.iam.gserviceaccount.com";
export const WIF_AUDIENCE = `//iam.googleapis.com/projects/${GCP_PROJECT_NUMBER}/locations/global/workloadIdentityPools/vercel/providers/vercel`;

type Fetch = typeof fetch;

/** One notification for one device. Values travel as strings (FCM data must be strings). */
export type FcmMessage = { token: string; title: string; body: string; url?: string; tag?: string; badge?: number; taskKey?: string | null };
export type FcmResult = { token: string; ok: boolean; unregistered: boolean; status: number; error?: string };

let cached: { token: string; until: number } | null = null;

/** Forget the cached access token (tests, or after Google refuses it). */
export function resetFcmToken() {
  cached = null;
}

/** An access token for FCM, from the Vercel OIDC token; reused until five minutes before expiry. */
export async function fcmAccessToken(oidcToken: string, f: Fetch = fetch, now = Date.now()): Promise<string> {
  if (cached && now < cached.until) return cached.token;
  const sts = await f("https://sts.googleapis.com/v1/token", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({
      grantType: "urn:ietf:params:oauth:grant-type:token-exchange",
      audience: WIF_AUDIENCE,
      scope: "https://www.googleapis.com/auth/cloud-platform",
      requestedTokenType: "urn:ietf:params:oauth:token-type:access_token",
      subjectToken: oidcToken,
      subjectTokenType: "urn:ietf:params:oauth:token-type:jwt",
    }),
  });
  if (!sts.ok) throw new Error(`Google STS refused the Vercel OIDC token (${sts.status}): ${(await sts.text()).slice(0, 300)}`);
  const federated = ((await sts.json()) as { access_token?: string }).access_token;
  if (!federated) throw new Error("Google STS returned no access token.");
  const iam = await f(`https://iamcredentials.googleapis.com/v1/projects/-/serviceAccounts/${FCM_SENDER}:generateAccessToken`, {
    method: "POST",
    headers: { "Content-Type": "application/json", Authorization: `Bearer ${federated}` },
    body: JSON.stringify({ scope: ["https://www.googleapis.com/auth/firebase.messaging"], lifetime: "3600s" }),
  });
  if (!iam.ok) throw new Error(`Impersonating ${FCM_SENDER} failed (${iam.status}): ${(await iam.text()).slice(0, 300)}`);
  const j = (await iam.json()) as { accessToken?: string; expireTime?: string };
  if (!j.accessToken) throw new Error("generateAccessToken returned no token.");
  const expires = Date.parse(j.expireTime ?? "") || now + 3600_000;
  cached = { token: j.accessToken, until: expires - 5 * 60_000 };
  return j.accessToken;
}

/**
 * The FCM v1 message for one notification: data only, so the Android app draws the notification
 * itself (and can route the tap). It reads title, body, path (an app path such as /b/<board>/t/<task>)
 * and badge; tag and taskKey come along for grouping. Values are strings, as FCM requires.
 */
export function fcmBody(m: FcmMessage) {
  const data: Record<string, string> = { title: m.title.slice(0, 200), body: m.body.slice(0, 1000), path: m.url ?? "/inbox" };
  if (m.tag) data.tag = m.tag;
  if (m.taskKey) data.taskKey = m.taskKey;
  if (typeof m.badge === "number") data.badge = String(m.badge);
  return {
    message: {
      token: m.token,
      data,
      android: { priority: "high", ttl: "3600s", ...(m.tag ? { collapse_key: m.tag.slice(0, 64) } : {}) },
    },
  };
}

/** True when FCM says the token no longer belongs to an install (drop it). */
export function isUnregistered(status: number, body: string): boolean {
  if (status === 404 || /"UNREGISTERED"/.test(body)) return true;
  return status === 400 && /not a valid FCM registration token/i.test(body);
}

/** Sends each message; one failing token never stops the others. */
export async function sendFcm(messages: FcmMessage[], accessToken: string, f: Fetch = fetch): Promise<FcmResult[]> {
  const url = `https://fcm.googleapis.com/v1/projects/${FCM_PROJECT_ID}/messages:send`;
  return Promise.all(messages.map(async (m) => {
    try {
      const res = await f(url, {
        method: "POST",
        headers: { "Content-Type": "application/json", Authorization: `Bearer ${accessToken}` },
        body: JSON.stringify(fcmBody(m)),
      });
      if (res.ok) return { token: m.token, ok: true, unregistered: false, status: res.status };
      const text = await res.text();
      // An expired or revoked access token: forget it so the next call gets a new one.
      if (res.status === 401) resetFcmToken();
      return { token: m.token, ok: false, unregistered: isUnregistered(res.status, text), status: res.status, error: text.slice(0, 200) };
    } catch (e) {
      return { token: m.token, ok: false, unregistered: false, status: 0, error: String(e).slice(0, 200) };
    }
  }));
}
