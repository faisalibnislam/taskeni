async flush() {
  clearTimeout(this._flushT);
  this._flushT = null;
  if (!this.S || !this._shadow) return;
  const ops = diffState(this._shadow, this.S);
  this._shadow = clone(this.S);
  if (this.S.currentWorkspaceId !== this.props.data.wsId && this.props.onWorkspace) this.props.onWorkspace(this.S.currentWorkspaceId);
  if (!ops.length) return;
  const batch = { ops };
  this._pendingOps.push(batch);
  try {
    const res = await this.props.api.apply({ ops });
    if (res && res.generated) {
      this.pushToast({ title: res.generated === 1 ? '1 recurring occurrence generated' : res.generated + ' recurring occurrences generated' });
    }
  } catch (err) {
    // The server said no: drop the change and show the server's state again.
    this.pushToast({ tone: 'error', title: "Couldn't save your changes", description: errorText(err) });
    this._pendingOps = this._pendingOps.filter((b) => b !== batch);
    this.ingest();
    return;
  } finally {
    this._pendingOps = this._pendingOps.filter((b) => b !== batch);
  }
}
