/* Browser tab title for the current screen, e.g. "TSK-6 · Product development · Taskeni". */
pageTitle() {
  const S = this.S; const r = this.state.route || {};
  if (!this.state.ready || !S) return 'Taskeni';
  if (S.session.onboarding) return 'Welcome · Taskeni';
  const names = { home: 'Home', boards: 'All boards', my: 'My tasks', inbox: 'Notifications', search: 'Search', members: 'Members', activity: 'Team activity', reports: 'Reports', settings: 'Settings' };
  if (r.name === 'board') {
    const b = S.boards[r.boardId];
    const t = r.taskId ? S.tasks[r.taskId] : null;
    return [t ? t.key || t.title : null, b ? b.name : 'Board', 'Taskeni'].filter(Boolean).join(' · ');
  }
  const unread = S.notifications.filter((n) => n.userId === S.session.userId && !n.read).length;
  return (unread ? '(' + unread + ') ' : '') + (names[r.name] || 'Home') + ' · Taskeni';
}
