import type { MetadataRoute } from "next";

/* Web app manifest (served at /manifest.webmanifest and linked from <head> automatically).
   Icons are generated from public/brand/taskeni-mark.svg by `node scripts/make-icons.mjs`. */

const CREAM = "#EEF0EE"; // the sage page colour (name kept from the old palette)

export default function manifest(): MetadataRoute.Manifest {
  const shortcutIcons = [{ src: "/icons/icon-192.png", sizes: "192x192", type: "image/png" }];
  return {
    id: "/",
    name: "Taskeni",
    short_name: "Taskeni",
    description: "Task management for teams that work across development, design, and marketing.",
    start_url: "/home",
    scope: "/",
    display: "standalone",
    background_color: CREAM,
    theme_color: CREAM,
    categories: ["productivity", "business"],
    icons: [
      { src: "/icons/icon-192.png", sizes: "192x192", type: "image/png", purpose: "any" },
      { src: "/icons/icon-512.png", sizes: "512x512", type: "image/png", purpose: "any" },
      { src: "/icons/icon-maskable-512.png", sizes: "512x512", type: "image/png", purpose: "maskable" },
      { src: "/icons/icon.svg", sizes: "any", type: "image/svg+xml", purpose: "any" },
    ],
    shortcuts: [
      { name: "Add a task", short_name: "Add task", url: "/home?quickadd=1", icons: shortcutIcons },
      { name: "My tasks", url: "/my", icons: shortcutIcons },
      { name: "Notifications", short_name: "Inbox", url: "/inbox", icons: shortcutIcons },
    ],
  };
}
