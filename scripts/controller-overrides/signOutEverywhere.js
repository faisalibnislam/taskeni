signOutEverywhere() {
  this.props.api.signOutOtherSessions().catch(() => {}).finally(() => this.signOut());
}
