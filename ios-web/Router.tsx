/*
 * The bundled app's pages. On app.taskeni.app, Next serves /signin, /signup, /verify and
 * /invite/:token as their own pages and everything else as the app (src/app/(app)); here one
 * document holds them all, so this picks by path and follows history.
 */
import { useState, useSyncExternalStore } from "react";
import AuthScreen from "../src/auth-view/AuthScreen";
import VerifyEmail from "../src/app/(app)/verify/VerifyEmail";
import AppRoot from "../src/app-view/AppRoot";
import DemoApp from "../src/app-view/demo/DemoApp";

const subscribe = (cb: () => void) => { addEventListener("popstate", cb); return () => removeEventListener("popstate", cb); };
const path = () => location.pathname;

export default function Router() {
  const p = useSyncExternalStore(subscribe, path);
  // The demo stays the demo while its app moves between pages (/home, /reports, /b/…).
  const [demo] = useState(() => location.pathname === "/demo");
  if (demo) return <DemoApp />;
  if (p === "/signin" || p.startsWith("/signin/")) return <AuthScreen initialStep="signin" />;
  if (p === "/signup" || p.startsWith("/signup/")) return <AuthScreen initialStep="signup" />;
  if (p === "/verify") return <VerifyEmail />;
  // The website's live demo (sample workspace, no backend), for trying the app and for tests:
  // /demo?at=/home opens one screen with the tour off.
  const invite = /^\/invite\/([^/]+)/.exec(p);
  if (invite) return <AuthScreen initialStep="signup" inviteToken={decodeURIComponent(invite[1])} />;
  return <AppRoot />;
}
