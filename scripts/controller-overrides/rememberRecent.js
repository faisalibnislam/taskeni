/* Recent boards and tasks for the command palette, kept to ten in my preferences. */
rememberRecent(kind, id) {
  const cur = this.S.prefs.recent || [];
  if (cur[0] && cur[0].kind === kind && cur[0].id === id) return;
  this.S.prefs.recent = [{ kind, id }].concat(cur.filter((x) => !(x.kind === kind && x.id === id))).slice(0, 10);
  this.touch();
}
