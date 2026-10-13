switchWorkspace(id) {
  if (!this.S.workspaces[id]) return;
  this.S.currentWorkspaceId = id;
  this.touch();
  if (this.props.onWorkspace) this.props.onWorkspace(id);
  this.go('/home');
  this.pushToast({ title: 'Now in ' + this.S.workspaces[id].name });
}
