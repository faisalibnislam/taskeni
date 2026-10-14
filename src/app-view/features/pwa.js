/*
 * Installable-app plumbing on the page side: service-worker registration, Web Push subscribe /
 * unsubscribe, the app badge, local notifications and online/offline changes.
 *
 * Safe to import on the server: nothing touches window/navigator until a function is called, and
 * every function no-ops (or resolves false) where the browser API is missing.
 * The worker itself is public/sw.js.
 */

const SW_URL = '/sw.js';
const isBrowser = () => typeof window !== 'undefined' && typeof navigator !== 'undefined';
const isDev = () => {
  try {
    return process.env.NODE_ENV !== 'production';
  } catch {
    return false;
  }
};

/* ---------- pure helpers (unit-tested) ---------- */

/** VAPID public key (base64url, padding optional) → Uint8Array for `applicationServerKey`. */
export function urlBase64ToUint8Array(base64String) {
  const s = String(base64String || '').trim();
  const padding = '='.repeat((4 - (s.length % 4)) % 4);
  const base64 = (s + padding).replace(/-/g, '+').replace(/_/g, '/');
  const raw = atob(base64);
  const out = new Uint8Array(raw.length);
  for (let i = 0; i < raw.length; i++) out[i] = raw.charCodeAt(i);
  return out;
}

/** ArrayBuffer / typed array → unpadded base64url (the form web-push expects for p256dh / auth). */
export function toBase64Url(buffer) {
  if (!buffer) return '';
  const bytes = buffer instanceof Uint8Array ? buffer : ArrayBuffer.isView(buffer) ? new Uint8Array(buffer.buffer, buffer.byteOffset, buffer.byteLength) : new Uint8Array(buffer);
  let bin = '';
  for (let i = 0; i < bytes.length; i++) bin += String.fromCharCode(bytes[i]);
  return btoa(bin).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

/** A same-origin path ("/b/1/t/2?x#y") for `url`, or null when it points anywhere else. */
export function sameOriginPath(url, origin) {
  if (typeof url !== 'string' || !url) return null;
  try {
    const u = new URL(url, origin);
    return u.origin === origin ? u.pathname + u.search + u.hash : null;
  } catch {
    return null;
  }
}

/* ---------- service worker ---------- */

let registrationPromise = null;

/**
 * Registers /sw.js (scope "/") once; later calls return the same promise. Resolves to the
 * registration, or null where service workers aren't available.
 *
 * options.onUpdate(apply)  called when a new worker is installed and waiting; call apply() to
 *                          switch to it (the page reloads once it takes control). Without it,
 *                          a `taskeni:sw-update` window event is dispatched with { detail: { apply } }.
 * options.onNavigate(path) in-app navigation for notification clicks routed by the worker;
 *                          defaults to window.location.assign(path).
 */
export function registerServiceWorker(options = {}) {
  if (!isBrowser() || !('serviceWorker' in navigator)) return Promise.resolve(null);
  if (registrationPromise) return registrationPromise;
  const sw = navigator.serviceWorker;

  // Notification clicks: the worker asks an open tab to route in-app, and falls back to a real
  // navigation unless we acknowledge on the message port.
  sw.addEventListener('message', (event) => {
    const data = event.data || {};
    if (data.type !== 'NAVIGATE') return;
    const path = sameOriginPath(data.url, window.location.origin);
    const port = event.ports && event.ports[0];
    if (!path) {
      if (port) port.postMessage({ ok: false });
      return;
    }
    try {
      if (options.onNavigate) options.onNavigate(path);
      else window.location.assign(path);
      if (port) port.postMessage({ ok: true });
    } catch {
      if (port) port.postMessage({ ok: false });
    }
  });

  let reloading = false;
  let updateRequested = false;
  sw.addEventListener('controllerchange', () => {
    if (!updateRequested || reloading) return;
    reloading = true;
    window.location.reload();
  });

  const announce = (reg) => {
    const waiting = reg.waiting;
    if (!waiting || !sw.controller) return; // first install: nothing to replace
    const apply = () => {
      updateRequested = true;
      waiting.postMessage({ type: 'SKIP_WAITING' });
    };
    if (options.onUpdate) options.onUpdate(apply);
    else window.dispatchEvent(new CustomEvent('taskeni:sw-update', { detail: { apply } }));
  };

  // In dev, the worker skips /_next/static caching (dev chunk URLs aren't content-hashed).
  const url = isDev() ? `${SW_URL}?dev=1` : SW_URL;
  registrationPromise = sw
    .register(url, { scope: '/', updateViaCache: 'none' })
    .then((reg) => {
      announce(reg);
      reg.addEventListener('updatefound', () => {
        const installing = reg.installing;
        if (!installing) return;
        installing.addEventListener('statechange', () => {
          if (installing.state === 'installed') announce(reg);
        });
      });
      // Long-lived tabs: look for a new worker when the tab comes back, at most hourly.
      let lastCheck = Date.now();
      document.addEventListener('visibilitychange', () => {
        if (document.visibilityState !== 'visible' || Date.now() - lastCheck < 60 * 60 * 1000) return;
        lastCheck = Date.now();
        reg.update().catch(() => {});
      });
      return reg;
    })
    .catch((err) => {
      console.warn('[pwa] service worker registration failed', err);
      registrationPromise = null;
      return null;
    });
  return registrationPromise;
}

/* ---------- Web Push ---------- */

function pushSupported() {
  return isBrowser() && 'serviceWorker' in navigator && 'PushManager' in window && 'Notification' in window;
}

async function readyRegistration() {
  const reg = await registerServiceWorker();
  if (!reg) return null;
  return navigator.serviceWorker.ready;
}

/**
 * Installs `window.taskeniPush = { supported(), permission(), enabled(), enable(), disable() }`.
 * `convexClient` is a ConvexReactClient (or anything with query/mutation); `api` is the generated
 * Convex api object (uses api.push.config / subscribe / unsubscribe). Returns the object.
 */
export function installPushApi(convexClient, api) {
  const pushApi = {
    supported: () => pushSupported(),
    /** 'granted' | 'denied' | 'default' | 'unsupported' */
    permission: () => (pushSupported() ? Notification.permission : 'unsupported'),
    /** Whether this browser currently holds a push subscription. */
    async enabled() {
      if (!pushSupported()) return false;
      const reg = await readyRegistration();
      return Boolean(reg && (await reg.pushManager.getSubscription()));
    },
    /** Asks for permission and subscribes this browser. Resolves true on success. */
    async enable() {
      if (!pushSupported()) return false;
      const permission = Notification.permission === 'granted' ? 'granted' : await Notification.requestPermission();
      if (permission !== 'granted') return false;
      const config = await convexClient.query(api.push.config, {});
      const publicKey = config && config.publicKey;
      if (!publicKey) {
        console.info('[pwa] Web Push is not configured on the server (VAPID_PUBLIC_KEY unset).');
        return false;
      }
      const reg = await readyRegistration();
      if (!reg) return false;
      const key = urlBase64ToUint8Array(publicKey);
      let sub = await reg.pushManager.getSubscription();
      // A subscription made with a different (rotated) VAPID key can't be reused.
      if (sub && sub.options && sub.options.applicationServerKey && toBase64Url(sub.options.applicationServerKey) !== toBase64Url(key)) {
        await sub.unsubscribe().catch(() => {});
        sub = null;
      }
      if (!sub) sub = await reg.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: key });
      await convexClient.mutation(api.push.subscribe, {
        endpoint: sub.endpoint,
        p256dh: toBase64Url(sub.getKey('p256dh')),
        auth: toBase64Url(sub.getKey('auth')),
      });
      return true;
    },
    /** Unsubscribes this browser and forgets it on the server. Resolves true when done. */
    async disable() {
      if (!pushSupported()) return false;
      const reg = await readyRegistration();
      const sub = reg && (await reg.pushManager.getSubscription());
      if (!sub) return true;
      const { endpoint } = sub;
      await sub.unsubscribe().catch(() => {});
      await convexClient.mutation(api.push.unsubscribe, { endpoint });
      return true;
    },
  };
  if (isBrowser()) window.taskeniPush = pushApi;
  return pushApi;
}

