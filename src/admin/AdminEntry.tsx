"use client";

import dynamic from "next/dynamic";

// Client-only, like the main app: it reads the path itself and talks to Convex over a socket.
const AdminApp = dynamic(() => import("./AdminApp"), { ssr: false });

export default function AdminEntry() {
  return <AdminApp />;
}
