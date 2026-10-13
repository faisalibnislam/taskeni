import type { Metadata } from "next";
import { Suspense } from "react";
import AuthScreen from "@/auth-view/AuthScreen";

export const metadata: Metadata = { title: "Join a workspace · Taskeni" };

type Params = { params: Promise<{ token: string }> };

// The token is request-specific, so it is read inside a Suspense boundary (Cache Components).
export default function InvitePage({ params }: Params) {
  return (
    <Suspense fallback={null}>
      <Invite params={params} />
    </Suspense>
  );
}

async function Invite({ params }: Params) {
  const { token } = await params;
  return <AuthScreen initialStep="signup" inviteToken={token} />;
}
