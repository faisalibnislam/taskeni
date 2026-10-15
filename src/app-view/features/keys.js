/*
 * Keyboard shortcuts: one table used by the key handler, the "?" sheet, and the command palette.
 * Keys are written as combos ("mod+k", "shift+x", "enter") or two-key sequences ("g h").
 * "mod" is ⌘ on macOS and Ctrl elsewhere.
 */

export const SHORTCUTS = [
  { id: 'palette', keys: ['mod+k'], label: 'Command palette', group: 'General' },
  { id: 'assistant', keys: ['mod+j'], label: 'Ask Taskeni', group: 'General' },
  { id: 'search', keys: ['/'], label: 'Search', group: 'General' },
  { id: 'help', keys: ['?'], label: 'Keyboard shortcuts', group: 'General' },
  { id: 'undo', keys: ['mod+z'], label: 'Undo the last change', group: 'General' },
  { id: 'quickAdd', keys: ['q'], label: 'Quick add a task anywhere', group: 'General' },
  { id: 'goHome', keys: ['g h'], label: 'Go to Home', group: 'Navigate' },
  { id: 'goMy', keys: ['g m'], label: 'Go to My tasks', group: 'Navigate' },
  { id: 'goBoards', keys: ['g b'], label: 'Go to Boards', group: 'Navigate' },
  { id: 'goInbox', keys: ['g i'], label: 'Go to Notifications', group: 'Navigate' },
  { id: 'goSettings', keys: ['g s'], label: 'Go to Settings', group: 'Navigate' },
  { id: 'next', keys: ['j', 'arrowdown'], label: 'Next task', group: 'Move around' },
  { id: 'prev', keys: ['k', 'arrowup'], label: 'Previous task', group: 'Move around' },
  { id: 'right', keys: ['arrowright'], label: 'Next list (Board view)', group: 'Move around' },
  { id: 'left', keys: ['arrowleft'], label: 'Previous list (Board view)', group: 'Move around' },
  { id: 'open', keys: ['enter', 'o'], label: 'Open the focused task', group: 'Move around' },
  { id: 'newTask', keys: ['n'], label: 'New task in this list', group: 'Tasks' },
  { id: 'edit', keys: ['e'], label: 'Edit title', group: 'Tasks' },
  { id: 'assignMe', keys: ['a'], label: 'Assign to me (or unassign)', group: 'Tasks' },
  { id: 'due', keys: ['d'], label: 'Set due date', group: 'Tasks' },
  { id: 'labels', keys: ['l'], label: 'Labels', group: 'Tasks' },
  { id: 'move', keys: ['m'], label: 'Move to list', group: 'Tasks' },
  { id: 'done', keys: ['mod+enter'], label: 'Mark done / reopen', group: 'Tasks' },
  { id: 'select', keys: ['x'], label: 'Select (for bulk actions)', group: 'Selection' },
  { id: 'selectRange', keys: ['shift+x'], label: 'Select a range', group: 'Selection' },
  { id: 'selectAll', keys: ['mod+a'], label: 'Select all tasks in view', group: 'Selection' },
  { id: 'escape', keys: ['escape'], label: 'Close, clear selection, go back', group: 'Selection' },
];

export const isMac = () => typeof navigator !== 'undefined' && /Mac|iPhone|iPad/.test(navigator.platform || navigator.userAgent || '');

/** The combo string for a keydown event, e.g. "mod+k", "shift+x", "?", "arrowdown". */
export function comboOf(e) {
  const parts = [];
  if (e.metaKey || e.ctrlKey) parts.push('mod');
  if (e.altKey) parts.push('alt');
  let k = e.key || '';
  if (k === ' ') k = 'space';
  if (k === 'Esc') k = 'escape';
  k = k.toLowerCase();
  // Shift is part of the character for symbols ("?"); only name it for letters and named keys.
  if (e.shiftKey && (k.length > 1 || /[a-z]/.test(k))) parts.push('shift');
  parts.push(k);
  return parts.join('+');
}

/** Human label for a combo, using ⌘/Ctrl, arrows, and capital letters. */
export function keyLabel(combo, mac = isMac()) {
  return combo.split(' ').map((step) => step.split('+').map((p) => {
    if (p === 'mod') return mac ? '⌘' : 'Ctrl';
    if (p === 'shift') return mac ? '⇧' : 'Shift';
    if (p === 'alt') return mac ? '⌥' : 'Alt';
    if (p === 'enter') return mac ? '↩' : 'Enter';
    if (p === 'escape') return 'Esc';
    if (p === 'arrowdown') return '↓';
    if (p === 'arrowup') return '↑';
    if (p === 'arrowleft') return '←';
    if (p === 'arrowright') return '→';
    return p.length === 1 ? p.toUpperCase() : p;
  }).join(mac ? '' : '+')).join(' then ');
}

export function isTypingTarget(el) {
  if (!el || el === document.body) return false;
  const tag = el.tagName;
  if (tag === 'INPUT') {
    const type = (el.getAttribute('type') || 'text').toLowerCase();
    return !['checkbox', 'radio', 'button', 'submit', 'range', 'color', 'file'].includes(type);
  }
  return tag === 'TEXTAREA' || tag === 'SELECT' || !!el.isContentEditable;
}

/**
 * Matches keydown events against the table, including two-key sequences.
 * `feed(e)` returns the matched shortcut id, "pending" while waiting for the second key, or null.
 */
export function createMatcher(table = SHORTCUTS, { timeout = 1200, now = () => Date.now() } = {}) {
  const single = new Map();
  const seqs = new Map();
  for (const s of table) {
    for (const k of s.keys) {
      if (k.includes(' ')) seqs.set(k, s.id);
      else single.set(k, s.id);
    }
  }
  const leaders = new Set([...seqs.keys()].map((k) => k.split(' ')[0]));
  let pending = null;
  return {
    feed(e) {
      const c = comboOf(e);
      if (['mod', 'shift', 'alt', 'control', 'meta'].includes(c.split('+').pop())) return null; // bare modifier
      if (pending && now() - pending.at < timeout) {
        const id = seqs.get(pending.key + ' ' + c);
        pending = null;
        if (id) return id;
      }
      pending = null;
      if (leaders.has(c)) {
        pending = { key: c, at: now() };
        return 'pending';
      }
      return single.get(c) ?? null;
    },
    reset() { pending = null; },
  };
}
