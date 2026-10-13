/* The token is minted on the server; a brand-new invitation gets its link a moment after it's created. */
inviteLink(i) { return i.token ? location.origin + '/invite/' + i.token : ''; }
