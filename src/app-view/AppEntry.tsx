"use client";

import dynamic from "next/dynamic";

// The app is client-only: it measures the window, drives drag and drop, and talks to Convex over a socket.
const AppRoot = dynamic(() => import("./AppRoot"), { ssr: false });

export default function AppEntry() {
  return <AppRoot />;
}
