import type { Metadata } from "next";
import AuthScreen from "@/auth-view/AuthScreen";

export const metadata: Metadata = { title: "Join a workspace · Taskeni" };

export default async function InvitePage({ params }: { params: Promise<{ token: string }> }) {
  const { token } = await params;
  return <AuthScreen initialStep="signup" inviteToken={token} />;
}
