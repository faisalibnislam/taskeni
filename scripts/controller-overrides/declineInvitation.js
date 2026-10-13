declineInvitation(i) {
  this.props.api.declineInvitation({ invitationId: i.id })
    .then(() => this.pushToast({ title: 'Invitation declined' }))
    .catch((err) => this.pushToast({ tone: 'error', title: "Couldn't decline", description: errorText(err) }));
}
