import { HOUR, MINUTE, RateLimiter } from "@convex-dev/rate-limiter";
import { components } from "../_generated/api";

/** Rate limits for everything reachable from outside the app (API, MCP, forms, inbound email, AI). */
export const limits = new RateLimiter(components.rateLimiter, {
  apiRead: { kind: "token bucket", rate: 300, period: MINUTE, capacity: 60 },
  apiWrite: { kind: "token bucket", rate: 60, period: MINUTE, capacity: 20 },
  formSubmit: { kind: "token bucket", rate: 10, period: HOUR, capacity: 5 },
  formSubmitGlobal: { kind: "token bucket", rate: 200, period: HOUR, capacity: 50 },
  inboundEmail: { kind: "token bucket", rate: 60, period: HOUR, capacity: 20 },
  aiCall: { kind: "token bucket", rate: 30, period: MINUTE, capacity: 10 },
  // The website's contact form and mail to support@ (convex/support.ts).
  contactForm: { kind: "token bucket", rate: 5, period: HOUR, capacity: 3 },
  contactGlobal: { kind: "token bucket", rate: 100, period: HOUR, capacity: 30 },
  supportForward: { kind: "token bucket", rate: 200, period: HOUR, capacity: 50 },
});
