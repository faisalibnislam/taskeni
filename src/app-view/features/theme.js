/*
 * Theme switching for Taskeni: 'system' (follow the OS), 'light', or 'dark'.
 *
 * The dark palette lives in src/styles/skin.css and src/styles/tokens/tints.css. It applies when
 * <html data-theme="dark">, or when the OS prefers dark and <html> has no data-theme="light".
 * So 'system' simply removes the attribute and lets the media query decide.
 *
 * Wiring:
 *  - Inline THEME_BOOT_SCRIPT in <head> (before any stylesheet paints) so a stored choice applies
 *    without a light flash: <script dangerouslySetInnerHTML={{ __html: THEME_BOOT_SCRIPT }} />,
 *    and put suppressHydrationWarning on <html> since the script sets an attribute React didn't.
 *  - Call applyTheme(prefs.theme) whenever the user's preference loads or changes.
 */

export const THEME_STORAGE_KEY = 'taskeni.theme';
export const THEME_PREFS = ['system', 'light', 'dark'];

/** Page colors (--surface-page) for <meta name="theme-color">. */
export const THEME_PAGE_COLORS = { light: '#F5F4E9', dark: '#14130F' };

const DARK_QUERY = '(prefers-color-scheme: dark)';

/** Runs before first paint: reads the stored preference and sets data-theme on <html>. */
export const THEME_BOOT_SCRIPT =
  "(function(){try{var t=localStorage.getItem('" + THEME_STORAGE_KEY + "'),d=document.documentElement;" +
  "if(t==='dark'||t==='light')d.setAttribute('data-theme',t);else d.removeAttribute('data-theme');}catch(e){}})();";

function normalize(pref) {
  return THEME_PREFS.indexOf(pref) >= 0 ? pref : 'system';
}

function systemPrefersDark() {
  try {
    return typeof window !== 'undefined' && !!window.matchMedia && window.matchMedia(DARK_QUERY).matches;
  } catch {
    return false;
  }
}

/** The theme actually on screen for a preference: 'light' or 'dark'. */
export function resolveTheme(pref) {
  const p = normalize(pref);
  if (p === 'system') return systemPrefersDark() ? 'dark' : 'light';
  return p;
}

/** The stored preference, or 'system' when nothing is stored (or storage is unavailable). */
export function initialTheme() {
  try {
    if (typeof localStorage === 'undefined') return 'system';
    return normalize(localStorage.getItem(THEME_STORAGE_KEY));
  } catch {
    return 'system';
  }
}

function syncMetaThemeColor(pref) {
  if (typeof document === 'undefined') return;
  const meta = document.querySelector('meta[name="theme-color"]');
  if (meta) meta.setAttribute('content', THEME_PAGE_COLORS[resolveTheme(pref)]);
}

let current = 'system';
let mediaListening = false;

function listenToSystem() {
  if (mediaListening || typeof window === 'undefined' || !window.matchMedia) return;
  try {
    const mq = window.matchMedia(DARK_QUERY);
    const onChange = () => { if (current === 'system') syncMetaThemeColor('system'); };
    if (mq.addEventListener) mq.addEventListener('change', onChange);
    else if (mq.addListener) mq.addListener(onChange);
    mediaListening = true;
  } catch { /* matchMedia unsupported */ }
}

/**
 * Applies a theme preference: 'system' | 'light' | 'dark' (anything else means 'system').
 * Sets or removes data-theme on <html>, remembers the choice, and updates <meta name="theme-color">.
 * Returns the theme now on screen ('light' or 'dark').
 */
export function applyTheme(pref) {
  const p = normalize(pref);
  current = p;
  if (typeof document !== 'undefined') {
    const root = document.documentElement;
    if (p === 'system') root.removeAttribute('data-theme');
    else root.setAttribute('data-theme', p);
  }
  try {
    if (typeof localStorage !== 'undefined') localStorage.setItem(THEME_STORAGE_KEY, p);
  } catch { /* private mode or blocked storage: the choice just won't persist */ }
  syncMetaThemeColor(p);
  listenToSystem();
  return resolveTheme(p);
}

if (typeof window !== 'undefined') {
  window.taskeniTheme = { apply: applyTheme, initial: initialTheme, resolve: resolveTheme };
}
