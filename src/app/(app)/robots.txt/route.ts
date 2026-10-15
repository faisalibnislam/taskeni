
/* app.taskeni.app/robots.txt: the app is behind sign-in; only the public pages people link to are crawlable. */
export function GET() {
  return new Response("User-agent: *\nAllow: /signin\nAllow: /signup\nDisallow: /\n\nSitemap: https://taskeni.app/sitemap.xml\n", { headers: { "Content-Type": "text/plain" } });
}
