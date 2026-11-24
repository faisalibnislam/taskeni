import { defineApp } from "convex/server";
import { v } from "convex/values";
import mcp from "@convex-dev/mcp/convex.config.js";
import rateLimiter from "@convex-dev/rate-limiter/convex.config.js";
import presence from "@convex-dev/presence/convex.config";

/*
 * Components and typed environment variables. Every integration is optional: when its variables
 * are missing the feature reports itself as "not configured" instead of failing.
 */
const app = defineApp({
  env: {
    // Public URL of the web app (links in emails, consent page, iCal).
    APP_URL: v.optional(v.string()),
    // Public origin of the HTTP actions (MCP server, REST API, webhooks, iCal), e.g. the custom
    // domain https://mcp.taskeni.app. Unset: the deployment's own CONVEX_SITE_URL.
    PUBLIC_SITE_URL: v.optional(v.string()),
    // Email, all through Resend. RESEND_API_KEY sends; RESEND_INBOUND_KEY (full access) reads received
    // mail for email-to-task; RESEND_WEBHOOK_SECRET verifies Resend's signed webhooks.
    // EMAIL_DEV_TO redirects every message to one inbox while testing.
    RESEND_API_KEY: v.optional(v.string()),
    RESEND_INBOUND_KEY: v.optional(v.string()),
    RESEND_WEBHOOK_SECRET: v.optional(v.string()),
    EMAIL_FROM: v.optional(v.string()),
    EMAIL_DEV_TO: v.optional(v.string()),
    EMAIL_DEV_LOG: v.optional(v.string()),
    INBOUND_EMAIL_DOMAIN: v.optional(v.string()),
    // Where the website's contact form and mail to support@/hello@ <INBOUND_EMAIL_DOMAIN> are forwarded.
    SUPPORT_EMAIL_TO: v.optional(v.string()),
    // Admin panel (/admin): comma-separated emails allowed in, each with two-step verification on.
    ADMIN_EMAILS: v.optional(v.string()),
    // Billing through Polar (merchant of record). POLAR_ACCESS_TOKEN is an organization token;
    // POLAR_PRODUCTS maps product keys (pro_month, credits_1000, …) to Polar product ids as JSON;
    // both, and POLAR_WEBHOOK_SECRET, are written by scripts/polar-setup.mjs. POLAR_SERVER=sandbox
    // points at sandbox-api.polar.sh.
    POLAR_ACCESS_TOKEN: v.optional(v.string()),
    POLAR_WEBHOOK_SECRET: v.optional(v.string()),
    POLAR_PRODUCTS: v.optional(v.string()),
    POLAR_SERVER: v.optional(v.string()),
    // AI (Google Gemini through Google AI Studio).
    GEMINI_API_KEY: v.optional(v.string()),
    GEMINI_MODEL: v.optional(v.string()),
    GEMINI_MODEL_FAST: v.optional(v.string()),
    // Apple Push for the iOS/Mac apps: an APNs auth key (.p8 contents), its key id, and the team id.
    APNS_KEY_ID: v.optional(v.string()),
    APNS_TEAM_ID: v.optional(v.string()),
    APNS_PRIVATE_KEY: v.optional(v.string()),
    // Sign in with Apple (convex/lib/apple.ts): the Services ID used by the website (AUTH_APPLE_ID,
    // also read by Convex Auth), the team, the Sign in with Apple key (id and .p8 contents) that
    // signs the client secret, and the iPhone/iPad app's bundle id that native identity tokens are for.
    AUTH_APPLE_ID: v.optional(v.string()),
    AUTH_APPLE_TEAM_ID: v.optional(v.string()),
    AUTH_APPLE_KEY_ID: v.optional(v.string()),
    AUTH_APPLE_PRIVATE_KEY: v.optional(v.string()),
    AUTH_APPLE_BUNDLE_ID: v.optional(v.string()),
    // Android push (FCM) goes through the web app's relay (src/app/api/push/fcm/route.ts), which
    // proves itself to Google with Vercel OIDC (no key). FCM_RELAY_SECRET is shared with Vercel
    // production; FCM_RELAY_URL defaults to https://app.taskeni.app/api/push/fcm.
    FCM_RELAY_URL: v.optional(v.string()),
    FCM_RELAY_SECRET: v.optional(v.string()),
    // Web Push.
    VAPID_PUBLIC_KEY: v.optional(v.string()),
    VAPID_PRIVATE_KEY: v.optional(v.string()),
    VAPID_SUBJECT: v.optional(v.string()),
    // Slack app.
    SLACK_CLIENT_ID: v.optional(v.string()),
    SLACK_CLIENT_SECRET: v.optional(v.string()),
    SLACK_SIGNING_SECRET: v.optional(v.string()),
  },
});
app.use(mcp);
app.use(rateLimiter);
app.use(presence);
export default app;
