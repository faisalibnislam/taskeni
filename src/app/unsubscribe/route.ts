/*
 * /unsubscribe?t=… — the link in every Taskeni email footer.
 * GET only shows a confirm button (link scanners in mail systems prefetch GETs, which must not
 * unsubscribe anyone); POST unsubscribes — from that button, or RFC 8058 one-click
 * (List-Unsubscribe-Post) sent by mail apps. A form POST answers with the confirmation page.
 */
import { ConvexHttpClient } from "convex/browser";
import type { NextRequest } from "next/server";
import { api } from "../../../convex/_generated/api";

async function unsubscribe(token: string | null): Promise<boolean> {
  const url = process.env.NEXT_PUBLIC_CONVEX_URL;
  if (!token || !url) return false;
  try {
    return (await new ConvexHttpClient(url).mutation(api.emails.unsubscribe, { token })) === true;
  } catch {
    return false;
  }
}

const HEADERS = {
  "Cache-Control": "no-store",
  "Referrer-Policy": "no-referrer",
  "X-Robots-Tag": "noindex",
};

// Self-contained on purpose: no app bundle, fonts, or images. The tokens repeat the Pastel skin.
function page(state: "ask" | "done" | "bad", token = ""): string {
  const ok = state !== "bad";
  const title = state === "ask" ? "Stop Taskeni emails?" : ok ? "You're unsubscribed from Taskeni emails" : "That link isn't valid anymore";
  const body = state === "ask"
    ? "You'll stop getting the daily digest and notification emails. In-app notifications keep working."
    : ok
      ? "We won't email you about tasks anymore. In-app notifications still work."
      : "It may be old or already used. You can turn emails on or off in your notification settings.";
  const form = state === "ask"
    ? `<form method="post" action="/unsubscribe?t=${encodeURIComponent(token)}&form=1"><button type="submit">Unsubscribe</button></form>`
    : "";
  return `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex">
<title>${title} · Taskeni</title>
<style>
  :root { --surface-page: #EEF0EE; --surface-default: #FFFFFF; --text-primary: #1E2120; --text-secondary: #4F5652;
    --border-subtle: rgba(27, 26, 20, .08); --shadow-card: 0 10px 30px rgba(27, 26, 20, .06); --focus: rgba(245, 217, 74, .6); }
  * { box-sizing: border-box; }
  body { margin: 0; min-height: 100vh; display: flex; align-items: center; justify-content: center; padding: 40px 16px;
    background: var(--surface-page); color: var(--text-primary); font: 400 15px/1.55 system-ui, -apple-system, "Segoe UI", sans-serif; }
  main { width: 100%; max-width: 420px; padding: 32px; border-radius: 14px; background: var(--surface-default);
    border: 1px solid var(--border-subtle); box-shadow: var(--shadow-card); }
  .brand { font-weight: 600; font-size: 15px; letter-spacing: -.02em; margin: 0 0 20px; }
  h1 { font-weight: 300; font-size: 26px; line-height: 1.2; letter-spacing: -.04em; margin: 0; }
  p { color: var(--text-secondary); font-size: 14px; margin: 8px 0 22px; }
  a { color: var(--text-primary); text-decoration: underline; text-underline-offset: 3px; font-weight: 500; font-size: 14px; }
  a:focus-visible, button:focus-visible { outline: none; box-shadow: 0 0 0 3px var(--focus); border-radius: 4px; }
  button { appearance: none; border: 0; border-radius: 10px; background: #1E2120; color: #FFFFFF; font: 500 14px/1 inherit; padding: 12px 18px; cursor: pointer; margin: 0 0 18px; }
</style>
</head>
<body>
<main>
  <p class="brand">Taskeni</p>
  <h1>${title}</h1>
  <p>${body}</p>
  ${form}
  <a href="/settings/notifications">Change notification settings</a>
</main>
</body>
</html>`;
}

export async function GET(request: NextRequest) {
  const token = request.nextUrl.searchParams.get("t") || "";
  return new Response(page(token ? "ask" : "bad", token), {
    status: token ? 200 : 400,
    headers: { ...HEADERS, "Content-Type": "text/html; charset=utf-8" },
  });
}

export async function POST(request: NextRequest) {
  const ok = await unsubscribe(request.nextUrl.searchParams.get("t"));
  if (request.nextUrl.searchParams.get("form") === "1") {
    return new Response(page(ok ? "done" : "bad"), { status: ok ? 200 : 400, headers: { ...HEADERS, "Content-Type": "text/html; charset=utf-8" } });
  }
  return new Response(ok ? "You're unsubscribed from Taskeni emails." : "That link isn't valid anymore.", {
    status: 200,
    headers: { ...HEADERS, "Content-Type": "text/plain; charset=utf-8" },
  });
}
