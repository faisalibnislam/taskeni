import { httpRouter } from "convex/server";
import { auth } from "./auth";
import { mcp } from "./mcp";
import { handle as restApi } from "./rest";
import { icalFeed } from "./platform";
import { webhook as githubWebhook } from "./github";
import { events as slackEvents, interactivity as slackInteractivity, oauthCallback as slackOAuth } from "./slack";
import { webhook as resendWebhook } from "./inbound";
import { contact } from "./support";
import { webhook as polarWebhook } from "./billing";

const http = httpRouter();

auth.addHttpRoutes(http);

// MCP server (+ OAuth discovery and authorization routes) at /mcp.
mcp.registerRoutes(http);

// REST API v1 with personal access tokens.
for (const method of ["GET", "POST", "PATCH"] as const) http.route({ pathPrefix: "/api/v1/", method, handler: restApi });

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
