import { env } from "../_generated/server";

/** The deployment's own HTTP actions origin (…convex.site), without a trailing slash. */
export function convexSiteUrl() {
  return (env.CONVEX_SITE_URL || "").replace(/\/$/, "");
}

/**
 * Public origin of the HTTP actions shown to people and agents (MCP server, REST API, GitHub
 * webhook, calendar feed): PUBLIC_SITE_URL when set (the custom domain, https://mcp.taskeni.app),
 * otherwise the deployment's own …convex.site URL. Both hosts serve the same routes.
 */
export function publicSiteUrl() {
  return (env.PUBLIC_SITE_URL || convexSiteUrl()).replace(/\/$/, "");
}
