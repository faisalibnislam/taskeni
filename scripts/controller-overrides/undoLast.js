/* ⌘Z and the Undo buttons: apply the inverse of the most recent local change as a new change. */
undoLast() {
  const entry = (this._undo || []).pop();
  if (!entry || !this.S) { this.pushToast({ title: 'Nothing to undo' }); return; }
  applyOps(this.S, entry.inverse);
  this._undoing = true;
  this.touch();
  this.pushToast({ title: entry.label ? 'Undone: ' + entry.label : 'Undone' });
}
