/* Settings → Data, onboarding, and Boards: import a Trello board export (JSON) as a new board. */
async importTrello() {
  const file = await this.pickFile('.json,application/json');
  if (!file) return;
  let json;
  try { json = JSON.parse(await file.text()); } catch (e) { json = null; }
  const S = this.S; const T = this.T; const meId = S.session.userId;
  const ws = S.workspaces[S.currentWorkspaceId];
  const members = ws.memberIds.map((id) => S.users[id]).filter(Boolean).map((u) => ({ id: u.id, email: u.email, name: u.name }));
  let res;
  try {
    if (!json || !isTrelloExport(json)) throw new Error("That file isn't a Trello board export. In Trello, open the board menu → Print, export and share → Export as JSON.");
    res = mapTrelloExport(json, { wsId: ws.id, meId, uid: T.uid, members, nextKey: () => this.nextKey(), today: S.demoDate });
  } catch (err) {
    this.pushToast({ tone: 'error', title: "Couldn't import " + file.name, description: err && err.message ? err.message : String(err) });
    return;
  }
  const { board, lists, tasks, summary } = res;
  const apply = () => {
    S.boards[board.id] = board;
    lists.forEach((l) => { S.lists[l.id] = l; });
    tasks.forEach((t) => { S.tasks[t.id] = t; });
  };
  if (S.session.onboarding) {
    // Last onboarding step: the imported board is the first board.
    apply();
    delete S.session.onboarding;
    this.touch();
    this.go('/b/' + board.id);
    this.pushToast({ tone: 'success', title: 'Welcome to Taskeni', description: summary });
    return;
  }
  this.openDialog({
    kind: 'confirm', title: 'Import “' + board.name + '” from Trello?',
    description: summary,
    confirmLabel: 'Import board',
    onConfirm: () => {
      apply();
      this.closeDialog();
      this._undoLabel = 'Import ' + board.name;
      this.touch();
      this.pushToast({ tone: 'success', title: 'Imported ' + board.name, description: summary, actionLabel: 'Open board', onAction: () => this.go('/b/' + board.id) });
    },
  });
}
