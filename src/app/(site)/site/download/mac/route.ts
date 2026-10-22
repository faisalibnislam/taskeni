import { NextResponse } from "next/server";
import { macRelease } from "@/site/macRelease";

/* taskeni.app/download/mac: always the newest Mac disk image (the download page links here). */
export async function GET(req: Request) {
  const release = await macRelease();
  if (!release) return NextResponse.redirect(new URL("/download", req.url), 302);
  return NextResponse.redirect(release.url, { status: 302, headers: { "Cache-Control": "public, max-age=60" } });
}
