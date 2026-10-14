import type { Metadata } from "next";
import { Suspense } from "react";
import ConnectAgent from "./ConnectAgent";

export const metadata: Metadata = { title: "Connect an agent · Taskeni", robots: { index: false } };

// Reads ?request= on the client, so it sits in a Suspense boundary (Cache Components).
// next.config.ts sends frame-ancestors 'none' for this route.
export default function ConnectPage() {
  return (
    <Suspense fallback={null}>
      <ConnectAgent />
    </Suspense>
  );
}
