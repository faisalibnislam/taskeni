"use client";

/*
 * The site-wide right-click menu: replaces the browser's on every page (marketing site, sign-in,
 * share links). The app and the admin panel mount their own, richer host, and this one steps aside.
 */
import type { ComponentType } from "react";
import { ContextMenuHost } from "@/ds/menus/ContextMenuHost.jsx";

// The host is plain JS; its props are documented there.
const Host = ContextMenuHost as unknown as ComponentType<Record<string, unknown>>;

const APP = process.env.NEXT_PUBLIC_APP_URL || "https://app.taskeni.app";

export function GlobalContextMenu() {
  return (
    <Host
      fallback
      page={() => [
        { label: "Home", icon: "house", onSelect: () => window.location.assign("/") },
        { label: "Open Taskeni", icon: "arrow-up-right", onSelect: () => window.location.assign(APP) },
      ]}
    />
  );
}
