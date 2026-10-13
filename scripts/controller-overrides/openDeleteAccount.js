openDeleteAccount() {
  const S = this.S; const me = this.me;
  const blocking = Object.values(S.workspaces).filter((w) => !w.invitedOnly && w.ownerId === me.id && w.memberIds.length > 1);
  if (blocking.length) {
    this.openDialog({ kind: 'confirm', title: 'Transfer ownership first', description: 'You own ' + blocking.map((w) => w.name).join(', ') + '. Make someone else the owner in Settings → This workspace, then delete your account.', confirmLabel: 'Open workspace settings', onConfirm: () => { this.closeDialog(); this.go('/settings/workspace'); } });
    return;
  }
  this.setUI({ delConfirm: '' });
  const build = () => ({
    kind: 'delacct', tone: 'danger', title: 'Delete your account?', width: 460,
    description: 'This cannot be undone. Workspaces where you are the only member are deleted with it. Type your email address to confirm.',
    fields: [{ type: 'text', label: 'Email address', placeholder: me.email, value: this.state.ui.delConfirm || '', onChange: (e) => { this.setUI({ delConfirm: e.target.value }); setTimeout(() => this.openDialog(build()), 0); } }],
    confirmLabel: 'Delete account',
    onConfirm: () => {
      if ((this.state.ui.delConfirm || '').trim().toLowerCase() !== (me.email || '').toLowerCase()) { this.pushToast({ tone: 'error', title: "That email doesn't match your account" }); return; }
      this.props.api.deleteAccount({ confirmEmail: this.state.ui.delConfirm || '' })
        .then(() => this.props.api.signOut())
        .then(() => { location.href = '/signin'; })
        .catch((err) => this.pushToast({ tone: 'error', title: "Couldn't delete your account", description: errorText(err) }));
    },
  });
  this.openDialog(build());
}
