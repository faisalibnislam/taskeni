// Server and edge side of Sentry (see src/sentry/options.ts).
import * as Sentry from "@sentry/nextjs";
import { common } from "./sentry/options";

export function register() {
  if (process.env.NEXT_RUNTIME === "nodejs" || process.env.NEXT_RUNTIME === "edge") Sentry.init(common);
}

/** Errors thrown while rendering or in route handlers and server actions. */
export const onRequestError = Sentry.captureRequestError;
