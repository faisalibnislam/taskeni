/* ⌘K / Ctrl+K focuses search. Escape backs out one layer at a time:
   drag → search results → dialog → file preview → open task. */
hotkeys(e) {
  if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === 'k') {
    e.preventDefault();
    const el = document.querySelector('input[placeholder="Search boards and tasks"]');
    if (el) el.focus();
    return;
  }
  if (e.key !== 'Escape') return;
  const ui = this.state.ui || {};
  const r = this.state.route || {};
  if (this._press) { this.cancelPress(); return; }
  if (this.state.searchOpen) { this.setState({ searchOpen: false }); return; }
  if (this.state.dialog) { this.closeDialog(); return; }
  if (ui.previewId) { this.setUI({ previewTask: null, previewId: null, previewText: null }); return; }
  // Leave an in-progress inline edit (title, comment) to the field's own Escape handling.
  const t = e.target;
  if (t && (t.tagName === 'INPUT' || t.tagName === 'TEXTAREA' || t.isContentEditable)) return;
  if (r.name === 'board' && r.taskId) { this.go('/b/' + r.boardId + (r.view && r.view !== 'board' ? '?view=' + r.view : '')); return; }
  if (ui.openTaskId) this.setUI({ openTaskId: null });
}
