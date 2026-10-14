/* Settings → Data and the board menu: create tasks from a spreadsheet (CSV) on one board. */
async importCsv(boardId) {
  const S = this.S;
  const boards = this.T.visibleBoards(S, S.session.userId).filter((b) => !b.archived && b.wsId === S.currentWorkspaceId);
  const board = S.boards[boardId] || S.boards[(this.state.route || {}).boardId] || boards[0];
  if (!board) { this.pushToast({ title: 'Create a board first', description: 'Imported tasks need a board.' }); return; }
  const file = await this.pickFile('.csv,text/csv');
  if (!file) return;
  const text = await file.text();
  const lists = board.listOrder.map((id) => S.lists[id]).filter(Boolean);
  const users = Object.values(S.users);
  const { drafts, warnings } = csvToTaskDrafts(text, { board, lists, users });
  if (!drafts.length) { this.pushToast({ tone: 'error', title: 'No tasks found in ' + file.name, description: warnings[0] || 'The file needs a header row with a Title (or Name/Task) column.' }); return; }
  this.openDialog({
    kind: 'confirm', title: 'Import ' + drafts.length + (drafts.length === 1 ? ' task' : ' tasks') + ' into ' + board.name + '?',
    description: (warnings.length ? warnings.slice(0, 4).join(' ') + (warnings.length > 4 ? ' (+' + (warnings.length - 4) + ' more)' : '') : 'Columns were matched by name.'),
    confirmLabel: 'Import tasks',
    onConfirm: () => {
      drafts.forEach((d) => {
        this.addTask(board.id, d.listId || lists[0].id, d.title, true, {
          description: d.description || '', assigneeIds: d.assigneeIds || [], labelIds: d.labelIds || [], priority: d.priority || 'none',
          startDate: d.startDate || null, dueDate: d.dueDate || null, dueTime: d.dueTime || null,
        });
      });
      this.closeDialog();
      this._undoLabel = 'CSV import';
      this.touch();
      this.pushToast({ tone: 'success', title: drafts.length + ' tasks imported', description: 'Into ' + board.name, actionLabel: 'Undo', onAction: () => this.undoLast() });
    },
  });
}
