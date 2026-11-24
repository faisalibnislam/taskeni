/*
 * Which apps may open taskeni.app links and fill in its passwords (docs/CROSS_PLATFORM.md).
 * Served from /.well-known/apple-app-site-association and /.well-known/assetlinks.json on both
 * hosts (src/app/.well-known/*).
 */

/** The iPhone/iPad shell: team 7K32QQ2FX8, bundle app.taskeni.ios. */
export const IOS_APP_IDS = ["7K32QQ2FX8.app.taskeni.ios"];

/** The Android shell and its signing certificates' SHA-256 fingerprints: Play's app-signing key,
    then the upload key (builds installed straight from the Mac). From the Android session, 2026-11-24. */
export const ANDROID_PACKAGE = "app.taskeni.android";
export const ANDROID_CERT_SHA256: string[] = [
  "5F:D3:CE:9C:7C:32:0B:3A:E3:EB:BA:95:31:56:87:5D:87:FD:01:5C:02:07:42:E6:F5:99:5E:55:32:3D:EF:BE",
  "52:CC:43:1D:19:55:C6:F9:A6:84:61:B0:93:CF:50:FB:37:0A:51:EA:39:EC:9B:2F:03:67:3A:AD:FE:82:B9:EA",
];

/** Paths that stay in the browser even with the app installed: sign-in hand-offs, the agent
    consent page, public forms and client share links, and the API. */
const WEB_ONLY = ["/oauth/*", "/connect", "/connect/*", "/f/*", "/s/*", "/api/*", "/.well-known/*"];

/** apple-app-site-association for a host: the app's host opens every app path in the app; the
    marketing site (taskeni.app) shares passwords only, so its pages keep opening in the browser. */
export function appleAppSiteAssociation(appHost: boolean) {
  return {
    applinks: {
      details: appHost
        ? [{ appIDs: IOS_APP_IDS, components: [...WEB_ONLY.map((p) => ({ "/": p, exclude: true })), { "/": "/*" }] }]
        : [],
    },
    webcredentials: { apps: IOS_APP_IDS },
  };
}

/** Digital Asset Links for Android App Links and password sharing ([] until the fingerprints arrive). */
export function assetLinks() {
  if (!ANDROID_CERT_SHA256.length) return [];
  return [{
    relation: ["delegate_permission/common.handle_all_urls", "delegate_permission/common.get_login_creds"],
    target: { namespace: "android_app", package_name: ANDROID_PACKAGE, sha256_cert_fingerprints: ANDROID_CERT_SHA256 },
  }];
}

/** True for the marketing site's host (taskeni.app, www, taskeni.localhost in development). */
export const isSiteHost = (host: string | null) => /^(?:www\.)?taskeni\.(?:app|localhost)(?::\d+)?$/i.test(host ?? "");
