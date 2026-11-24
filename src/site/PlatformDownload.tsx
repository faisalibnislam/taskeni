"use client";

/*
 * Download buttons that know the visitor's platform (src/site/apps.ts). The server renders the
 * neutral version ("Get the apps", every app in the usual order); after load the visitor's own
 * app moves first and the button names it, so nothing differs between server and first paint.
 */
import { useEffect, useState, type CSSProperties } from "react";
import { detectPlatform, ordered, type AppEntry, type Platform } from "./apps";
import { Icon } from "./ui";

export function usePlatform(): Platform | null {
  const [platform, setPlatform] = useState<Platform | null>(null);
  useEffect(() => {
    const nav = navigator as Navigator & { userAgentData?: { platform?: string } };
    // Read once after mount: the server can't know it, and it never changes for a visit.
    // eslint-disable-next-line react-hooks/set-state-in-effect
    setPlatform(detectPlatform(nav.userAgent, nav.userAgentData?.platform ?? "", nav.maxTouchPoints || 0));
  }, []);
  return platform;
}

/**
 * The visitor's download when their platform has a live app ("Download for Windows"), otherwise
 * a link to all the apps.
 */
export function DownloadButton({ apps, className, style, fallbackLabel = "Get the apps", fallbackHref = "/download", iconSize = 16 }: {
  apps: AppEntry[]; className?: string; style?: CSSProperties; fallbackLabel?: string; fallbackHref?: string; iconSize?: number;
}) {
  const platform = usePlatform();
  const mine = apps.find((a) => a.id === platform && a.live && a.id !== "web");
  // Direct downloads start a file; a card link or store page opens normally.
  const file = !!mine && mine.href.startsWith("/download/");
  return (
    <a className={className} style={style} href={mine ? mine.href : fallbackHref} download={file || undefined}>
      {mine ? <Icon name="download" size={iconSize} /> : null}
      {mine ? mine.action : fallbackLabel}
    </a>
  );
}

/** Every app as a pill, the visitor's first; apps not out yet say "Soon". */
export function AppPills({ apps, className, soonClassName }: { apps: AppEntry[]; className?: string; soonClassName?: string }) {
  const platform = usePlatform();
  return (
    <ul className={className}>
      {ordered(apps, platform).map((a) => (
        <li key={a.id}>
          {/* A pill opens the app's card on the download page; only the buttons start a file. */}
          <a href={a.href.startsWith("/download/") ? `/download#${a.id}` : a.href} aria-label={a.live ? (a.id === "web" ? a.action : `${a.name}: ${a.action}`) : `${a.name}: coming soon`}>
            <Icon name={a.icon} size={18} />{a.id === "web" ? "Web" : a.name}
            {a.live ? null : <span className={soonClassName}>Soon</span>}
          </a>
        </li>
      ))}
    </ul>
  );
}
