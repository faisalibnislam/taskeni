import { describe, expect, it } from "vitest";
import { LINUX_DOWNLOADS, linuxPackage, parseLinuxRelease } from "./linuxRelease";

const pkg = (name: string) => ({ url: `${LINUX_DOWNLOADS}/b412/${name}`, size: 123, sha256: "ab" });
const sample = {
  version: "1.3.07", build: 412, publishedAt: "2026-11-24T10:00:00Z",
  packages: {
    appimage: { x86_64: pkg("Taskeni-1.3.07-x86_64.AppImage"), aarch64: pkg("Taskeni-1.3.07-aarch64.AppImage") },
    deb: { x86_64: pkg("taskeni_1.3.07_amd64.deb"), aarch64: pkg("taskeni_1.3.07_arm64.deb") },
    rpm: { x86_64: pkg("taskeni-1.3.07.x86_64.rpm") },
  },
  stores: { flathub: "https://flathub.org/apps/app.taskeni.Taskeni", snap: "https://evil.example/taskeni" },
};

describe("parseLinuxRelease", () => {
  it("reads every format and architecture that was published", () => {
    const r = parseLinuxRelease(sample)!;
    expect(r.version).toBe("1.3.07");
    expect(r.build).toBe(412);
    expect(linuxPackage(r)!.url).toMatch(/x86_64\.AppImage$/);
    expect(linuxPackage(r, "deb", "aarch64")!.url).toMatch(/arm64\.deb$/);
    expect(linuxPackage(r, "rpm", "aarch64")).toBeNull();
  });

  it("only keeps files in our own store with the right extension, and known store links", () => {
    const r = parseLinuxRelease({
      ...sample,
      packages: {
        appimage: { x86_64: { url: "https://evil.example/Taskeni.AppImage" }, aarch64: pkg("Taskeni.deb") },
        deb: { x86_64: pkg("taskeni_1.3.07_amd64.deb") },
      },
    })!;
    expect(linuxPackage(r)).toBeNull();
    expect(linuxPackage(r, "appimage", "aarch64")).toBeNull();
    expect(linuxPackage(r, "deb")).not.toBeNull();
    expect(r.stores).toEqual({ flathub: "https://flathub.org/apps/app.taskeni.Taskeni" });
  });

  it("shows displayVersion when the feed is also the Tauri updater's (SemVer version)", () => {
    const r = parseLinuxRelease({ ...sample, version: "1.3.7", displayVersion: "1.3.07", publishedAt: undefined, pub_date: "2026-11-24T12:00:00Z" })!;
    expect(r.version).toBe("1.3.07");
    expect(r.publishedAt).toBe("2026-11-24T12:00:00Z");
  });

  it("is null for junk or a release with nothing usable", () => {
    expect(parseLinuxRelease(null)).toBeNull();
    expect(parseLinuxRelease({ version: 1 })).toBeNull();
    expect(parseLinuxRelease({ version: "1.0.00", packages: { appimage: { x86_64: { url: "https://x/y.AppImage" } } } })).toBeNull();
  });
});
