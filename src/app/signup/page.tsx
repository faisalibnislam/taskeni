import type { Metadata } from "next";
import AuthScreen from "@/auth-view/AuthScreen";

export const metadata: Metadata = { title: "Create your account · Taskeni" };

export default function SignUpPage() {
  return <AuthScreen initialStep="signup" />;
}
