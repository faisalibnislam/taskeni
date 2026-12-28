import { httpRouter } from "convex/server";
import { httpAction } from "./_generated/server";
import { auth } from "./auth";
import { registerConnectRoutes } from "./connectApps";
import { handle as restApi } from "./rest";
import { icalFeed } from "./platform";
import { webhook as githubWebhook } from "./github";
import { events as slackEvents, interactivity as slackInteractivity, oauthCallback as slackOAuth } from "./slack";
import { webhook as resendWebhook } from "./inbound";
import { contact } from "./support";
import { webhook as polarWebhook } from "./billing";

const http = httpRouter();

/*
 * Convex Auth's routes, with one change: its OAuth cookies (state, PKCE verifier, nonce, where to
 * return) are set SameSite=None; Secure; Partitioned, and Safari's engine (every iPhone and iPad
 * sign-in, and Safari on the Mac) doesn't send a partitioned cookie on the redirect back from
 * Google or Apple, so the backend asks for the token without its verifier and Google refuses.
 * The routes are registered on a side router and copied here with "Partitioned" taken off their
 * Set-Cookie headers (also on the ones that clear the cookies, so they still match).
 */
const authRoutes = httpRouter();
auth.addHttpRoutes(authRoutes);
type RawHandler = (ctx: unknown, request: Request) => Promise<Response>;
for (const [path, method, handler] of authRoutes.getRoutes()) {
  const inner = (handler as unknown as { _handler: RawHandler })._handler;
  const wrapped = httpAction(async (ctx, request) => withoutPartitioned(await inner(ctx, request)));
  if (path.endsWith("*")) http.route({ pathPrefix: path.slice(0, -1), method, handler: wrapped });
  else http.route({ path, method, handler: wrapped });
}

function withoutPartitioned(res: Response): Response {
  const cookies = res.headers.getSetCookie();
  if (!cookies.some((c) => /;\s*partitioned/i.test(c))) return res;
  const headers = new Headers(res.headers);
  headers.delete("set-cookie");
  for (const c of cookies) headers.append("set-cookie", c.replace(/;\s*partitioned/gi, ""));
  return new Response(res.body, { status: res.status, statusText: res.statusText, headers });
}

// MCP server (+ OAuth discovery and authorization routes, for agents and for the REST API) at /mcp.
registerConnectRoutes(http);

// REST API v1 with personal access tokens.
for (const method of ["GET", "POST", "PATCH", "DELETE"] as const) http.route({ pathPrefix: "/api/v1/", method, handler: restApi });

// Calendar subscription feed: /ical/<secret>.ics
http.route({ pathPrefix: "/ical/", method: "GET", handler: icalFeed });

// Integrations.
http.route({ path: "/github/webhook", method: "POST", handler: githubWebhook });
http.route({ path: "/slack/oauth", method: "GET", handler: slackOAuth });
http.route({ path: "/slack/events", method: "POST", handler: slackEvents });
http.route({ path: "/slack/interactivity", method: "POST", handler: slackInteractivity });

// The website's contact form (taskeni.app/contact).
for (const method of ["POST", "OPTIONS"] as const) http.route({ path: "/contact", method, handler: contact });

// Polar: subscriptions and AI top-up orders.
http.route({ path: "/polar/events", method: "POST", handler: polarWebhook });

// Resend: inbound email-to-task and delivery events.
http.route({ path: "/resend/webhook", method: "POST", handler: resendWebhook });

export default http;
