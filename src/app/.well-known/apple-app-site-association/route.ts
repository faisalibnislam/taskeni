import { appleAppSiteAssociation, isSiteHost } from "@/site/appLinks";

/* Universal links and password autofill for the iOS app (src/site/appLinks.ts). JSON, no
   extension, no redirect, as Apple's CDN expects. */
export async function GET(req: Request) {
  const body = appleAppSiteAssociation(!isSiteHost(req.headers.get("host")));
  return new Response(JSON.stringify(body), { headers: { "Content-Type": "application/json", "Cache-Control": "public, max-age=3600" } });
}
