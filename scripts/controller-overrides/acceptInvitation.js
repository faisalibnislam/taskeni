acceptInvitation(invId) {
  this.props.api.acceptInvitation({ invitationId: invId }).then(({ wsId }) => {
    this.S.currentWorkspaceId = wsId;
    if (this.props.onWorkspace) this.props.onWorkspace(wsId);
    this.go('/home');
    const ws = this.S.workspaces[wsId];
    this.pushToast({ tone: 'success', title: 'You joined ' + (ws ? ws.name : 'the workspace') });
  }).catch((err) => this.pushToast({ tone: 'error', title: "Couldn't join", description: errorText(err) }));
}
