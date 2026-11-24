/* Taskeni service worker: app-shell / static-asset caching, offline fallback, and Web Push.
 *
 * Offline (docs/CROSS_PLATFORM.md › Offline): the last good app page and every content-hashed
 * chunk it loaded are cached, so the app opens with no network; the app itself then shows the
 * workspace copy it keeps in IndexedDB and queues edits (src/app-view/offline.js).
 *
 * Plain JS with no build step. Bump VERSION when the caching logic or precache list changes;
 * the activate handler then drops every cache from older versions.
 *
 * Registered by src/app-view/features/pwa.js as /sw.js (production) or /sw.js?dev=1 (next dev).
 * In dev mode /_next/static is never cached, because dev chunk URLs aren't content-hashed.
 */

const VERSION = 'v2';
const PREFIX = 'taskeni-';
const SHELL_CACHE = `${PREFIX}shell-${VERSION}`;
const STATIC_CACHE = `${PREFIX}static-${VERSION}`;
const FONT_CACHE = `${PREFIX}fonts-${VERSION}`;
const FONT_HOSTS = new Set(['fonts.googleapis.com', 'fonts.gstatic.com']);
const STATIC_MAX_ENTRIES = 150;
const NAV_TIMEOUT_MS = 4000;
const OFFLINE_URL = '/offline.html';
// Key under which the last good app-route HTML is kept; every app route renders the same client app.
const SHELL_KEY = '/__taskeni_app_shell__';
// The page HTML is a stub: the route's content comes from client RSC requests (/path?_rsc=…)
// right after load. They're kept by URL, and the last one per segment under RSC_KEY (handleRsc).
const RSC_KEY = '/__taskeni_app_rsc__';
const DEV = new URL(self.location.href).searchParams.has('dev');

const PRECACHE = [
  OFFLINE_URL,
  '/icons/icon.svg',
  '/icons/icon-192.png',
  '/icons/icon-512.png',
  '/icons/icon-maskable-512.png',
  '/icons/apple-touch-icon.png',
  '/icons/badge-96.png',
  '/brand/taskeni-mark.svg',
  '/brand/taskeni-wordmark.svg',
];

// Routes that are not the app shell (separate pages), so they never stand in for it.
// /demo (the landing page's sample-data app) renders the same client but must never stand in for it.
const NON_APP_ROUTES = /^\/(signin|signup|invite|f|s|api|oauth|auth|mcp|demo|\.well-known)(\/|$)/;

/* ---------- lifecycle ---------- */

self.addEventListener('install', (event) => {
  event.waitUntil(caches.open(SHELL_CACHE).then((cache) => cache.addAll(PRECACHE.map((u) => new Request(u, { cache: 'reload' })))));
  // No skipWaiting here: the page decides when to switch over (posts SKIP_WAITING).
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    (async () => {
      const keep = new Set([SHELL_CACHE, STATIC_CACHE, FONT_CACHE]);
      const names = await caches.keys();
      await Promise.all(names.filter((n) => n.startsWith(PREFIX) && !keep.has(n)).map((n) => caches.delete(n)));
      if (self.registration.navigationPreload) {
        try {
          await self.registration.navigationPreload.enable();
        } catch {
          /* unsupported */
        }
      }
      await self.clients.claim();
    })(),
  );
});

self.addEventListener('message', (event) => {
  if (event.data && event.data.type === 'SKIP_WAITING') self.skipWaiting();
});

/* ---------- fetch ---------- */

