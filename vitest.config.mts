import { defineConfig } from "vitest/config";
import { fileURLToPath } from "node:url";

export default defineConfig({
  resolve: { alias: { "@": fileURLToPath(new URL("./src", import.meta.url)) } },
  test: {
    // Convex function tests opt into the edge runtime per file (`@vitest-environment edge-runtime`).
    environment: "node",
    include: ["convex/**/*.test.ts", "src/**/*.test.{js,jsx,ts,tsx}"],
    server: { deps: { inline: ["convex-test", /@convex-dev\//] } },
  },
});
