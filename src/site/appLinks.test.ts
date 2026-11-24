import { describe, expect, it } from "vitest";
import { appleAppSiteAssociation, assetLinks, isSiteHost } from "./appLinks";

describe("app links", () => {
  it("opens app paths in the iOS app on the app host, except the browser-only ones", () => {
    const a = appleAppSiteAssociation(true);
    const d = a.applinks.details[0];
    expect(d.appIDs).toEqual(["7K32QQ2FX8.app.taskeni.ios"]);
    expect(d.components.at(-1)).toEqual({ "/": "/*" });
    expect(d.components).toContainEqual({ "/": "/oauth/*", exclude: true });
    expect(a.webcredentials.apps).toEqual(["7K32QQ2FX8.app.taskeni.ios"]);
  });

  it("keeps the marketing site in the browser but shares passwords", () => {
    const a = appleAppSiteAssociation(false);
    expect(a.applinks.details).toEqual([]);
    expect(a.webcredentials.apps).toHaveLength(1);
  });

  it("knows the site's hosts", () => {
    for (const h of ["taskeni.app", "www.taskeni.app", "taskeni.localhost:3107"]) expect(isSiteHost(h)).toBe(true);
    for (const h of ["app.taskeni.app", "localhost:3107", null]) expect(isSiteHost(h)).toBe(false);
  });

  it("lets the Android app open app links, signed by Play or the upload key", () => {
    const [s] = assetLinks();
    expect(s.relation).toContain("delegate_permission/common.handle_all_urls");
    expect(s.target).toMatchObject({ namespace: "android_app", package_name: "app.taskeni.android" });
    expect(s.target.sha256_cert_fingerprints).toHaveLength(2);
    for (const f of s.target.sha256_cert_fingerprints) expect(f).toMatch(/^([0-9A-F]{2}:){31}[0-9A-F]{2}$/);
  });
});
