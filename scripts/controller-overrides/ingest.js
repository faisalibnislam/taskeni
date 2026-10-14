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
  // A teammate changing the task I have open gets a quiet notice instead of a silent swap.
  const r = this.state.route || {};
  const openId = (r.name === 'board' && r.taskId) || (this.state.ui && this.state.ui.openTaskId) || null;
  const watch = (t) => (t ? JSON.stringify([t.title, t.description, t.dueDate, t.dueTime, t.assigneeIds, t.listId, t.done, t.priority, t.labelIds, t.checklists]) : null);
  const before = openId ? watch(this.S.tasks[openId]) : null;
  reconcile(this.S, fresh);
  if (openId && before && before !== watch(this.S.tasks[openId]) && !this._flushT) {
    const me = this.S.session.userId;
    const t = this.S.tasks[openId];
    const last = (t.activity || []).filter((a) => a.userId !== me).sort((a, b) => b.at - a.at)[0];
    const who = last && Date.now() - last.at < 120000 && this.S.users[last.userId] ? this.S.users[last.userId].name.split(' ')[0] : 'A teammate';
    this.setUI({ remoteNote: { taskId: openId, name: who, at: Date.now() } });
  }
  this._shadow = clone(this.S);
  this.setState((s) => ({ rev: s.rev + 1 }));
}
