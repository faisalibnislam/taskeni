/*
 * Going Back onto a sign-in page while already signed in (the page before the app, an OAuth
 * return, a native app's welcome load) should keep going back, not bounce forward into the app
 * and trap the person there. src/auth-view/AuthScreen.tsx asks shouldStepBack().
 */

let poppedAt = 0;
// Client-side Back/Forward (Next's router handles popstate without a page load).
if (typeof window !== "undefined") window.addEventListener("popstate", () => { poppedAt = Date.now(); });

/** How this page was reached by a full load: "back_forward" when by Back/Forward. */
function loadType(): string {
  try {
    const nav = performance.getEntriesByType("navigation")[0] as PerformanceNavigationTiming | undefined;
    return nav ? nav.type : "";
  } catch {
    return "";
  }
}

/**
 * True when the person was already signed in on arriving at this page and got here by Back or
 * Forward: either a client-side history step in the last two seconds or a back_forward page load.
 */
export function shouldStepBack(arrivedSignedIn: boolean, now = Date.now(), popped = poppedAt, type = loadType()): boolean {
  if (!arrivedSignedIn) return false;
  return now - popped < 2000 || type === "back_forward";
}
