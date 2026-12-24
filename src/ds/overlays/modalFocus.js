// Shared modal behavior for dialogs and task drawers. Nested modals own focus in stack order.
const layers = [];
let previousOverflow;
const selector = 'button:not([disabled]), [href], input:not([disabled]):not([type="hidden"]), select:not([disabled]), textarea:not([disabled]), [tabindex]:not([tabindex="-1"])';

// Layers that are not part of the modal stack but sit above it: the command palette, context
// menus, the Keni AI panel and portalled pickers. Focus and keys inside them are theirs.
const otherLayer = '[aria-modal="true"], [role="dialog"], [role="menu"], [data-tk-floating], [data-keni-panel]';

function focusable(root) {
  return Array.from(root.querySelectorAll(selector)).filter(el => el.tabIndex >= 0 && !el.closest('[inert]') && el.getClientRects().length > 0);
}

export function activateModal(panel, onClose) {
  const before = document.activeElement;
  const layer = { panel };
  layers.push(layer);
  if (layers.length === 1) {
    previousOverflow = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
  }
  const top = () => layers.at(-1) === layer;
  // Pickers render in a portal, but remain part of the dialog which opened them.
  const roots = () => [panel, ...Array.from(document.querySelectorAll('[data-tk-modal-owner]')).filter(el => el.dataset.tkModalOwner === panel.id)];
  const contains = target => roots().some(root => root.contains(target));
  const elsewhere = target => !!target?.closest && !contains(target) && !!target.closest(otherLayer);
  const first = () => (focusable(panel)[0] || panel).focus({ preventScroll: true });
  const timer = setTimeout(() => {
    if (!top() || contains(document.activeElement)) return;
    // A window you read first (the task) takes the focus itself, so no field starts out highlighted.
    if (panel.dataset.tkFocus === 'panel') { panel.focus({ preventScroll: true }); return; }
    const items = focusable(panel);
    const input = items.find(el => el.matches('input:not([type="checkbox"]):not([type="radio"]), textarea, select, [contenteditable="true"]'));
    // Nothing to type: the action Enter should do. A dangerous one starts on Cancel instead.
    const actions = [...panel.querySelectorAll('.tk-dialog-footer button:not([disabled])')];
    const action = panel.dataset.tone === 'danger' ? actions[0] : actions.at(-1);
    (input || action || panel).focus({ preventScroll: true });
  }, 0);
  const keydown = event => {
    if (!top() || event.defaultPrevented || elsewhere(event.target)) return;
    if (event.key === 'Escape' && onClose) {
      // Escape that ends an IME composition belongs to the text field.
      if (event.isComposing) return;
      event.preventDefault();
      event.stopImmediatePropagation();
      onClose();
    } else if (event.key === 'Tab') {
      const items = roots().flatMap(focusable);
      const index = items.indexOf(document.activeElement);
      if (!items.length) { event.preventDefault(); panel.focus(); }
      else if (event.shiftKey && index <= 0) { event.preventDefault(); items.at(-1).focus(); }
      else if (!event.shiftKey && (index < 0 || index === items.length - 1)) { event.preventDefault(); items[0].focus(); }
    }
  };
  const focusin = event => { if (top() && !contains(event.target) && !elsewhere(event.target)) first(); };
  document.addEventListener('keydown', keydown);
  document.addEventListener('focusin', focusin);
  return () => {
    clearTimeout(timer);
    const wasTop = top();
    const index = layers.indexOf(layer);
    if (index >= 0) layers.splice(index, 1);
    document.removeEventListener('keydown', keydown);
    document.removeEventListener('focusin', focusin);
    if (!layers.length) document.body.style.overflow = previousOverflow;
    if (wasTop && before?.isConnected && (!layers.length || layers.at(-1).panel.contains(before))) before.focus({ preventScroll: true });
  };
}
