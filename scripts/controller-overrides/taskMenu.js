taskMenu(t) {
  const b = this.S.boards[t.boardId];
  const lists = b.listOrder.map((id) => this.S.lists[id]).filter(Boolean);
  const fx = (kind) => () => { if (this._fx) this._fx.open(kind, { ids: [t.id] }); };
  return [
    { section: 'Move to' },
  ].concat(lists.map((l) => ({
    label: l.name, icon: l.id === t.listId ? 'check' : 'arrow-right', disabled: l.id === t.listId,
    onSelect: () => this.moveTask(t.id, l.id),
  }))).concat([
    { label: 'Move or copy to another board…', icon: 'columns-3', onSelect: fx('move') },
    { separator: true },
    { label: t.done ? 'Mark incomplete' : 'Mark complete', icon: 'circle-check', onSelect: () => this.toggleDone(t.id) },
    { label: 'Duplicate', icon: 'copy', onSelect: () => this.duplicateTask(t.id) },
    { label: 'Save as template', icon: 'layout-grid', onSelect: () => this.saveTemplate(t) },
    { label: 'Copy link', icon: 'link', onSelect: () => this.copyLink(t) },
    { label: 'Copy for AI', icon: 'sparkles', onSelect: () => FX.copyForAI(this, t.id) },
    { separator: true },
    { label: 'Archive', icon: 'folder', onSelect: () => this.archiveTask(t.id) },
    { label: 'Delete', icon: 'trash', tone: 'danger', onSelect: () => this.confirmDeleteTask(t) },
  ]);
}
