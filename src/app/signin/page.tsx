import type { Metadata } from "next";
import AuthScreen from "@/auth-view/AuthScreen";

export const metadata: Metadata = { title: "Sign in · Taskeni" };

export default function SignInPage() {
  return <AuthScreen initialStep="signin" />;
}
