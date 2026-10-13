go(h) {
  const target = h.startsWith('/') ? h : '/' + h;
  if (location.pathname + location.search !== target) history.pushState(null, '', target);
  this._pop();
}
