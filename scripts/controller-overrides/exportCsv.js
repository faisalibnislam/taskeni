/* Table view and Settings → Data: the tasks you're looking at (or the whole workspace) as a CSV
   that opens cleanly in Excel, Numbers, and Google Sheets. */
exportCsv(scope) {
  const S = this.S; const me = S.session.userId;
  const r = this.state.route || {};
  let tasks;
  let name;
  if (scope && scope.taskIds) { tasks = scope.taskIds.map((id) => S.tasks[id]).filter(Boolean); name = scope.name || 'tasks'; }
  else if (r.name === 'board' && S.boards[r.boardId]) { tasks = this.T.visibleTasks(S, me).filter((t) => t.boardId === r.boardId && !t.archived); name = S.boards[r.boardId].name; }
  else if (r.name === 'my') { tasks = this.T.visibleTasks(S, me).filter((t) => (t.assigneeIds || []).indexOf(me) >= 0 && !t.archived); name = 'My tasks'; }
  else { tasks = this.T.visibleTasks(S, me).filter((t) => !t.archived); name = S.workspaces[S.currentWorkspaceId].name; }
  const csv = tasksToCsv({ tasks, boards: S.boards, lists: S.lists, users: S.users });
  const blob = new Blob([csv], { type: 'text/csv;charset=utf-8' });
  const a = document.createElement('a');
  a.href = URL.createObjectURL(blob);
  a.download = name.replace(/[\\/:*?"<>|]+/g, '-') + ' ' + S.demoDate + '.csv';
  document.body.appendChild(a); a.click(); a.remove();
  setTimeout(() => URL.revokeObjectURL(a.href), 2000);
  this.pushToast({ tone: 'success', title: 'Exported ' + tasks.length + (tasks.length === 1 ? ' task' : ' tasks'), description: a.download });
}
