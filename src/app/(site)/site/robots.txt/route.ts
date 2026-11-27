import { SITE_URL } from "@/site/ui";


/* taskeni.app/robots.txt. The internal /site/ paths stay out of search, except the share images,
   which X, LinkedIn and Facebook only fetch when robots.txt allows them. */
export function GET() {
  return new Response(`User-agent: *\nAllow: /\nAllow: /site/*opengraph-image\nDisallow: /site/\n\nSitemap: ${SITE_URL}/sitemap.xml\n`, { headers: { "Content-Type": "text/plain" } });
}
