import { defineConfig, globalIgnores } from "eslint/config";
import nextVitals from "eslint-config-next/core-web-vitals";
import nextTs from "eslint-config-next/typescript";

const eslintConfig = defineConfig([
  ...nextVitals,
  ...nextTs,
  {
    // The marketing site lives under /site internally and is reached through host rewrites
    // (next.config.ts), so its internal links are plain <a> page loads, not <Link>.
    files: ["src/site/**", "src/app/(site)/**"],
    rules: { "@next/next/no-html-link-for-pages": "off" },
  },
  // Override default ignores of eslint-config-next.
  globalIgnores([
    // Default ignores of eslint-config-next:
    ".next/**",
    "out/**",
    "build/**",
    "next-env.d.ts",
    // Reference material downloaded from the Claude Design project, not app code.
    "design-reference/**",
    // Method bodies spliced into src/app-view/controller.jsx by scripts/port-controller.py.
    "scripts/controller-overrides/**",
    "convex/_generated/**",
    "apple/**",
    ".claude/**",
  ]),
]);

export default eslintConfig;
