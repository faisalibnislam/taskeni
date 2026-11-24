// Drives the installed Windows app on the live site (https://app.taskeni.app), signed out, through
// WebView2's DevTools port (the app is started with
// WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS=--remote-debugging-port=9222). Run by
// .github/workflows/desktop-windows.yml:
//
//   npm i --no-save --prefix tests/live playwright-core && node tests/live/check.mjs
//
// Checks what the live web app and the shell do together: TaskeniNative as the page sees it, the
// bridge from the production origin, Google/Apple sign-in handed to the browser and the
// taskeni://auth-callback return, deep links into the app's router, and external links.
// Prints one line per check and exits 1 if any fails.
import { chromium } from 'playwright-core';
import { spawnSync } from 'node:child_process';

const APP = 'https://app.taskeni.app';
const results = [];
const check = (name, ok, detail = '') => {
  results.push({ name, ok });
  console.log(`${ok ? 'PASS' : 'FAIL'} ${name}${detail ? ` — ${detail}` : ''}`);
};
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const openLink = (url) => spawnSync('powershell', ['-NoProfile', '-Command', `Start-Process '${url}'`], { stdio: 'inherit' });

let browser;
for (let i = 0; i < 30 && !browser; i++) {
  browser = await chromium.connectOverCDP('http://127.0.0.1:9222').catch(() => null);
  if (!browser) await sleep(1000);
}
if (!browser) {
  console.log('FAIL no DevTools port on 9222 (is WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS reaching WebView2?)');
  process.exit(1);
}
let page;
for (let i = 0; i < 60 && !page; i++) {
  page = browser.contexts().flatMap((c) => c.pages()).find((p) => p.url().startsWith(APP));
  if (!page) await sleep(1000);
}
if (!page) {
  console.log('FAIL no app page; pages:', browser.contexts().flatMap((c) => c.pages()).map((p) => p.url()));
  process.exit(1);
}
const navigations = [];
page.on('framenavigated', (f) => { if (f === page.mainFrame()) navigations.push(f.url()); });
await page.waitForLoadState('networkidle').catch(() => {});
console.log('page:', page.url());

// What the live page sees.
const native = await page.evaluate(() => ({
  info: window.TaskeniNative ? JSON.parse(JSON.stringify(window.TaskeniNative)) : null,
  tauri: typeof (window.__TAURI_INTERNALS__ && window.__TAURI_INTERNALS__.invoke),
}));
check('TaskeniNative on the live page', native.info?.platform === 'windows' && native.tauri === 'function', JSON.stringify(native.info));
check('features include oauth', Array.isArray(native.info?.features) && native.info.features.includes('oauth'));
check('deviceId matches the contract', /^[A-Za-z0-9-]{8,80}$/.test(native.info?.deviceId || ''));
check('version is MAJOR.UPDATE.PATCH', /^\d+\.\d+\.\d{2,}$/.test(native.info?.version || ''), native.info?.version);

// The bridge from the production origin (the capability allows it) and nothing else.
const invoke = (cmd, args) => page.evaluate(([c, a]) => window.__TAURI_INTERNALS__.invoke(c, a).then(() => 'ok', (e) => 'error: ' + e), [cmd, args]);
check('taskeni_message accepted from app.taskeni.app', (await invoke('taskeni_message', { msg: { type: 'badge', count: 0 } })) === 'ok');
check('other commands refused', (await invoke('plugin:opener|open_url', { url: 'https://example.com' })).startsWith('error'));

// Signed out: the sign-in page, with Google and Apple shown because the shell does OAuth.
if (!new URL(page.url()).pathname.startsWith('/signin')) {
  await page.goto(APP + '/signin');
  await page.waitForLoadState('networkidle').catch(() => {});
}
const google = page.getByRole('button', { name: /Continue with Google/i });
const apple = page.getByRole('button', { name: /Continue with Apple/i });
check('sign-in page shows Continue with Google', await google.isVisible().catch(() => false));
check('sign-in page shows Continue with Apple', await apple.isVisible().catch(() => false));

// Google: the shell keeps the window on the app and opens the provider in the browser.
if (await google.isVisible().catch(() => false)) {
  const before = navigations.length;
  await google.click();
  await sleep(6000);
  const away = navigations.slice(before).filter((u) => !u.startsWith(APP));
  check('Continue with Google stays out of the window', page.url().startsWith(APP) && away.length === 0, away.join(' '));
}

// The browser hands the code back: the window loads <page>?code=… and the page takes it from there.
openLink('taskeni://auth-callback?path=%2Fsignin&code=ci-not-a-real-code');
await sleep(6000);
check('auth-callback loads the sign-in page with the code', navigations.some((u) => u.startsWith(APP + '/signin') && u.includes('code=ci-not-a-real-code')), navigations.slice(-3).join(' '));

// A deep link routes inside the app (signed out, the app then sends it to sign-in).
const beforeOpen = navigations.length;
openLink('taskeni://open?path=%2Fhome');
await sleep(6000);
check('taskeni://open reaches the app router', navigations.slice(beforeOpen).some((u) => u.startsWith(APP + '/home')) || page.url().startsWith(APP + '/home'), navigations.slice(beforeOpen).join(' '));

// External links open in the default browser, not in the window.
await page.evaluate(() => { location.href = 'https://example.com/taskeni-ci'; });
await sleep(4000);
check('external link stays out of the window', page.url().startsWith(APP), page.url());

const failed = results.filter((r) => !r.ok);
console.log(`${results.length - failed.length}/${results.length} passed`);
process.exit(failed.length ? 1 : 0);
