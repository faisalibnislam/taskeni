import React from 'react';
import { ContextMenu } from './ContextMenu.jsx';

/*
 * Replaces the browser's right-click menu everywhere it's mounted (the app, the admin panel, the
 * site). One listener on the document builds the menu from what was clicked:
 *
 *   1. a text field: Undo, Redo, Cut, Copy, Paste, Select all;
 *   2. otherwise selected text: Copy, plus whatever `extra.selection(text)` adds;
 *   3. the nearest [data-ctx="kind:id"] element: `resolve(kind, id, el)` (the host's own menus);
 *   4. a link: Open, Open in new tab, Copy link; an image: Open, Copy address, Download;
 *   5. nothing specific: the host's page menu, then Back, Forward, Reload, Copy page link.
 *
 * Long-press on touch screens fires the same event, so phones get the same menus.
 */

const TEXT_TYPES = new Set(['text', 'search', 'email', 'url', 'tel', 'password', 'number', '']);
const isField = (el) => el && ((el.tagName === 'INPUT' && TEXT_TYPES.has((el.getAttribute('type') || '').toLowerCase())) || el.tagName === 'TEXTAREA');
const sep = { separator: true };

/** The nearest element marked data-ctx="kind:id". */
function findCtx(target) {
  const el = target.closest('[data-ctx]');
  if (!el) return null;
  const raw = el.getAttribute('data-ctx') || '';
  const i = raw.indexOf(':');
  return { kind: i < 0 ? raw : raw.slice(0, i), id: i < 0 ? '' : raw.slice(i + 1), el };
}

/** Joins groups of items with separators, dropping empty groups. */
export function joinGroups(groups) {
  const out = [];
  groups.filter((g) => g && g.length).forEach((g) => { if (out.length) out.push(sep); out.push(...g); });
  return out;
}

async function writeClipboard(text) {
  try { await navigator.clipboard.writeText(text); return true; } catch { /* fall through */ }
  try {
    const ta = document.createElement('textarea');
    ta.value = text; ta.setAttribute('readonly', ''); ta.style.position = 'fixed'; ta.style.opacity = '0';
    document.body.appendChild(ta); ta.select();
    const ok = document.execCommand('copy');
    document.body.removeChild(ta);
    return ok;
  } catch { return false; }
}

function fieldItems(el, notify) {
  const isPw = el.tagName === 'INPUT' && (el.getAttribute('type') || '').toLowerCase() === 'password';
  const ro = el.readOnly || el.disabled;
  let start = 0, end = 0;
  try { start = el.selectionStart ?? 0; end = el.selectionEnd ?? 0; } catch { /* number inputs */ }
  const picked = el.value ? String(el.value).slice(start, end) : '';
  const restore = () => { el.focus({ preventScroll: true }); try { el.setSelectionRange(start, end); } catch { /* number inputs */ } };
  const mod = /Mac|iPhone|iPad/.test(navigator.platform) ? '⌘' : 'Ctrl+';
  return [
    { label: 'Undo', icon: 'arrow-left', shortcut: mod + 'Z', disabled: ro, onSelect: () => { restore(); document.execCommand('undo'); } },
    { label: 'Redo', icon: 'arrow-right', shortcut: mod + (mod === '⌘' ? '⇧Z' : 'Y'), disabled: ro, onSelect: () => { restore(); document.execCommand('redo'); } },
    sep,
    { label: 'Cut', icon: 'copy', shortcut: mod + 'X', disabled: ro || !picked || isPw, onSelect: async () => { restore(); if (await writeClipboard(picked)) document.execCommand('delete'); } },
    { label: 'Copy', icon: 'copy', shortcut: mod + 'C', disabled: !picked || isPw, onSelect: () => { writeClipboard(picked); restore(); } },
    {
      label: 'Paste', icon: 'download', shortcut: mod + 'V', disabled: ro,
      onSelect: async () => {
        restore();
        try {
          const text = await navigator.clipboard.readText();
          if (!document.execCommand('insertText', false, text)) el.setRangeText(text, start, end, 'end');
        } catch { if (notify) notify('Press ' + mod + 'V to paste. The browser didn’t allow reading the clipboard.'); }
      },
    },
    { label: 'Select all', icon: 'check', shortcut: mod + 'A', disabled: !el.value, onSelect: () => { el.focus({ preventScroll: true }); el.select(); } },
  ];
}

