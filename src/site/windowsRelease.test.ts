import { describe, expect, it } from "vitest";
import { WINDOWS_DOWNLOADS, parseWindowsRelease, windowsLabel } from "./windowsRelease";

// The shape of the live feed (2026-11-24, build 653), without the updater signatures.
const feed = {
  version: "1.3.7",
  pub_date: "2026-11-24T08:26:43Z",
  platforms: { "windows-x86_64": { url: `${WINDOWS_DOWNLOADS}/b653/Taskeni-1.3.07-Setup.exe`, signature: "x" } },
  displayVersion: "1.3.07",
  build: 653,
  exe: { url: `${WINDOWS_DOWNLOADS}/b653/Taskeni-1.3.07-Setup.exe`, size: 2362845, sha256: "3134" },
  msi: { url: `${WINDOWS_DOWNLOADS}/b653/Taskeni-1.3.07.msi`, size: 3256320, sha256: "e617" },
  minimumSystemVersion: "10.0.17763",
};

describe("parseWindowsRelease", () => {
  it("reads the feed", () => {
    expect(parseWindowsRelease(feed)).toEqual({
      version: "1.3.07", build: 653, publishedAt: "2026-11-24T08:26:43Z", minimumSystemVersion: "10.0.17763",
      exe: feed.exe, msi: feed.msi,
    });
  });

  it("drops installers outside our store or of the wrong kind", () => {
    const r = parseWindowsRelease({ ...feed, exe: { url: "https://evil.example/Setup.exe" }, msi: { url: `${WINDOWS_DOWNLOADS}/b653/x.exe` } });
    expect(r).toBeNull();
    expect(parseWindowsRelease({ ...feed, msi: null })!.msi).toBeNull();
  });

  it("is null for junk", () => {
    expect(parseWindowsRelease(null)).toBeNull();
    expect(parseWindowsRelease({ exe: feed.exe })).toBeNull();
  });
});

describe("windowsLabel", () => {
  it("names the minimum Windows", () => {
    expect(windowsLabel("10.0.17763")).toBe("Windows 10 version 1809 or later");
    expect(windowsLabel("10.0.22000")).toBe("Windows 11 or later");
    expect(windowsLabel("10.0.1")).toBe("Windows 10 or later");
  });
});
