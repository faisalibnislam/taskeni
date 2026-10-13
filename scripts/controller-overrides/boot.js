/* First snapshot from Convex: build the store and open the app where the person left off. */
boot() {
  const s = this.S;
  const memberOf = Object.values(s.workspaces).filter((w) => !w.invitedOnly && w.memberIds.indexOf(s.session.userId) >= 0);
  // Still on step 1 but already in a workspace: they joined by invitation, so there's nothing to set up.
  if (s.session.onboarding && (s.session.onboarding.step || 1) === 1 && memberOf.length) {
    delete s.session.onboarding;
    if (!s.currentWorkspaceId) s.currentWorkspaceId = memberOf[0].id;
    this.touch();
  }
  if (s.session.onboarding) {
    const u = s.users[s.session.userId] || {};
    this.setUI({ obName: u.name || '', obTitle: u.title || '', obWs: (u.name || 'My').split(' ')[0] + "'s team", obInvites: '', obTpl: 'blank', obBoard: 'Blank board', obBoardEdited: false, obError: '' });
  }
  // Someone with no current workspace (they left it, or it was deleted) lands in their first one.
  if (!s.session.onboarding && (!s.currentWorkspaceId || !s.workspaces[s.currentWorkspaceId] || s.workspaces[s.currentWorkspaceId].invitedOnly)) {
    if (memberOf.length) { s.currentWorkspaceId = memberOf[0].id; this.touch(); }
  }
  const path = location.pathname.replace(/^\/+/, '');
  if (!path && s.prefs && s.prefs.startPage && s.prefs.startPage !== 'home') history.replaceState(null, '', '/' + s.prefs.startPage);
  this.setState({ ready: true, rev: 1, route: this.parseHash() });
}
