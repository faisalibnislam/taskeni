import type { Metadata, Viewport } from "next";
import { Geist, Geist_Mono } from "next/font/google";
import { Analytics } from "@vercel/analytics/next";
import "@/site/site.css";
import { SiteNav } from "@/site/SiteNav";
import { SiteFooter } from "@/site/SiteFooter";
import { GlobalContextMenu } from "../GlobalContextMenu";
import { SITE_URL } from "@/site/ui";

/* Root layout for the marketing site (taskeni.app). The app has its own in (app)/layout.tsx. */

const geist = Geist({ subsets: ["latin"], variable: "--font-geist", display: "swap" });
const geistMono = Geist_Mono({ subsets: ["latin"], variable: "--font-geist-mono", display: "swap" });

export const metadata: Metadata = {
  metadataBase: new URL(SITE_URL),
  title: { default: "Taskeni: task management with every view built in", template: "%s · Taskeni" },
  description: "Task management for teams of 3 to 50: boards plus List, Table, Calendar, and Timeline views, with subtasks, time tracking, and recurring work built in. Free to start.",
  applicationName: "Taskeni",
  openGraph: { type: "website", siteName: "Taskeni", locale: "en_US", url: SITE_URL },
  twitter: { card: "summary_large_image" },
  icons: { icon: "/brand/taskeni-mark.svg", apple: "/icons/apple-touch-icon.png" },
  robots: { index: true, follow: true },
  formatDetection: { telephone: false, email: false, address: false },
};

export const viewport: Viewport = {
  themeColor: [{ media: "(prefers-color-scheme: light)", color: "#EEF0EE" }, { media: "(prefers-color-scheme: dark)", color: "#151817" }],
  colorScheme: "light dark",
};

export default function SiteLayout({ children }: Readonly<{ children: React.ReactNode }>) {
  return (
    <html lang="en" className={`${geist.variable} ${geistMono.variable}`}>
      <body>
        <a href="#main" className="skip-link">Skip to content</a>
        <div style={{ minHeight: "100vh", background: "var(--s-page)", overflowX: "clip" }}>
          <SiteNav />
          <main id="main">{children}</main>
          <SiteFooter />
        </div>
        <Analytics />
        <GlobalContextMenu />
      </body>
    </html>
  );
}
