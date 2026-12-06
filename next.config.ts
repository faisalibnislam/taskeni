import { readFileSync } from "node:fs";
import { join } from "node:path";
import type { NextConfig } from "next";
import { withSentryConfig } from "@sentry/nextjs/config";
import { validateVersion } from "./src/shared/version";

/**
 * Taskeni's one version number (MAJOR.UPDATE.PATCH), shared with the Apple apps and read by every
 * screen through getCurrentVersion(); only scripts/release.mjs changes it. A bad value stops the build.
 */
const TASKENI_VERSION = readFileSync(join(process.cwd(), "VERSION"), "utf8").trim();
if (!validateVersion(TASKENI_VERSION)) throw new Error(`VERSION is "${TASKENI_VERSION}", not MAJOR.UPDATE.PATCH (for example 1.0.00).`);

/*
 * One project, two hosts. The marketing site (taskeni.app, and taskeni.localhost in development)
 * is served from the internal /site/* routes; everything else is the app (app.taskeni.app).
 * These are routing rules, applied before any function runs.
 */
const SITE_HOST = "(?:www\\.)?taskeni\\.app|taskeni\\.localhost";
const onSite = [{ type: "host" as const, value: SITE_HOST }];
const APP_URL = "https://app.taskeni.app";

const nextConfig: NextConfig = {
  env: { NEXT_PUBLIC_TASKENI_VERSION: TASKENI_VERSION },
  cacheComponents: true,
  partialPrefetching: true,
  turbopack: {
    rules: {
      "*.css": {
        loaders: ["@tailwindcss/turbopack"],
        as: "*.css",
      },
    },
  },
  // Lets a second signed-in session run on 127.0.0.1 next to localhost during development, and the
  // marketing site run on taskeni.localhost.
  allowedDevOrigins: ["127.0.0.1", "taskeni.localhost"],
  // No Next.js badge in the corner during development (it also showed inside the Mac app).
  devIndicators: false,
  async rewrites() {
    return {
      beforeFiles: [
        { source: "/", has: onSite, destination: "/site" },
        // Static files (_next, brand, icons, the Google Search Console verification file), the
        // landing page's live demo (/demo, the app on sample data) and /.well-known (app links,
        // src/app/.well-known) stay where they are.
        { source: "/:path((?!_next/|site(?:/|$)|demo(?:/|$)|monitoring(?:/|$)|brand/|icons/|og/|\\.well-known/|google[0-9a-f]+\\.html$).*)", has: onSite, destination: "/site/:path" },
      ],
      afterFiles: [],
      fallback: [],
    };
  },
  async redirects() {
    return [
      { source: "/:path*", has: [{ type: "host", value: "www\\.taskeni\\.app" }], destination: "https://taskeni.app/:path*", permanent: true },
      { source: "/:page(signin|signup)", has: onSite, destination: `${APP_URL}/:page`, permanent: false },
      // Search Console showed these as 404s on the site (2026-12-02). Every page links the web app's
      // manifest (src/app/manifest.ts), which only the app's host serves; and people try taskeni.app/mcp.
      { source: "/manifest.webmanifest", has: onSite, destination: `${APP_URL}/manifest.webmanifest`, permanent: false },
      { source: "/mcp", has: onSite, destination: "/features/mcp", permanent: true },
      { source: "/home-b", has: onSite, destination: "/", permanent: true },
      // The site's internal paths, reached on the app's host, go to the real site.
      { source: "/site/:path*", has: [{ type: "host", value: "app\\.taskeni\\.app" }], destination: "https://taskeni.app/:path*", permanent: true },
      // Crawlers guess /sitemap.xml on every host. On the app's host it would load the whole app
      // (and its Convex connection) for a bot, so send them to the site's real sitemap instead.
      { source: "/sitemap.xml", has: [{ type: "host", value: "app\\.taskeni\\.app" }], destination: "https://taskeni.app/sitemap.xml", permanent: true },
    ];
  },
  // The agent consent page must never be framed (clickjacking on the Allow button).
  async headers() {
    return [
      {
        source: "/connect",
        headers: [
          { key: "Content-Security-Policy", value: "frame-ancestors 'none'" },
          { key: "X-Frame-Options", value: "DENY" },
        ],
      },
      {
        // Client share links: never indexed, and the token never leaks through Referer.
        source: "/s/:token*",
        headers: [
          { key: "X-Robots-Tag", value: "noindex, nofollow" },
          { key: "Referrer-Policy", value: "no-referrer" },
        ],
      },
      {
        // The service worker must always be fresh so app updates reach installed copies.
        source: "/sw.js",
        headers: [
          { key: "Cache-Control", value: "no-cache, no-store, must-revalidate" },
          { key: "Service-Worker-Allowed", value: "/" },
        ],
      },
    ];
  },
};

/*
 * Sentry (src/sentry/options.ts). Events go through /monitoring on our own hosts so ad blockers don't
 * drop them. Source maps are uploaded only when SENTRY_AUTH_TOKEN, SENTRY_ORG and SENTRY_PROJECT are
 * set (in Vercel); without them the build is unchanged apart from the tunnel route.
 */
export default withSentryConfig(nextConfig, {
  org: process.env.SENTRY_ORG,
  project: process.env.SENTRY_PROJECT,
  authToken: process.env.SENTRY_AUTH_TOKEN,
  silent: !process.env.CI,
  telemetry: false,
  widenClientFileUpload: true,
  tunnelRoute: "/monitoring",
});
