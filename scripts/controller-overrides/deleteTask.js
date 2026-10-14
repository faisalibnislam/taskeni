/* Deleting moves a task to Trash for 30 days; Undo (or Settings → Data → Trash) brings it back. */
deleteTask(id) {
  const t = this.S.tasks[id]; if (!t) return;
  const boardId = t.boardId;
  const occurrence = !!(t.seriesId && this.S.series[t.seriesId] && t.occurrenceDate);
  if (occurrence) {
    const s = this.S.series[t.seriesId];
    delete s.generated[t.occurrenceDate];
    s.skipped = (s.skipped || []).concat([t.occurrenceDate]);
  }
  delete this.S.tasks[id];
  this.S.notifications = this.S.notifications.filter((n) => n.taskId !== id);
  this.closeDialog();
  this._undoLabel = 'Delete ' + t.key;
  this.touch();
  if (this.state.route.taskId === id) this.go('/b/' + boardId);
  this.pushToast({
    title: 'Moved to Trash',
    description: occurrence ? 'This one occurrence only; the schedule is unchanged. Restore it from Settings → Data → Trash for 30 days.' : t.key + ' can be restored from Settings → Data → Trash for 30 days.',
    actionLabel: 'Undo', onAction: () => this.undoLast(),
  });
}
