/* Diff the store against what was last synced and send the changes, in order, in chunks the
   server can take in one transaction. Each local batch keeps its inverse for Undo (⌘Z). */
async flush() {
  clearTimeout(this._flushT);
  this._flushT = null;
  if (!this.S || !this._shadow) return;
  const ops = diffState(this._shadow, this.S);
  // Undo covers what people edit (tasks, lists, boards, schedules, comments) — not inbox reads or preferences.
  const inverse = this._undoing ? [] : diffState(this.S, this._shadow).filter((o) => ['tasks', 'lists', 'boards', 'series', 'comments'].indexOf(o.c) >= 0);
  this._undoing = false;
  const label = this._undoLabel || null;
  this._undoLabel = null;
  this._shadow = clone(this.S);
  if (this.S.currentWorkspaceId !== this.props.data.wsId && this.props.onWorkspace) this.props.onWorkspace(this.S.currentWorkspaceId);
  if (!ops.length) return;
  if (inverse.length) {
    this._undo = (this._undo || []).concat([{ label, inverse, at: Date.now() }]).slice(-30);
  }
  const CHUNK = 400;
  const chunks = [];
  for (let i = 0; i < ops.length; i += CHUNK) chunks.push(ops.slice(i, i + CHUNK));
  const batches = chunks.map((c) => ({ ops: c }));
  this._pendingOps.push(...batches);
  this.setState({ saving: this._pendingOps.length });
  let generated = 0;
  try {
    for (const batch of batches) {
      const res = await this.props.api.apply({ ops: batch.ops });
      if (res && res.generated) generated += res.generated;
      this._pendingOps = this._pendingOps.filter((b) => b !== batch);
      this.setState({ saving: this._pendingOps.length });
    }
    if (generated) this.pushToast({ title: generated === 1 ? '1 recurring occurrence generated' : generated + ' recurring occurrences generated' });
    this.setState({ savedAt: Date.now() });
  } catch (err) {
    // The server said no: drop the change and show the server's state again.
    this.pushToast({ tone: 'error', title: "Couldn't save your changes", description: errorText(err) });
    this._pendingOps = this._pendingOps.filter((b) => batches.indexOf(b) < 0);
    this._undo = (this._undo || []).filter((u) => u.inverse !== inverse);
    this.setState({ saving: this._pendingOps.length, saveError: Date.now() });
    this.ingest();
  }
}