/* ---------- badge, local notifications, connectivity ---------- */

/** Sets the installed app's icon badge (clears it for 0); no-op where unsupported. */
export function setBadge(n) {
  if (!isBrowser()) return Promise.resolve();
  const count = Math.max(0, Math.floor(Number(n) || 0));
  try {
    if (count > 0 && navigator.setAppBadge) return navigator.setAppBadge(count).catch(() => {});
    if (count === 0 && navigator.clearAppBadge) return navigator.clearAppBadge().catch(() => {});
  } catch {
    /* unsupported */
  }
  return Promise.resolve();
}

/**
 * Shows a notification from the page, for when the tab is open but hidden (Web Push covers the
 * closed-tab case). Needs permission already granted. Clicking focuses the tab and, for a
 * same-origin path, navigates there. Resolves true when a notification was shown.
 */
export async function showLocalNotification({ title, body, url, tag } = {}) {
  if (!isBrowser() || !('Notification' in window) || Notification.permission !== 'granted') return false;
  const path = sameOriginPath(url, window.location.origin);
  const options = { body: body || '', tag: tag || undefined, icon: '/icons/icon-192.png', badge: '/icons/badge-96.png', data: { url: path || '/inbox' } };
  try {
    const n = new Notification(title || 'Taskeni', options);
    n.onclick = () => {
      window.focus();
      n.close();
      if (path && path !== window.location.pathname + window.location.search + window.location.hash) window.location.assign(path);
    };
    return true;
  } catch {
    // Android Chrome forbids `new Notification`; the worker shows it (sw.js handles the click).
    const reg = 'serviceWorker' in navigator ? await navigator.serviceWorker.getRegistration() : null;
    if (!reg) return false;
    await reg.showNotification(title || 'Taskeni', options);
    return true;
  }
}

/** Calls cb(isOnline) on every online/offline change. Returns an unsubscribe function. */
export function onOnlineChange(cb) {
  if (!isBrowser()) return () => {};
  const on = () => cb(true);
  const off = () => cb(false);
  window.addEventListener('online', on);
  window.addEventListener('offline', off);
  return () => {
    window.removeEventListener('online', on);
    window.removeEventListener('offline', off);
  };
}
