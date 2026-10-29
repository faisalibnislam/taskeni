/*
 * Cut-off lines: a scrolling area marked data-cut-lines gets a very light fixed line at an edge
 * where its content is cut off (data-cut-top while content is hidden above, data-cut-bottom while
 * it's hidden below), like the sidebar's scrolling part. The lines themselves are CSS (skin.css,
 * [data-cut-lines]). data-cut-lines="top" or "bottom" draws only that edge, for areas whose other
 * edge is already a card's border.
 *
 * One listener for the whole app: scroll events are caught as they're captured, and new or changed
 * content is picked up by a MutationObserver and a ResizeObserver, batched to one pass per frame.
 */
const SEL = '[data-cut-lines]';

function mark(el) {
  const top = el.scrollTop > 0;
  const bottom = el.scrollTop + el.clientHeight < el.scrollHeight - 1;
  if (top !== el.hasAttribute('data-cut-top')) el.toggleAttribute('data-cut-top', top);
  if (bottom !== el.hasAttribute('data-cut-bottom')) el.toggleAttribute('data-cut-bottom', bottom);
}

/** Starts watching; returns a function that stops it. */
export function installCutLines() {
  if (typeof window === 'undefined' || typeof ResizeObserver === 'undefined') return () => {};
  const seen = new WeakSet();
  let queued = false;
  const run = () => {
    queued = false;
    document.querySelectorAll(SEL).forEach((el) => {
      if (!seen.has(el)) { seen.add(el); ro.observe(el); }
      mark(el);
    });
  };
  const schedule = () => { if (!queued) { queued = true; requestAnimationFrame(run); } };
  const ro = new ResizeObserver(schedule);
  const onScroll = (e) => { if (e.target instanceof Element && e.target.matches(SEL)) mark(e.target); };
  document.addEventListener('scroll', onScroll, { capture: true, passive: true });
  // Content coming and going inside a scrolling area changes what's cut off without resizing it.
  // The cut marks are attributes, which this doesn't watch, so marking never loops.
  const mo = new MutationObserver(schedule);
  mo.observe(document.body, { childList: true, subtree: true, characterData: true });
  window.addEventListener('resize', schedule);
  schedule();
  return () => {
    document.removeEventListener('scroll', onScroll, { capture: true });
    mo.disconnect(); ro.disconnect(); window.removeEventListener('resize', schedule);
  };
}