self.addEventListener('fetch', (event) => {
  const req = event.request;
  // Never touch writes, cross-origin traffic (Convex *.convex.cloud, the local backend on :3212,
  // fonts, analytics) or anything that isn't a plain GET.
  if (req.method !== 'GET') return;
  const url = new URL(req.url);
  // The Geist web font (stylesheet and files): cached, so text looks the same offline.
  if (FONT_HOSTS.has(url.hostname)) {
    event.respondWith(staleWhileRevalidate(req, FONT_CACHE));
    return;
  }
  if (url.origin !== self.location.origin) return;
  if (url.pathname.startsWith('/api/')) return;

  if (req.mode === 'navigate') {
    event.respondWith(handleNavigation(event, url));
    return;
  }
  if (isRscRequest(req, url) && isAppRoute(url)) {
    event.respondWith(handleRsc(event, req, url));
    return;
  }
  if (!DEV && url.pathname.startsWith('/_next/static/')) {
    event.respondWith(cacheFirst(req, STATIC_CACHE));
    return;
  }
  if (PRECACHE.includes(url.pathname)) {
    event.respondWith(cacheFirst(req, SHELL_CACHE));
  }
  // Everything else (RSC payloads, /_next/image, data) goes straight to the network.
});

async function handleNavigation(event, url) {
  const appRoute = isAppRoute(url);
  const network = networkForNavigation(event).then((res) => {
    if (appRoute && res.ok && res.type === 'basic' && !res.redirected) {
      // Every app route renders the same client app, so the latest good one is the offline shell.
      const copy = res.clone(); // clone now, before the page starts consuming the body
      const save = caches.open(SHELL_CACHE).then((c) => c.put(SHELL_KEY, copy));
      try {
        event.waitUntil(save);
      } catch {
        /* the response already went out (slow network); the put still runs */
      }
    }
    return res;
  });
  try {
    return await withTimeout(network, NAV_TIMEOUT_MS);
  } catch (err) {
    const cache = await caches.open(SHELL_CACHE);
    const shell = appRoute ? await cache.match(SHELL_KEY) : undefined;
    if (shell) return shell;
    // Slow rather than down, and nothing better cached: keep waiting for the network.
    const offline = () => cache.match(OFFLINE_URL).then((r) => r || offlineText());
    return err && err.message === 'timeout' ? network.catch(offline) : offline();
  }
}

function isRscRequest(req, url) {
  return url.searchParams.has('_rsc') || req.headers.get('RSC') === '1';
}

// Network first (the app's code may have changed); the cached payload when the network is down.
// Next 16 loads a page's content with segment prefetches; the ?_rsc hash already encodes the
// request headers, so the exact URL is the cache key. For an app path not visited before, the last
// response for the same segment stands in (every app path renders the same client app).
async function handleRsc(event, req, url) {
  const segment = req.headers.get('Next-Router-Segment-Prefetch') || (req.headers.get('Next-Router-Prefetch') === '1' ? 'prefetch' : 'full');
  const anyPathKey = RSC_KEY + '?segment=' + encodeURIComponent(segment);
  try {
    const res = await withTimeout(fetch(req), NAV_TIMEOUT_MS);
    // Next may answer through a redirect to the same path's canonical ?_rsc URL; anything else isn't the app.
    const samePath = !res.redirected || new URL(res.url).pathname === url.pathname;
    if (res.ok && res.type === 'basic' && samePath) {
      const exact = res.clone(); // clone now, before the page starts consuming the body
      const any = res.clone();
      const save = caches.open(SHELL_CACHE).then((c) => Promise.all([c.put(req.url, exact), c.put(anyPathKey, any)]));
      try {
        event.waitUntil(save);
      } catch {
        /* already answered */
      }
    }
    return res;
  } catch (err) {
    const cache = await caches.open(SHELL_CACHE);
    const hit = (await cache.match(req.url, { ignoreVary: true })) || (await cache.match(anyPathKey, { ignoreVary: true }));
    if (hit) return hit;
    throw err;
  }
}

function offlineText() {
  return new Response("You're offline.", { status: 503, headers: { 'Content-Type': 'text/plain; charset=utf-8' } });
}

async function networkForNavigation(event) {
  const preloaded = await event.preloadResponse;
  if (preloaded) return preloaded;
  return fetch(event.request);
}

function isAppRoute(url) {
  return !NON_APP_ROUTES.test(url.pathname) && url.pathname !== OFFLINE_URL;
}

