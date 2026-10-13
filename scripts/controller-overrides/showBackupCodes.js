/* `codes` comes straight from turning 2FA on; otherwise a fresh set is minted (old ones stop working). */
showBackupCodes(codes, first) {
  const show = (list) => {
    const me = this.me;
    const text = 'Taskeni backup codes for ' + (me ? me.email : '') + '\n\n' + list.join('\n') + '\n\nEach code works once.';
    this.openDialog({
      kind: 'backup', title: first ? 'Two-step verification is on' : 'New backup codes', width: 460,
      description: 'Save these backup codes somewhere safe. Each one works once if you lose access to your authenticator app. You won\'t see them again.' + (first ? '' : ' Your old codes no longer work.'),
      fields: [{ type: 'note', label: list.join('   ') }],
      confirmLabel: 'Download codes',
      onConfirm: () => { const u = URL.createObjectURL(new Blob([text], { type: 'text/plain' })); const l = document.createElement('a'); l.href = u; l.download = 'taskeni-backup-codes.txt'; l.click(); setTimeout(() => URL.revokeObjectURL(u), 1000); this.closeDialog(); },
    });
  };
  if (Array.isArray(codes)) { show(codes); return; }
  this.props.api.regenerateBackupCodes().then((r) => show(r.codes))
    .catch((err) => this.pushToast({ tone: 'error', title: "Couldn't make new codes", description: errorText(err) }));
}