function editableItems(root, notify) {
  const sel = window.getSelection();
  const range = sel && sel.rangeCount ? sel.getRangeAt(0).cloneRange() : null;
  const picked = sel ? sel.toString() : '';
  const restore = () => { root.focus({ preventScroll: true }); if (range) { const s = window.getSelection(); s.removeAllRanges(); s.addRange(range); } };
  const mod = /Mac|iPhone|iPad/.test(navigator.platform) ? '⌘' : 'Ctrl+';
  return [
    { label: 'Undo', icon: 'arrow-left', shortcut: mod + 'Z', onSelect: () => { restore(); document.execCommand('undo'); } },
    { label: 'Redo', icon: 'arrow-right', shortcut: mod + (mod === '⌘' ? '⇧Z' : 'Y'), onSelect: () => { restore(); document.execCommand('redo'); } },
    sep,
    { label: 'Cut', icon: 'copy', shortcut: mod + 'X', disabled: !picked, onSelect: async () => { restore(); if (await writeClipboard(picked)) document.execCommand('delete'); } },
    { label: 'Copy', icon: 'copy', shortcut: mod + 'C', disabled: !picked, onSelect: () => { writeClipboard(picked); restore(); } },
    { label: 'Paste', icon: 'download', shortcut: mod + 'V', onSelect: async () => { restore(); try { document.execCommand('insertText', false, await navigator.clipboard.readText()); } catch { if (notify) notify('Press ' + mod + 'V to paste. The browser didn’t allow reading the clipboard.'); } } },
    { label: 'Select all', icon: 'check', shortcut: mod + 'A', onSelect: () => { root.focus({ preventScroll: true }); const s = window.getSelection(); const r = document.createRange(); r.selectNodeContents(root); s.removeAllRanges(); s.addRange(r); } },
  ];
}

function linkItems(a, go, notify) {
  const href = a.href;
  let internal = false;
  try { internal = new URL(href).origin === window.location.origin; } catch { /* mailto: etc. */ }
  const isMail = href.startsWith('mailto:');
  return [
    { label: isMail ? 'Write email' : 'Open link', icon: 'arrow-up-right', onSelect: () => { if (internal && go) go(new URL(href).pathname + new URL(href).search + new URL(href).hash); else if (isMail) window.location.href = href; else window.open(href, '_blank', 'noopener'); } },
    isMail ? null : { label: 'Open in new tab', icon: 'maximize-2', onSelect: () => window.open(href, '_blank', 'noopener') },
    { label: isMail ? 'Copy email address' : 'Copy link', icon: 'link', onSelect: async () => { if (await writeClipboard(isMail ? href.slice(7).split('?')[0] : href) && notify) notify(isMail ? 'Email address copied' : 'Link copied'); } },
  ].filter(Boolean);
}

function imageItems(img, notify) {
  const src = img.currentSrc || img.src;
  if (!src || src.startsWith('data:')) return [];
  const name = (src.split('?')[0].split('/').pop() || 'image');
  return [
    { label: 'Open image in new tab', icon: 'maximize-2', onSelect: () => window.open(src, '_blank', 'noopener') },
    { label: 'Copy image address', icon: 'link', onSelect: async () => { if (await writeClipboard(src) && notify) notify('Image address copied'); } },
    { label: 'Download image', icon: 'download', onSelect: () => { const a = document.createElement('a'); a.href = src; a.download = name; document.body.appendChild(a); a.click(); a.remove(); } },
  ];
}

function browserItems(notify) {
  return [
    { label: 'Back', icon: 'arrow-left', disabled: window.history.length < 2, onSelect: () => window.history.back() },
    { label: 'Forward', icon: 'arrow-right', onSelect: () => window.history.forward() },
    { label: 'Reload', icon: 'repeat', onSelect: () => window.location.reload() },
    sep,
    { label: 'Copy page link', icon: 'link', onSelect: async () => { if (await writeClipboard(window.location.href) && notify) notify('Link copied'); } },
  ];
}

