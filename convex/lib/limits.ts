import { HOUR, MINUTE, RateLimiter } from "@convex-dev/rate-limiter";
import { components } from "../_generated/api";

/** Rate limits for everything reachable from outside the app (API, MCP, forms, inbound email, AI). */
export const limits = new RateLimiter(components.rateLimiter, {
  // Sharded: the native apps send several requests at once with one token, and one bucket row per
  // token made them conflict (OCC retries). Same totals, split over shards (rate-limiter README).
  apiRead: { kind: "token bucket", rate: 300, period: MINUTE, capacity: 60, shards: 4 },
  apiWrite: { kind: "token bucket", rate: 60, period: MINUTE, capacity: 20, shards: 2 },
  formSubmit: { kind: "token bucket", rate: 10, period: HOUR, capacity: 5 },
  formSubmitGlobal: { kind: "token bucket", rate: 200, period: HOUR, capacity: 50 },
  // Votes on a request page: per email per form, and a ceiling per form.
  formVote: { kind: "token bucket", rate: 30, period: HOUR, capacity: 10 },
  formVoteGlobal: { kind: "token bucket", rate: 600, period: HOUR, capacity: 100 },
  // …and per request, so made-up addresses can't pile votes onto one request (no IP reaches a mutation).
  formVoteTask: { kind: "token bucket", rate: 60, period: HOUR, capacity: 20 },
  inboundEmail: { kind: "token bucket", rate: 60, period: HOUR, capacity: 20 },
  aiCall: { kind: "token bucket", rate: 30, period: MINUTE, capacity: 10 },
  // Smart search queries (embedding the query costs no credits, so it's capped per person instead).
  smartSearch: { kind: "token bucket", rate: 20, period: MINUTE, capacity: 8 },
  // Client share link views: once per visitor session per link, and a ceiling per link.
  shareViewVisitor: { kind: "fixed window", rate: 1, period: 12 * HOUR },
  shareViewLink: { kind: "token bucket", rate: 120, period: HOUR, capacity: 30 },
  // The website's contact form and mail to support@ (convex/support.ts).
  contactForm: { kind: "token bucket", rate: 5, period: HOUR, capacity: 3 },
  contactGlobal: { kind: "token bucket", rate: 100, period: HOUR, capacity: 30 },
  supportForward: { kind: "token bucket", rate: 200, period: HOUR, capacity: 50 },
});
