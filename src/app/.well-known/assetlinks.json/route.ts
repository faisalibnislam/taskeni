import { assetLinks } from "@/site/appLinks";

/* Android App Links and password sharing (src/site/appLinks.ts). */
export async function GET() {
  return new Response(JSON.stringify(assetLinks()), { headers: { "Content-Type": "application/json", "Cache-Control": "public, max-age=3600" } });
}
