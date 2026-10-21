'use client';

/*
 * The Mac app's window chrome (apple/macOS). Inert everywhere else: it renders nothing and adds no
 * listeners unless window.TaskeniNative.platform is 'macos'.
 *
 * The Mac window has no title bar: the page fills it and the red/yellow/green window buttons sit
 * in the top-left of the sidebar card (or, with the sidebar collapsed, in the gutter beside the top
 * bar). <html data-shell="mac"> (set by the app's document-start script, and here) switches on the
 * room for them in src/styles/mac-shell.css.
 *
 * Window dragging: a mousedown on an empty top area posts { type: 'windowDrag' } and the app moves
 * the window; a double click posts { type: 'titlebarDoubleClick' } and the app zooms, minimises or
 * does nothing, as System Settings says. Drag zones are elements with data-tk-drag (the element and
 * its non-interactive children) or data-tk-drag="self" (only the element itself, e.g. the page
 * gutter); anything interactive, a menu or dialog, or data-tk-nodrag inside them doesn't drag.
 *
 * Events from the app: { type: 'fullscreen', on } and { type: 'titlebar', inset, buttonsRight } set
 * data-fullscreen / data-titlebar on <html> (no room needed in full screen, or when the window
 * shows a normal title bar above the page, e.g. with a tab bar) and --tk-mac-buttons-right.
 * On mount it posts { type: 'shell', version: 1 } so the app knows this page handles all of this.
 */
import { useEffect, useSyncExternalStore } from 'react';

const INTERACTIVE = [
  'a', 'button', 'input', 'textarea', 'select', 'option', 'label', 'summary', 'video', 'audio', 'iframe',
  '[contenteditable]:not([contenteditable="false"])', '[draggable="true"]', '[tabindex]:not([tabindex="-1"])',
  '[role="button"]', '[role="link"]', '[role="menuitem"]', '[role="menuitemcheckbox"]', '[role="menuitemradio"]',
  '[role="tab"]', '[role="option"]', '[role="checkbox"]', '[role="radio"]', '[role="switch"]', '[role="slider"]',
  '[role="textbox"]', '[role="combobox"]', '[role="searchbox"]', '[role="spinbutton"]',
  '[role="dialog"]', '[role="alertdialog"]', '[role="menu"]', '[role="listbox"]', '[role="tooltip"]',
  '[data-tk-nodrag]',
].join(',');

const handler = () => (typeof window !== 'undefined' && window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.taskeni) || null;

/** True inside the Taskeni Mac app. */
export function isMacShell() {
  return typeof window !== 'undefined' && !!handler() && !!window.TaskeniNative && window.TaskeniNative.platform === 'macos';
}

function post(msg) {
  try { handler().postMessage(msg); } catch { /* the app went away */ }
}

/** Whether a mousedown on `target` should move the window. */
export function isDragTarget(target) {
  for (let el = target; el && el.nodeType === 1 && el !== document.documentElement; el = el.parentElement) {
    if (el.matches(INTERACTIVE)) return false;
    const zone = el.getAttribute('data-tk-drag');
    if (zone != null) return zone !== 'self' || el === target;
  }
  return false;
}

function onMouseDown(e) {
  if (e.button !== 0 || e.ctrlKey || !isDragTarget(e.target)) return;
  // No text selection or focus change, like a native title bar.
  e.preventDefault();
  if (e.detail === 2) post({ type: 'titlebarDoubleClick' });
  else if (e.detail === 1) post({ type: 'windowDrag' });
}

function onNativeEvent(e) {
  const d = (e && e.detail) || {};
  const root = document.documentElement;
  if (d.type === 'fullscreen') {
    if (d.on) root.setAttribute('data-fullscreen', ''); else root.removeAttribute('data-fullscreen');
    d.handled = true;
  } else if (d.type === 'titlebar') {
    root.setAttribute('data-titlebar', d.inset ? 'inset' : 'standard');
    // Where the buttons end (CSS px): they keep their size when the page is zoomed.
    if (typeof d.buttonsRight === 'number' && isFinite(d.buttonsRight)) root.style.setProperty('--tk-mac-buttons-right', d.buttonsRight + 'px');
    d.handled = true;
  }
}

const noSubscribe = () => () => {};

export default function MacShell() {
  const mac = useSyncExternalStore(noSubscribe, isMacShell, () => false);
  useEffect(() => {
    if (!mac) return undefined;
    document.documentElement.setAttribute('data-shell', 'mac');
    window.addEventListener('mousedown', onMouseDown, true);
    window.addEventListener('taskeni-native', onNativeEvent);
    post({ type: 'shell', version: 1 });
    return () => {
      window.removeEventListener('mousedown', onMouseDown, true);
      window.removeEventListener('taskeni-native', onNativeEvent);
    };
  }, [mac]);
  // The strip along the top of the window: drags it on every page (12px over the app's gutter;
  // the full title bar height, opaque, on pages without a sidebar such as sign-in).
  return mac ? <div className="tk-mac-titlebar" data-tk-drag="" aria-hidden="true" /> : null;
}
