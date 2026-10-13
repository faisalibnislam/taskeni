openTfaDisable() {
  this.setUI({ tfaCode: '' });
  const build = () => ({
    kind: 'tfa-off', tone: 'danger', title: 'Turn off two-step verification?', width: 440,
    description: 'Signing in will only need your password. Enter a current code to confirm.',
    fields: [{ type: 'text', autoComplete: 'one-time-code', label: 'Code from the app', value: this.state.ui.tfaCode || '', placeholder: '123 456', hint: '', onChange: (e) => { this.setUI({ tfaCode: e.target.value }); setTimeout(() => this.openDialog(build()), 0); } }],
    confirmLabel: 'Turn off',
    onConfirm: () => {
      this.props.api.disableTotp({ code: this.state.ui.tfaCode || '' }).then(() => {
        this._tfaBuild = null; this.closeDialog();
        this.pushToast({ title: 'Two-step verification is off' });
      }).catch((err) => this.pushToast({ tone: 'error', title: "That code didn't work", description: errorText(err) }));
    },
  });
  this._tfaBuild = build;
  this.openDialog(build());
}
