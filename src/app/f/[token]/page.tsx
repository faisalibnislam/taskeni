import type { Metadata } from "next";
import { Suspense } from "react";
import RequestForm from "./RequestForm";

export const metadata: Metadata = { title: "Send a request · Taskeni", robots: { index: false } };

type Params = { params: Promise<{ token: string }> };

// Public: no sign-in and no app shell. The token is request-specific, so it is read inside a
// Suspense boundary (Cache Components).
export default function FormPage({ params }: Params) {
  return (
    <Suspense fallback={null}>
      <Form params={params} />
    </Suspense>
  );
}

async function Form({ params }: Params) {
  const { token } = await params;
  return <RequestForm token={token} />;
}
