/*
 * The web app bundled inside the iPhone and iPad app (see docs/IOS_HYBRID_PLAN.md). The same app
 * as app.taskeni.app's (src/app/(app)), served by the app itself from taskeni-app://app, so it
 * opens instantly and offline and no code is downloaded. Built by `npm run build:ios-web`.
 */
import { createRoot } from "react-dom/client";
import * as Sentry from "@sentry/react";
import "../src/app/globals.css";
import "./fonts.css";
import { ConvexClientProvider } from "../src/app/ConvexClientProvider";
import { GlobalContextMenu } from "../src/app/GlobalContextMenu";
import { THEME_BOOT_SCRIPT } from "../src/app-view/features/theme";
import { common } from "../src/sentry/options";
import Router from "./Router";

// The saved theme before the first paint (as the Next layout's inline script does).
new Function(THEME_BOOT_SCRIPT)();

Sentry.init({
  ...common,
  ignoreErrors: ["ResizeObserver loop limit exceeded", "ResizeObserver loop completed with undelivered notifications", "Non-Error promise rejection captured"],
});

createRoot(document.getElementById("root")!).render(
  <>
    <ConvexClientProvider><Router /></ConvexClientProvider>
    <GlobalContextMenu />
  </>,
);
