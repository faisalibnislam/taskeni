import { androidRelease } from "@/site/androidRelease";

/* taskeni.app/download/android: the newest Android APK (the download page links here). */
export async function GET() {
  const release = await androidRelease();
  // A relative Location keeps the visitor on the host they came from (the site, behind its rewrite).
  if (!release) return new Response(null, { status: 302, headers: { Location: "/download#android" } });
  return new Response(null, { status: 302, headers: { Location: release.apk.url, "Cache-Control": "public, max-age=60" } });
}