/**
 * Mount once per page; `fallback` marks the site-wide one that steps aside for a page-level host. Props:
 *   find(target) → { kind, id, el } | null       what was clicked (default: nearest [data-ctx])
 *   skip(event) → boolean                        leave the event alone (a drag in progress)
 *   resolve(kind, id, el, event) → items | null   menus for those objects
 *   page(event) → items                          the page-level menu (search, add a task, …)
 *   selection(text) → items                      extra actions for selected text
 *   go(path)                                     in-app navigation for internal links
 *   notify(message)                              a short confirmation (toast)
 */
export function ContextMenuHost({ fallback = false, find = findCtx, skip = null, resolve = null, page = null, selection = null, go = null, notify = null }) {
  const [menu, setMenu] = React.useState(null);
  const props = React.useRef({});
  React.useLayoutEffect(() => { props.current = { find, skip, resolve, page, selection, go, notify }; });

  // A page-level host (the app, the admin panel) takes over from the site-wide fallback while it's mounted.
  React.useEffect(() => {
    if (fallback) return undefined;
    const root = document.documentElement;
    root.setAttribute('data-ctx-owner', String(Number(root.getAttribute('data-ctx-owner') || 0) + 1));
    return () => {
      const n = Number(root.getAttribute('data-ctx-owner') || 1) - 1;
      if (n > 0) root.setAttribute('data-ctx-owner', String(n)); else root.removeAttribute('data-ctx-owner');
    };
  }, [fallback]);

  React.useEffect(() => {
    const onMenu = (e) => {
      if (fallback && document.documentElement.hasAttribute('data-ctx-owner')) return;
      e.preventDefault();
      const { find: fd, skip: sk, resolve: res, page: pg, selection: selX, go: nav, notify: say } = props.current;
      const t = e.target instanceof Element ? e.target : e.target && e.target.parentElement;
      if (!t || t.closest('[role="menu"]') || (sk && sk(e))) return;
      const groups = [];
      const field = t.closest('input, textarea');
      const editable = !field && t.closest('[contenteditable="true"], [contenteditable=""]');
      const text = (window.getSelection && window.getSelection().toString().trim()) || '';
      if (isField(field)) groups.push(fieldItems(field, say));
      else if (editable) groups.push(editableItems(editable, say));
      else if (text) {
        groups.push([{ label: 'Copy', icon: 'copy', onSelect: async () => { if (await writeClipboard(text) && say) say('Copied'); } }].concat(selX ? selX(text) || [] : []));
      }
      const hit = fd(t);
      const owner = hit ? hit.el : null;
      if (hit && res && !isField(field) && !editable) {
        const items = res(hit.kind, hit.id, owner, e);
        if (items && items.length) groups.push(items);
      }
      const a = t.closest('a[href]');
      // A link inside an object (a card that wraps a link) uses the object's own Open and Copy link.
      if (a && !isField(field) && !editable && !(owner && owner.contains(a) && groups.length)) groups.push(linkItems(a, nav, say));
      const img = t.closest('img');
      if (img && !owner) groups.push(imageItems(img, say));
      if (!groups.length) groups.push((pg && pg(e)) || [], browserItems(say));
      const items = joinGroups(groups);
      if (!items.length) return;
      // From the keyboard (Shift+F10, the Menu key) there's no pointer: open at the focused element.
      if (!e.clientX && !e.clientY) {
        const r = (owner || t).getBoundingClientRect();
        setMenu({ x: r.left + 12, y: r.bottom, items });
        return;
      }
      setMenu({ x: e.clientX, y: e.clientY, items });
    };
    document.addEventListener('contextmenu', onMenu);
    return () => document.removeEventListener('contextmenu', onMenu);
  }, [fallback]);

  const close = React.useCallback(() => setMenu(null), []);
  return menu ? <ContextMenu x={menu.x} y={menu.y} items={menu.items} onClose={close} /> : null;
}

export { writeClipboard };
