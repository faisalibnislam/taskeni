import { SITE_URL } from "@/site/ui";


/* taskeni.app/robots.txt. */
export function GET() {
  return new Response(`User-agent: *\nAllow: /\nDisallow: /site/\n\nSitemap: ${SITE_URL}/sitemap.xml\n`, { headers: { "Content-Type": "text/plain" } });
}
