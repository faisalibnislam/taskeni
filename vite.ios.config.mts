/*
 * Builds the web app bundled inside the iPhone and iPad app (ios-web/, docs/IOS_HYBRID_PLAN.md)
 * into apple/iOS/WebApp, which the app serves from taskeni-app://app.
 *
 *   npm run build:ios-web
 *
 * Production backend unless TASKENI_CONVEX_URL is set (a dev deployment for local testing).
 */
import { readFileSync } from "node:fs";
import path from "node:path";
import tailwindcss from "@tailwindcss/vite";
import { defineConfig } from "vite";

const root = import.meta.dirname;
const convexUrl = process.env.TASKENI_CONVEX_URL || "https://intent-heron-742.convex.cloud";
const env: Record<string, string> = {
  NEXT_PUBLIC_CONVEX_URL: convexUrl,
  NEXT_PUBLIC_CONVEX_SITE_URL: convexUrl.replace(/\.convex\.cloud$/, ".convex.site"),
  NEXT_PUBLIC_APP_URL: process.env.TASKENI_APP_URL || "https://app.taskeni.app",
  NEXT_PUBLIC_SENTRY_DSN: process.env.TASKENI_SENTRY_DSN ?? "https://ebe26f1d12be1161845d0b2321523fa4@o4512269877641216.ingest.us.sentry.io/4512523607277568",
  NEXT_PUBLIC_TASKENI_VERSION: readFileSync(path.join(root, "VERSION"), "utf8").trim(),
  NEXT_PUBLIC_VERCEL_ENV: "production",
  VERCEL_ENV: "production",
  NODE_ENV: "production",
};

export default defineConfig({
  root: path.join(root, "ios-web"),
  base: "/",
  publicDir: path.join(root, "public"),
  plugins: [tailwindcss()],
  resolve: {
    alias: [
      { find: /^@\//, replacement: path.join(root, "src") + "/" },
      { find: /^next\/dynamic$/, replacement: path.join(root, "ios-web/shims/next-dynamic.tsx") },
      { find: /^next\/navigation$/, replacement: path.join(root, "ios-web/shims/next-navigation.ts") },
      { find: /^@sentry\/nextjs$/, replacement: "@sentry/react" },
    ],
  },
  define: Object.fromEntries([
    ...Object.entries(env).map(([k, v]) => [`process.env.${k}`, JSON.stringify(v)]),
    ["process.env.PERF", "undefined"],
  ]),
  esbuild: { jsx: "automatic" },
  build: {
    outDir: path.join(root, "apple/iOS/WebApp"),
    emptyOutDir: true,
    target: "safari18",
    sourcemap: false,
    chunkSizeWarningLimit: 4000,
  },
});
