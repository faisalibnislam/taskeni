"use client";

/* Last-resort error screen when a root layout itself fails. Reports to Sentry (when it's on). */
import * as Sentry from "@sentry/nextjs";
import { useEffect } from "react";

export default function GlobalError({ error, reset }: { error: Error & { digest?: string }; reset: () => void }) {
  useEffect(() => { Sentry.captureException(error); }, [error]);
  return (
    <html lang="en">
      <title>Something went wrong · Taskeni</title>
      <body style={{ margin: 0, minHeight: "100vh", display: "grid", placeItems: "center", background: "#EEF0EE", color: "#1E2120", fontFamily: "system-ui, sans-serif" }}>
        <div style={{ maxWidth: 420, padding: 24, textAlign: "center" }}>
          <h1 style={{ margin: 0, font: "500 22px/1.3 system-ui, sans-serif" }}>Something went wrong.</h1>
          <p style={{ margin: "10px 0 20px", color: "#4F5652", lineHeight: 1.5 }}>We’ve been told about it. Try again, and if it keeps happening, write to support@taskeni.app.</p>
          <button type="button" onClick={reset} style={{ height: 40, padding: "0 16px", border: 0, borderRadius: 5, background: "#1E2120", color: "#FFFFFF", font: "500 15px/1 system-ui, sans-serif", cursor: "pointer" }}>Try again</button>
        </div>
      </body>
    </html>
  );
}
