// Browser side of Sentry (see src/sentry/options.ts). No Session Replay.
import * as Sentry from "@sentry/nextjs";
import { common } from "./sentry/options";

Sentry.init({
  ...common,
  // Noise from browser extensions and the network, not from Taskeni.
  ignoreErrors: ["ResizeObserver loop limit exceeded", "ResizeObserver loop completed with undelivered notifications", "Non-Error promise rejection captured"],
  denyUrls: [/^chrome-extension:\/\//, /^moz-extension:\/\//, /^safari-(web-)?extension:\/\//],
});

export const onRouterTransitionStart = Sentry.captureRouterTransitionStart;
