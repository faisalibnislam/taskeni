import type { NextRequest } from "next/server";

/*
 * The end of "Continue with Google" started from the Mac, iPhone or iPad app. The sign-in itself
 * runs in a browser (the Mac's default browser, the system sign-in sheet on iPhone and iPad); the
 * backend sends that browser here with ?path=<page>&code=<code>, and
 * this page hands the code to the app (taskeni://auth-callback), which finishes the sign-in with
 * the verifier its own window kept. The code is useless without that verifier.
 *
 * A plain route (not a page) on purpose: the app's pages would try to use ?code= themselves.
 */
const esc = (s: string) => s.replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c]!);

export function GET(req: NextRequest) {
  const code = req.nextUrl.searchParams.get("code") ?? "";
  const path = req.nextUrl.searchParams.get("path") ?? "/signin";
  const ok = /^[A-Za-z0-9_-]{1,512}$/.test(code);
  const back = "taskeni://auth-callback?path=" + encodeURIComponent(path.startsWith("/") && !path.startsWith("//") ? path : "/signin") + "&code=" + encodeURIComponent(code);
  // The iPhone/iPad sign-in sheet and Android Custom Tabs close on this redirect without showing anything.
  if (ok && req.nextUrl.searchParams.get("app") === "ios") {
    return new Response(null, { status: 302, headers: { Location: back, "Cache-Control": "no-store", "Referrer-Policy": "no-referrer" } });
  }
  const body = ok
    ? `<h1>You're signed in</h1><p>Taskeni will open and finish signing you in. You can close this tab afterwards.</p><a class="btn" href="${esc(back)}">Return to Taskeni</a>`
    : `<h1>Sign-in didn't finish</h1><p>Go back to the Taskeni app and choose Continue with Google again.</p>`;
  const html = `<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex"><meta name="referrer" content="no-referrer"><title>Taskeni</title>
<style>
:root{color-scheme:light dark;--bg:#EEF0EE;--panel:#FFFFFF;--fg:#1E2120;--muted:#4F5652;--btn:#1E2120;--on:#FFFFFF}
@media (prefers-color-scheme:dark){:root{--bg:#121514;--panel:#1B1F1D;--fg:#EEF2EF;--muted:#BFC6C1;--btn:#EEF2EF;--on:#121514}}
body{margin:0;min-height:100vh;display:grid;place-items:center;background:var(--bg);color:var(--fg);font:15px/1.5 -apple-system,system-ui,sans-serif}
main{max-width:380px;margin:24px;padding:32px;border-radius:14px;background:var(--panel);text-align:center;box-shadow:0 10px 30px rgba(30,33,32,.08)}
img{width:40px;height:40px;display:block;margin:0 auto 16px}
h1{font-size:20px;font-weight:500;margin:0 0 8px}p{color:var(--muted);margin:0 0 22px}
.btn{display:inline-block;padding:11px 18px;border-radius:8px;background:var(--btn);color:var(--on);text-decoration:none;font-weight:600}
.btn:focus-visible{outline:2px solid var(--fg);outline-offset:3px}
</style></head><body><main><img src="/brand/taskeni-mark.svg" alt="">${body}</main>
${ok ? `<script>setTimeout(function(){location.href=${JSON.stringify(back)}},300)</script>` : ""}
</body></html>`;
  return new Response(html, { headers: { "Content-Type": "text/html; charset=utf-8", "Cache-Control": "no-store", "Referrer-Policy": "no-referrer" } });
}
