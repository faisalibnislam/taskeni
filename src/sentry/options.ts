/*
 * Sentry error tracking for the web app, its server routes and the marketing site (owner,
 * 2026-12-01). Off until NEXT_PUBLIC_SENTRY_DSN is set (a DSN is not a secret; it only lets an app
 * send events). What goes to Sentry, as the owner decided:
 *   - errors with stack traces, the release and environment, and a few breadcrumbs;
 *   - the internal user id and the workspace id (set in AppRoot.jsx), nothing else about the person:
 *     no email, no name, no IP address (sendDefaultPii off, user.ip_address dropped);
 *   - no Session Replay, no request bodies or cookies, and URLs without their query strings,
 *     because links can carry one-time tokens (sign-in codes, invites, unsubscribe links).
 * Listed as a subprocessor in src/site/content/legal/subprocessors.md.
 */
import type { ErrorEvent, Breadcrumb } from "@sentry/nextjs";

export const SENTRY_DSN = process.env.NEXT_PUBLIC_SENTRY_DSN || "";

/** Drop query strings and fragments from a URL-ish string. */
export function stripQuery(url: string | undefined): string | undefined {
  if (!url) return url;
  const cut = url.search(/[?#]/);
  return cut === -1 ? url : url.slice(0, cut);
}

/** Remove anything personal or secret an event might carry. */
export function scrubEvent(event: ErrorEvent): ErrorEvent | null {
  if (event.user) event.user = event.user.id ? { id: event.user.id } : undefined;
  if (event.request) {
    event.request.url = stripQuery(event.request.url);
    delete event.request.query_string;
    delete event.request.cookies;
    delete event.request.data;
    if (event.request.headers) {
      const keep: Record<string, string> = {};
      for (const [k, v] of Object.entries(event.request.headers)) {
        if (/^(user-agent|accept-language|referer|host)$/i.test(k)) keep[k] = k.toLowerCase() === "referer" ? stripQuery(v) ?? "" : v;
      }
      event.request.headers = keep;
    }
  }
  if (event.breadcrumbs) event.breadcrumbs = event.breadcrumbs.map(scrubBreadcrumb).filter((b): b is Breadcrumb => !!b);
  return event;
}

export function scrubBreadcrumb(b: Breadcrumb): Breadcrumb | null {
  // Console logs can contain task content; keep only warnings and errors, without their arguments.
  if (b.category === "console") {
    if (b.level !== "error" && b.level !== "warning") return null;
    return { ...b, data: undefined };
  }
  if (b.data) {
    const d = { ...b.data };
    for (const k of ["url", "from", "to"]) if (typeof d[k] === "string") d[k] = stripQuery(d[k] as string);
    return { ...b, data: d };
  }
  return b;
}

/** Options shared by the browser, Node and edge runtimes. */
export const common = {
  dsn: SENTRY_DSN,
  enabled: !!SENTRY_DSN,
  environment: process.env.NEXT_PUBLIC_VERCEL_ENV || process.env.VERCEL_ENV || process.env.NODE_ENV,
  release: process.env.NEXT_PUBLIC_TASKENI_VERSION ? `taskeni-web@${process.env.NEXT_PUBLIC_TASKENI_VERSION}` : undefined,
  sendDefaultPii: false,
  tracesSampleRate: 0,
  beforeSend: scrubEvent,
  beforeBreadcrumb: scrubBreadcrumb,
};
