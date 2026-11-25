/*
 * Screens most visits never open (Settings, Team, Reports, Activities, Workload, automations, Keni
 * AI) load in their own files instead of the first download, so the app starts sooner. Once the
 * app is up, preloadScreens() fetches them in idle time, so opening one is still instant.
 *
 * Not React.lazy: a failed download (offline, a deploy replaced the files) renders nothing and is
 * tried again on the next render instead of breaking the app.
 */
import { useEffect, useState } from 'react';

const all = [];

export function lazyScreen(load, name) {
  let mod = null;
  let pending = null;
  const get = () => {
    if (mod) return Promise.resolve(mod);
    pending ||= load().then((m) => { mod = m; return m; }, (err) => { pending = null; throw err; });
    return pending;
  };
  all.push(get);
  function LazyScreen(props) {
    const [, loaded] = useState(0);
    useEffect(() => {
      if (mod) return undefined;
      let on = true;
      get().then(() => { if (on) loaded((n) => n + 1); }, () => {});
      return () => { on = false; };
    });
    const C = mod && mod[name];
    return C ? <C {...props} /> : null;
  }
  LazyScreen.displayName = 'Lazy(' + name + ')';
  LazyScreen.preload = get;
  return LazyScreen;
}

/** Fetches every lazy screen, one after another, when the browser is idle. */
export function preloadScreens() {
  if (typeof window === 'undefined') return;
  const idle = window.requestIdleCallback || ((fn) => setTimeout(fn, 200));
  let i = 0;
  const next = () => {
    if (i >= all.length) return;
    const get = all[i++];
    get().catch(() => {}).finally(() => idle(next));
  };
  idle(next);
}
