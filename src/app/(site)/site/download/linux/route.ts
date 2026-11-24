import { NextResponse } from "next/server";
import { LINUX_ARCHES, LINUX_FORMATS, linuxPackage, linuxRelease, type LinuxArch, type LinuxFormat } from "@/site/linuxRelease";

/* taskeni.app/download/linux: the newest Linux package, an x86_64 AppImage unless ?format=deb|rpm
   or ?arch=aarch64 says otherwise (the download page links here). */
export async function GET(req: Request) {
  const q = new URL(req.url).searchParams;
  const format = (LINUX_FORMATS as readonly string[]).includes(q.get("format") ?? "") ? (q.get("format") as LinuxFormat) : "appimage";
  const arch = (LINUX_ARCHES as readonly string[]).includes(q.get("arch") ?? "") ? (q.get("arch") as LinuxArch) : "x86_64";
  const pkg = linuxPackage(await linuxRelease(), format, arch);
  // A relative Location keeps the visitor on the host they came from (the site, behind its rewrite).
  if (!pkg) return new Response(null, { status: 302, headers: { Location: "/download" } });
  return NextResponse.redirect(pkg.url, { status: 302, headers: { "Cache-Control": "public, max-age=60" } });
}
