addInvite(o) {
  const T = this.T; const S = this.S;
  const inv = Object.assign({ id: T.uid('inv'), status: 'pending', invitedBy: S.session.userId, sentAt: Date.now(), expiresAt: Date.now() + 7 * 86400e3 }, o);
  S.invitations.push(inv);
  return inv;
}
