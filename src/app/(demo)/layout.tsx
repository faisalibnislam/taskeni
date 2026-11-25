import type { Metadata } from "next";
import { Geist } from "next/font/google";
import "../globals.css";

// Self-hosted by next/font under the family name "Geist", which the design names directly.
const geist = Geist({ subsets: ["latin"], display: "swap" });

/* Root layout for the landing page's live demo (/demo): the app's styles, no Convex connection. */

export const metadata: Metadata = {
  title: "Taskeni demo",
  robots: { index: false, follow: false },
};

export default function DemoLayout({ children }: Readonly<{ children: React.ReactNode }>) {
  return (
    <html lang="en" data-theme="light" className={geist.className}>
      <body>{children}</body>
    </html>
  );
}
