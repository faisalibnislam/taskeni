/*
 * Where the Keni AI panel is: open or closed, docked or expanded over the main area, and how
 * wide. Shared by the app shell (generated/ShowApp.jsx lays out sidebar · main · Keni AI), the
 * shortcuts and menus that open it (features/GlobalLayer.jsx), and the panel itself. Open,
 * expanded, and width are remembered in this browser, so the panel comes back as it was left.
 */
import { useSyncExternalStore } from 'react';

const KEY = 'tk:keni-dock';
export const MIN_WIDTH = 340;
export const MAX_WIDTH = 640;
export const DEFAULT_WIDTH = 400;
/** Below this the panel overlays the page (without dimming it); below 768px it's a full-screen sheet. */
export const DOCK_MIN_WINDOW = 1100;

const clampWidth = (w) => Math.max(MIN_WIDTH, Math.min(MAX_WIDTH, Math.round(Number(w) || DEFAULT_WIDTH)));

function load() {
  try {
    const raw = JSON.parse(localStorage.getItem(KEY) || '{}');
    return { open: !!raw.open, expanded: !!raw.expanded, width: clampWidth(raw.width) };
  } catch {
    return { open: false, expanded: false, width: DEFAULT_WIDTH };
  }
}

let state = null;
const subs = new Set();
const SERVER = { open: false, expanded: false, width: DEFAULT_WIDTH, question: '', focus: 0, restoreTo: null };

function get() {
  if (!state) state = { ...load(), question: '', focus: 0, restoreTo: null };
  return state;
}
function set(patch) {
  state = { ...get(), ...patch };
  try { localStorage.setItem(KEY, JSON.stringify({ open: state.open, expanded: state.expanded, width: state.width })); } catch { /* private mode */ }
  subs.forEach((f) => f());
}
const subscribe = (f) => { subs.add(f); return () => subs.delete(f); };
const active = () => (typeof document !== 'undefined' ? document.activeElement : null);

export const keniDock = {
  get,
  /** Opens the panel and moves focus into it; `question` prefills the input. */
  show(question) {
    const cur = get();
    set({ open: true, question: question || '', focus: cur.focus + 1, restoreTo: cur.open ? cur.restoreTo : active() });
  },
  toggle() {
    if (get().open) keniDock.close();
    else keniDock.show('');
  },
  close() {
    const back = get().restoreTo;
    set({ open: false, question: '', restoreTo: null });
    // Focus goes back where it was before the panel opened.
    if (back && back.isConnected && typeof back.focus === 'function') setTimeout(() => back.focus(), 0);
  },
  setExpanded(expanded) { set({ expanded: !!expanded }); },
  setWidth(width) { set({ width: clampWidth(width) }); },
};

export function useKeniDock() {
  return useSyncExternalStore(subscribe, get, () => SERVER);
}
