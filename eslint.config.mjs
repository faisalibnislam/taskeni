import { defineConfig, globalIgnores } from "eslint/config";
import nextVitals from "eslint-config-next/core-web-vitals";
import nextTs from "eslint-config-next/typescript";

const eslintConfig = defineConfig([
  ...nextVitals,
  ...nextTs,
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
  ]),
]);

export default eslintConfig;
