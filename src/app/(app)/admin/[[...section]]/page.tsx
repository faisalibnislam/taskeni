import type { Metadata } from "next";
import AdminEntry from "@/admin/AdminEntry";

export const metadata: Metadata = { title: "Admin · Taskeni", robots: { index: false, follow: false } };

/* The admin panel (/admin/…): a client app like the main one, gated to ADMIN_EMAILS with 2FA. */
export default function AdminPage() {
  return <AdminEntry />;
}
