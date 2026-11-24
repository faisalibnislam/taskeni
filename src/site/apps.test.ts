import { describe, expect, it } from "vitest";
import { appEntries, availability, detectPlatform, listNames, ordered } from "./apps";

const apps = appEntries({ mac: true, windows: true, linux: false });

describe("apps", () => {
  it("knows what's out and links coming-soon apps to their card", () => {
    expect(availability(apps)).toEqual({ live: ["Mac", "Windows", "iPhone", "iPad"], soon: ["Linux", "Android"] });
    const byId = Object.fromEntries(apps.map((a) => [a.id, a]));
    expect(byId.mac.href).toBe("/download/mac");
    expect(byId.windows.href).toBe("/download/windows");
    expect(byId.linux.href).toBe("/download#linux");
    expect(byId.ios).toMatchObject({ live: true, href: "https://testflight.apple.com/join/v23K6mRe", action: "Join the beta on TestFlight" });
    expect(byId.android).toMatchObject({ live: false, href: "/download#android", action: "Coming soon to Google Play" });
    expect(byId.web).toMatchObject({ live: true, href: "https://app.taskeni.app" });
  });

  it("detects the visitor's platform", () => {
    expect(detectPlatform("Mozilla/5.0 (Windows NT 10.0; Win64; x64)")).toBe("windows");
    expect(detectPlatform("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)")).toBe("mac");
    expect(detectPlatform("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)", "", 5)).toBe("ios"); // iPad
    expect(detectPlatform("Mozilla/5.0 (iPhone; CPU iPhone OS 26_1 like Mac OS X)")).toBe("ios");
    expect(detectPlatform("Mozilla/5.0 (Linux; Android 16; Pixel 9)")).toBe("android");
    expect(detectPlatform("Mozilla/5.0 (X11; Linux x86_64)")).toBe("linux");
    expect(detectPlatform("Mozilla/5.0 (X11; CrOS x86_64 16002.0.0)")).toBeNull();
    expect(detectPlatform("", "Windows")).toBe("windows");
  });

  it("puts the visitor's app first", () => {
    expect(ordered(apps, "linux").map((a) => a.id)).toEqual(["linux", "mac", "windows", "ios", "android", "web"]);
    expect(ordered(apps, null)).toBe(apps);
  });

  it("lists names like the copy does", () => {
    expect(listNames(["Mac"])).toBe("Mac");
    expect(listNames(["Mac", "Windows"])).toBe("Mac and Windows");
    expect(listNames(["Linux", "iPhone", "iPad"])).toBe("Linux, iPhone and iPad");
  });

  it("makes Android a download once the APK feed lists one", () => {
    const a = appEntries({ mac: true, windows: true, linux: false, android: true }).find((x) => x.id === "android")!;
    expect(a).toMatchObject({ live: true, href: "/download/android", action: "Download for Android" });
  });
});
