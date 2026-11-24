import { macRelease } from "./macRelease";
import { windowsRelease } from "./windowsRelease";
import { linuxPackage, linuxRelease } from "./linuxRelease";
import { appEntries, type AppEntry, type DesktopStatus } from "./apps";

/** Which desktop apps have a published build, from their release feeds (each cached a minute). */
export async function desktopStatus(): Promise<DesktopStatus> {
  const [mac, windows, linux] = await Promise.all([macRelease(), windowsRelease(), linuxRelease()]);
  return { mac: !!mac, windows: !!(windows && (windows.exe || windows.msi)), linux: !!linuxPackage(linux) };
}

/** Every app with its live state, for the site's server components. */
export async function siteApps(): Promise<AppEntry[]> {
  return appEntries(await desktopStatus());
}
