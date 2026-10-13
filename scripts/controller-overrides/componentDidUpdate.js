componentDidUpdate(prevProps) {
  if (prevProps.data !== this.props.data) this.ingest();
  /* FLIP — measure before the reorder, invert, then release. */
  const prev = this._rects;
  if (!prev) return;
  this._rects = null;
  if (this.reduceMotion()) return;
  Array.prototype.forEach.call(document.querySelectorAll('[data-card], [data-placeholder]'), (el) => {
    const id = el.getAttribute('data-card') || 'ph:' + el.getAttribute('data-placeholder');
    const was = prev[id];
    if (!was) return;
    const now = el.getBoundingClientRect();
    const dx = was.left - now.left; const dy = was.top - now.top;
    if (Math.abs(dx) < 1 && Math.abs(dy) < 1) return;
    el.style.transition = 'none';
    el.style.transform = 'translate3d(' + dx + 'px,' + dy + 'px,0)';
    requestAnimationFrame(() => {
      el.style.transition = 'transform 230ms var(--ease-standard)';
      el.style.transform = 'translate3d(0,0,0)';
    });
  });
}
