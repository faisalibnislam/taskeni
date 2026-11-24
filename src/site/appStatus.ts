import { macRelease } from "./macRelease";
import { windowsRelease } from "./windowsRelease";
import { linuxPackage, linuxRelease } from "./linuxRelease";
import { androidRelease } from "./androidRelease";
import { appEntries, type AppEntry, type DesktopStatus } from "./apps";

/** Which apps have a published build, from their release feeds (each cached a minute). */
export async function desktopStatus(): Promise<DesktopStatus> {
  const [mac, windows, linux, android] = await Promise.all([macRelease(), windowsRelease(), linuxRelease(), androidRelease()]);
  return { mac: !!mac, windows: !!(windows && (windows.exe || windows.msi)), linux: !!linuxPackage(linux), android: !!android };
}

/** Every app with its live state, for the site's server components. */
export async function siteApps(): Promise<AppEntry[]> {
  return appEntries(await desktopStatus());
}
