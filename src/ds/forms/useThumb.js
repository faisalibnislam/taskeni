import React from 'react';

/**
 * Where the selected option of a row sits ({ x, w }), so one shape can slide between options
 * instead of blinking from one to the next (SegmentedControl's tile, Tabs' underline). `moving` is
 * false for the first placement, so nothing slides in when the page opens.
 */
export function useThumb(selected) {
  const box = React.useRef(null);
  const [at, setAt] = React.useState(null);
  const placed = React.useRef(false);
  const measure = React.useCallback(() => {
    const el = box.current && box.current.querySelector('[aria-selected="true"]');
    const next = el ? { x: el.offsetLeft, w: el.offsetWidth, moving: placed.current } : null;
    if (el) placed.current = true;
    setAt((prev) => (prev && next && prev.x === next.x && prev.w === next.w ? prev : next));
  }, []);
  // Every render: a label or count can change the widths without changing the selection. It measures
  // the page and only sets state when the answer changed, so it settles after one extra pass.
  // eslint-disable-next-line react-hooks/set-state-in-effect
  React.useLayoutEffect(() => { measure(); });
  // A row wider than its scroller (a phone) brings the selected option into view, sideways only.
  React.useEffect(() => {
    const el = box.current && box.current.querySelector('[aria-selected="true"]');
    let scroller = el && el.parentElement;
    while (scroller && scroller !== document.body && scroller.scrollWidth <= scroller.clientWidth + 1) scroller = scroller.parentElement;
    if (!el || !scroller || scroller === document.body || !/auto|scroll/.test(getComputedStyle(scroller).overflowX)) return;
    const e = el.getBoundingClientRect(), r = scroller.getBoundingClientRect();
    if (e.left < r.left) scroller.scrollBy({ left: e.left - r.left - 24 });
    else if (e.right > r.right) scroller.scrollBy({ left: e.right - r.right + 24 });
  }, [selected]);
  React.useEffect(() => {
    if (typeof ResizeObserver === 'undefined' || !box.current) return undefined;
    const ro = new ResizeObserver(measure);
    ro.observe(box.current);
    return () => ro.disconnect();
  }, [measure, selected]);
  return { box, at };
}

/** ← and → (and Home, End) move between the options of a tab row, as in every native tab bar. */
export function onTabKeys(e) {
  const keys = { ArrowLeft: -1, ArrowUp: -1, ArrowRight: 1, ArrowDown: 1 };
  if (!(e.key in keys) && e.key !== 'Home' && e.key !== 'End') return;
  const tabs = Array.from(e.currentTarget.querySelectorAll('[role="tab"]:not(:disabled)'));
  const i = tabs.indexOf(document.activeElement);
  if (i < 0) return;
  e.preventDefault();
  e.stopPropagation();
  const next = e.key === 'Home' ? 0 : e.key === 'End' ? tabs.length - 1 : (i + keys[e.key] + tabs.length) % tabs.length;
  tabs[next].focus();
  tabs[next].click();
}
