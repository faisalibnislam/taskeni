import type { NextConfig } from "next";

const nextConfig: NextConfig = {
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
  // Lets a second signed-in session run on 127.0.0.1 next to localhost during development.
  allowedDevOrigins: ["127.0.0.1"],
};

export default nextConfig;
