changePassword() {
  const u = this.state.ui;
  if (!/^(?=.*[a-z])(?=.*\d).{8,}$/i.test(u.pwNew || '')) { this.pushToast({ tone: 'error', title: 'Use 8 or more characters, with a letter and a number' }); return; }
  if (u.pwNew !== u.pwNew2) { this.pushToast({ tone: 'error', title: "The new passwords don't match" }); return; }
  this.props.api.changePassword({ current: u.pwCur || '', next: u.pwNew }).then(() => {
    this.setUI({ pwCur: '', pwNew: '', pwNew2: '' });
    this.closeDialog();
    this.pushToast({ tone: 'success', title: 'Password updated', description: 'Other devices were signed out.' });
  }).catch((err) => this.pushToast({ tone: 'error', title: "Couldn't update your password", description: errorText(err) }));
}
