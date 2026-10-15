import type { Metadata } from "next";
import { Suspense } from "react";
import VerifyEmail from "./VerifyEmail";

export const metadata: Metadata = { title: "Confirm your email · Taskeni", robots: { index: false } };

// The token comes from the query string, so the client part sits in a Suspense boundary (Cache Components).
export default function VerifyPage() {
  return (
    <Suspense fallback={null}>
      <VerifyEmail />
    </Suspense>
  );
}
