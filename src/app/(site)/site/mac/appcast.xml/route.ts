import { macAppcast } from "@/site/macRelease";

/*
 * taskeni.app/mac/appcast.xml: the Sparkle feed installed Mac apps check (SUFeedURL). Served from
 * our own domain so the storage behind it can change without breaking anyone's updates.
 */
export async function GET() {
  const xml = await macAppcast();
  if (!xml) return new Response("No releases yet.", { status: 404, headers: { "Cache-Control": "public, max-age=60" } });
  return new Response(xml, { headers: { "Content-Type": "application/xml; charset=utf-8", "Cache-Control": "public, max-age=300" } });
}
