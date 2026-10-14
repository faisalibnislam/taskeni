confirmDeleteTask(t) {
  this.openDialog({
    kind: 'confirm', tone: 'danger', title: 'Delete this task?',
    description: t.key + ' — "' + t.title + '" moves to Trash for everyone on this board. You can restore it, with its comments and files, for 30 days.',
    confirmLabel: 'Move to Trash', onConfirm: () => this.deleteTask(t.id),
  });
}
