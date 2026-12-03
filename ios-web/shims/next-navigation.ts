/* `next/navigation` for the bundled iOS web app (ios-web/). The app reads the path itself and
   follows history (popstate), so the router only changes history and tells the app. */
function go(url: string, replace: boolean) {
  if (replace) history.replaceState(null, "", url); else history.pushState(null, "", url);
  dispatchEvent(new PopStateEvent("popstate", { state: null }));
}

const router = {
  push: (url: string) => go(url, false),
  replace: (url: string) => go(url, true),
  back: () => history.back(),
  forward: () => history.forward(),
  refresh: () => {},
  prefetch: () => {},
};

export const useRouter = () => router;
export const usePathname = () => location.pathname;
export const useSearchParams = () => new URLSearchParams(location.search);
export const redirect = (url: string) => go(url, true);
export const notFound = () => go("/home", true);
