import type { Metadata, Viewport } from "next";
import { Geist } from "next/font/google";
import "../globals.css";
import { ConvexClientProvider } from "../ConvexClientProvider";
import { THEME_BOOT_SCRIPT } from "@/app-view/features/theme";
import { GlobalContextMenu } from "../GlobalContextMenu";
import MacShell from "@/app-view/features/MacShell";

/*
 * Geist, self-hosted by next/font (downloaded at build time, served from this origin, the Latin
 * file preloaded) under the family name "Geist", which the design names directly. It used to be a
 * Google Fonts stylesheet: a render-blocking request to two more origins before the first paint.
 */
const geist = Geist({ subsets: ["latin"], display: "swap" });

export const metadata: Metadata = {
  title: "Taskeni",
  description: "Task management for teams that work across development, design, and marketing.",
  icons: { icon: "/brand/taskeni-mark.svg", apple: "/icons/apple-touch-icon.png" },
  appleWebApp: { capable: true, title: "Taskeni", statusBarStyle: "default" },
};

export const viewport: Viewport = {
  width: "device-width",
  initialScale: 1,
  // The page runs edge to edge (under the notch and home indicator) and pads itself with
  // env(safe-area-inset-*) (src/styles/responsive.css).
  viewportFit: "cover",
  themeColor: [
    { media: "(prefers-color-scheme: light)", color: "#EEF0EE" },
    { media: "(prefers-color-scheme: dark)", color: "#121514" },
  ],
};

export default function RootLayout({ children }: Readonly<{ children: React.ReactNode }>) {
  return (
    <html lang="en" suppressHydrationWarning className={geist.className}>
      <head>
        {/* Applies the saved theme before first paint (no light flash in dark mode). */}
        <script dangerouslySetInnerHTML={{ __html: THEME_BOOT_SCRIPT }} />
      </head>
      <body>
        <ConvexClientProvider>{children}</ConvexClientProvider>
        <GlobalContextMenu />
        {/* The Mac app's window chrome; renders nothing elsewhere. */}
        <MacShell />
      </body>
    </html>
  );
}
