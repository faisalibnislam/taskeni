openTfaSetup() {
  const me = this.me;
  this.setUI({ tfaCode: '' });
  this.props.api.startTotpSetup().then(({ secret, otpauthUrl }) => {
    this.setUI({ tfaSetupSecret: secret });
    let qrSrc = null;
    this.qrFor(otpauthUrl).then((qr) => { qrSrc = qr; if (qr && this.state.dialog && this.state.dialog.kind === 'tfa-setup') this.openDialog(build()); });
    const build = () => ({
      kind: 'tfa-setup', title: 'Set up two-step verification', width: 480,
      description: 'Scan the code with your authenticator app, or add an account, choose to enter a setup key, and paste the key below. Use ' + me.email + ' as the account name and pick time-based.',
      fields: [
        ...(qrSrc ? [{ type: 'qr', src: qrSrc, label: 'QR code for your authenticator app' }] : []),
        { type: 'text', label: 'Setup key', value: secret.match(/.{1,4}/g).join(' '), hint: 'Time-based · 6 digits · 30 seconds', onChange: () => {} },
        { type: 'text', autoComplete: 'one-time-code', label: 'Code from the app', value: this.state.ui.tfaCode || '', placeholder: '123 456', hint: 'Enter the 6-digit code.', onChange: (e) => { this.setUI({ tfaCode: e.target.value }); setTimeout(() => this.openDialog(build()), 0); } },
      ],
      confirmLabel: 'Turn on',
      onConfirm: () => {
        this.props.api.confirmTotpSetup({ code: this.state.ui.tfaCode || '' }).then(({ codes }) => {
          this._tfaBuild = null; this.setUI({ tfaSetupSecret: null, tfaCode: '' });
          this.showBackupCodes(codes, true);
        }).catch((err) => this.pushToast({ tone: 'error', title: "That code didn't work", description: errorText(err) }));
      },
      onCancel: () => { this._tfaBuild = null; this.setUI({ tfaSetupSecret: null }); this.closeDialog(); },
    });
    this._tfaBuild = build;
    this.openDialog(build());
  }).catch((err) => this.pushToast({ tone: 'error', title: "Couldn't start the setup", description: errorText(err) }));
}
