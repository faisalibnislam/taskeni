/* Merge the latest Convex snapshot into the store, replaying changes the server hasn't confirmed yet. */
ingest() {
  const d = this.props.data;
  if (!d || !d.boot || !d.boot.signedIn || d.boot.mfaRequired) return;
  const wsId = d.wsId;
  if (wsId && (!d.core || !d.tasks || !d.threads)) return; // the workspace is still loading
  if (!d.notes) return;
  if (this.S && this._flushT) this.flush(); // never drop an edit that hasn't been diffed yet
  const fresh = buildState({ boot: d.boot, core: wsId ? d.core : null, tasks: wsId ? d.tasks : [], threads: wsId ? d.threads : null, notes: d.notes });
  for (const batch of this._pendingOps) applyOps(fresh, batch.ops);
  for (const up of Object.values(this._uploads)) {
    const t = fresh.tasks[up.taskId];
    if (t && !(t.attachments || []).some((a) => a.id === up.att.id)) t.attachments = (t.attachments || []).concat([up.att]);
  }
  if (!this.S) {
    this.S = fresh;
    this._shadow = clone(fresh);
    this.boot();
    return;
  }
  fresh.demoDate = this.S.demoDate;
  reconcile(this.S, fresh);
  this._shadow = clone(this.S);
  this.setState((s) => ({ rev: s.rev + 1 }));
}
