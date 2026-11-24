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

  it("publishes no Android statement until the fingerprints are known", () => {
    expect(assetLinks()).toEqual([]);
  });
});
