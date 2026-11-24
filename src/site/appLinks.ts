/*
 * Which apps may open taskeni.app links and fill in its passwords (docs/CROSS_PLATFORM.md).
 * Served from /.well-known/apple-app-site-association and /.well-known/assetlinks.json on both
 * hosts (src/app/.well-known/*).
 */

/** The iPhone/iPad shell: team 7K32QQ2FX8, bundle app.taskeni.ios. */
export const IOS_APP_IDS = ["7K32QQ2FX8.app.taskeni.ios"];

/** The Android shell. Add its signing certificates' SHA-256 fingerprints ("AB:CD:…", upload and
    Play app-signing keys) when the Android session sends them; until then assetlinks.json is []. */
export const ANDROID_PACKAGE = "app.taskeni.android";
export const ANDROID_CERT_SHA256: string[] = [];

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
