/* "Add a task", Q, and N outside a board: the smart quick add dialog (features/QuickAdd). */
openQuickAdd(opts) {
  if (this._fx) this._fx.open('quickadd', opts || {});
}
