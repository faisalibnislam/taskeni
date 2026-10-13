/* Diff the store against what was last synced and send the changes. Coalesced per tick. */
save() {
  clearTimeout(this._flushT);
  this._flushT = setTimeout(() => this.flush(), 0);
}
