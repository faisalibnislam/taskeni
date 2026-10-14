/* "Resend link" on the confirm-your-email banner. */
async resendVerification() {
  try {
    const res = await this.props.api.requestVerification();
    if (res && res.already) { this.pushToast({ tone: 'success', title: 'Your email is already confirmed' }); return; }
    this.setState({ verifySent: true });
    this.pushToast({ tone: 'success', title: 'Confirmation link sent', description: 'Check ' + (this.me ? this.me.email : 'your inbox') + '. The link works for 3 days.' });
  } catch (err) {
    this.pushToast({ tone: 'error', title: "Couldn't send the link", description: errorText(err) });
  }
}
