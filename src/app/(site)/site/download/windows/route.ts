/* taskeni.app/download/windows: the windows app is paused (owner, 2026-12-01; PAUSED in src/site/apps.ts), so
   old links land on the browser card of the download page. The download code is in git history
   (before this change) for when the app comes back; its release feed on Blob is untouched. */
export function GET() {
  // A relative Location keeps the visitor on the host they came from (the site, behind its rewrite).
  return new Response(null, { status: 302, headers: { Location: "/download#all" } });
}
