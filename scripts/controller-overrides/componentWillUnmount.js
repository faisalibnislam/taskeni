componentWillUnmount() {
  window.removeEventListener('popstate', this._pop);
  window.removeEventListener('resize', this._resize);
  window.removeEventListener('keydown', this._key);
  clearInterval(this._minute);
  clearTimeout(this._flushT);
}
