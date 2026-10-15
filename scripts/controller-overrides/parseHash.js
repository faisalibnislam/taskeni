/* Routes are real paths: /home, /boards, /b/:boardId/t/:taskId?view=list, /settings/:tab, … */
parseHash() {
  const path = (location.pathname || '').replace(/^\/+/, '');
  const q = new URLSearchParams(location.search || '');
  const p = path.split('/').filter(Boolean);
  if (!p.length) return { name: 'home' };
  if (p[0] === 'b') return { name: 'board', boardId: p[1], taskId: p[2] === 't' ? p[3] : null, view: q.get('view') || 'board' };
  if (p[0] === 'settings') return { name: 'settings', tab: p[1] || 'account' };
  return ['home', 'boards', 'my', 'inbox', 'search', 'members', 'activity', 'reports'].indexOf(p[0]) >= 0 ? { name: p[0] } : { name: 'home' };
}
