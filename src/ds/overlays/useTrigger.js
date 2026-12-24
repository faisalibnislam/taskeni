import React from 'react';

/**
 * Makes whatever opens a menu or popover reachable from the keyboard. Many triggers are plain text or
 * a chip rather than a button; those get the role, a place in the Tab order, and Enter, Space or ↓ to
 * open. A trigger that is already a button keeps its own behaviour and only learns `aria-expanded`.
 */
export function useTrigger({ anchor, open, setOpen, popup, label }) {
  const [plain, setPlain] = React.useState(false);
  const [silent, setSilent] = React.useState(false); // nothing to read out: a row of faces, an icon
  React.useLayoutEffect(() => {
    const own = anchor.current && anchor.current.querySelector('button, a[href], input, [tabindex]');
    // Only the page knows whether the trigger holds a button.
    // eslint-disable-next-line react-hooks/set-state-in-effect
    setPlain(!own);
    setSilent(!own && !!anchor.current && !anchor.current.textContent.trim());
    if (own) { own.setAttribute('aria-haspopup', popup); own.setAttribute('aria-expanded', open ? 'true' : 'false'); }
  });
  return {
    onClick: () => setOpen(!open),
    'data-open': open ? '' : undefined,
    ...(plain ? {
      role: 'button', tabIndex: 0, 'aria-haspopup': popup, 'aria-expanded': open, className: 'tk-trigger', 'aria-label': silent ? label : undefined,
    } : null),
    onKeyDown: (e) => {
      const down = e.key === 'ArrowDown' && !open;
      if (!down && !(plain && (e.key === 'Enter' || e.key === ' '))) return;
      if (e.target.matches && e.target.matches('input, textarea')) return;
      e.preventDefault();
      setOpen(!open);
    },
  };
}

/** Focus goes back to the trigger when a panel that held it closes. */
export function focusAnchor(anchor) {
  const el = anchor.current;
  if (!el) return;
  const target = el.matches('[tabindex]') ? el : el.querySelector('button, a[href], [tabindex]');
  if (target) target.focus({ preventScroll: true });
}
