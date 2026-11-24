import { windowsRelease } from "@/site/windowsRelease";

/* taskeni.app/download/windows: the newest per-user installer (.exe), or the per-machine MSI with
   ?type=msi (the download page links here). */
export async function GET(req: Request) {
  const release = await windowsRelease();
  const wantMsi = new URL(req.url).searchParams.get("type") === "msi";
  const file = release ? (wantMsi ? release.msi : release.exe) || release.exe || release.msi : null;
  // A relative Location keeps the visitor on the host they came from (the site, behind its rewrite).
  if (!file) return new Response(null, { status: 302, headers: { Location: "/download" } });
  return new Response(null, { status: 302, headers: { Location: file.url, "Cache-Control": "public, max-age=60" } });
}
