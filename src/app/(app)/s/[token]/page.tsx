import type { Metadata } from "next";
import { Suspense } from "react";
import ShareView from "./ShareView";

// Client share links are hidden from search engines (also sent as an X-Robots-Tag header, next.config.ts).
export const metadata: Metadata = {
  title: "Shared board · Taskeni",
  robots: { index: false, follow: false, nocache: true, googleBot: { index: false, follow: false } },
  referrer: "no-referrer",
};

type Params = { params: Promise<{ token: string }> };

// Public: no sign-in and no app shell. The token is request-specific, so it is read inside a
// Suspense boundary (Cache Components).
export default function SharePage({ params }: Params) {
  return (
    <Suspense fallback={null}>
      <Share params={params} />
    </Suspense>
  );
}

async function Share({ params }: Params) {
  const { token } = await params;
  return <ShareView token={token} />;
}
