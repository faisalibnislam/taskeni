inboxVM() {
  const T = this.T; const S = this.S; const me = this.me;
  const prefs = S.prefs.notify || {};
  const kindOn = { assigned: prefs.assigned !== false, mention: prefs.mentions !== false, comment: prefs.comments !== false, deadline: prefs.deadlines !== false };
  const ICON = { mention: 'message-square', assigned: 'user', deadline: 'clock', comment: 'message-square', automation: 'zap', form: 'file-text', system: 'mail' };
  const items = S.notifications
    .filter((n) => n.userId === me.id && kindOn[n.kind] !== false)
    .filter((n) => {
      if (!n.taskId) return n.kind === 'system'; // account messages (e.g. an invitation email bounced)
      const t = S.tasks[n.taskId];
      return t && !t.archived && T.canSeeBoard(S, S.boards[t.boardId], me.id);
    })
    .sort((a, b) => b.at - a.at);
  return {
    items: items.map((n) => {
      const t = n.taskId ? S.tasks[n.taskId] : null;
      const actor = n.actorId ? S.users[n.actorId] : null;
      return {
        id: n.id, unread: !n.read,
        icon: ICON[n.kind] || 'message-square',
        iconColor: n.kind === 'deadline' || n.kind === 'system' ? 'var(--state-warning)' : n.read ? 'var(--text-tertiary)' : 'var(--accent-primary)',
        bg: n.read ? 'var(--surface-default)' : 'var(--melon-25)',
        text: !t ? n.text : actor ? actor.name + ' ' + n.text + ' "' + t.title + '"' : '"' + t.title + '" ' + n.text,
        context: t ? S.boards[t.boardId].name + ' · ' + (S.lists[t.listId] || {}).name : 'Taskeni',
        when: T.relTime(n.at, this.nowMs()),
        onOpen: () => { n.read = true; this.touch(); if (t) this.openTask(t); else this.go('/members'); },
      };
    }),
    empty: items.length === 0,
    noUnread: !items.some((n) => !n.read),
    onMarkAll: () => { items.forEach((n) => { n.read = true; }); this.touch(); this.pushToast({ title: 'All notifications marked read' }); },
  };
}