function withTimeout(promise, ms) {
  return new Promise((resolve, reject) => {
    const t = setTimeout(() => reject(new Error('timeout')), ms);
    promise.then(
      (v) => {
        clearTimeout(t);
        resolve(v);
      },
      (e) => {
        clearTimeout(t);
        reject(e);
      },
    );
  });
}

async function cacheFirst(req, cacheName) {
  const cache = await caches.open(cacheName);
  const hit = await cache.match(req);
  if (hit) return hit;
  const res = await fetch(req);
  if (res.ok && res.type === 'basic') {
    await cache.put(req, res.clone());
    if (cacheName === STATIC_CACHE) trim(cache, STATIC_MAX_ENTRIES);
  }
  return res;
}

// The cached copy at once, refreshed in the background; the network when nothing is cached.
// Cross-origin stylesheets come back opaque (no CORS), which is fine to cache and replay.
async function staleWhileRevalidate(req, cacheName) {
  const cache = await caches.open(cacheName);
  const hit = await cache.match(req);
  const fresh = fetch(req)
    .then((res) => {
      if (res.ok || res.type === 'opaque') cache.put(req, res.clone()).then(() => trim(cache, 40));
      return res;
    })
    .catch(() => hit || Response.error());
  return hit || fresh;
}

// Oldest entries first (Cache keys come back in insertion order).
async function trim(cache, max) {
  const keys = await cache.keys();
  for (let i = 0; i < keys.length - max; i++) await cache.delete(keys[i]);
}

/* ---------- push ---------- */

self.addEventListener('push', (event) => {
  let data = {};
  if (event.data) {
    try {
      data = event.data.json();
    } catch {
      data = { body: event.data.text() };
    }
  }
  const title = data.title || 'Taskeni';
  const options = {
    body: data.body || '',
    tag: data.tag || undefined,
    icon: '/icons/icon-192.png',
    badge: '/icons/badge-96.png',
    data: { url: safePath(data.url) },
  };
  const work = [self.registration.showNotification(title, options)];
  if (typeof data.badge === 'number') work.push(setBadge(data.badge));
  event.waitUntil(Promise.all(work));
});

function setBadge(n) {
  const nav = self.navigator;
  try {
    if (n > 0 && nav.setAppBadge) return nav.setAppBadge(n).catch(() => {});
    if (n <= 0 && nav.clearAppBadge) return nav.clearAppBadge().catch(() => {});
  } catch {
    /* unsupported */
  }
  return Promise.resolve();
}

// Only same-origin paths are opened; anything else falls back to the inbox.
function safePath(url) {
  if (typeof url !== 'string' || !url) return '/inbox';
  try {
    const u = new URL(url, self.location.origin);
    return u.origin === self.location.origin ? u.pathname + u.search + u.hash : '/inbox';
  } catch {
    return '/inbox';
  }
}

self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  const path = safePath(event.notification.data && event.notification.data.url);
  event.waitUntil(openOrFocus(path));
});

async function openOrFocus(path) {
  const target = new URL(path, self.location.origin).href;
  const windows = await self.clients.matchAll({ type: 'window', includeUncontrolled: true });
  const same = windows.filter((c) => new URL(c.url).origin === self.location.origin);
  const client = same.find((c) => c.focused) || same.find((c) => c.visibilityState === 'visible') || same[0];
  if (!client) return self.clients.openWindow(target);
  await client.focus().catch(() => {});
  if (client.url === target) return client;
  // Ask the page to route in-app (no reload); pwa.js acknowledges. Fall back to a real navigation.
  if (await askClientToNavigate(client, path)) return client;
  try {
    return (await client.navigate(target)) || client;
  } catch {
    return self.clients.openWindow(target);
  }
}

function askClientToNavigate(client, path) {
  return new Promise((resolve) => {
    const channel = new MessageChannel();
    const t = setTimeout(() => resolve(false), 1000);
    channel.port1.onmessage = (e) => {
      clearTimeout(t);
      resolve(Boolean(e.data && e.data.ok));
    };
    try {
      client.postMessage({ type: 'NAVIGATE', url: path }, [channel.port2]);
    } catch {
      clearTimeout(t);
      resolve(false);
    }
  });
}
