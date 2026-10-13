signOut() {
  this.props.api.signOut().finally(() => { location.href = '/signin'; });
}
