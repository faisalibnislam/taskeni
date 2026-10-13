removeAttachment(t, a) {
  t.attachments = (t.attachments || []).filter((x) => x.id !== a.id);
  if (t.coverAttachmentId === a.id) t.coverAttachmentId = null;
  delete this._uploads[a.id];
  this.logAct(t, 'removed ' + a.name);
  this.touch();
  this.pushToast({ title: 'Attachment removed', description: a.name });
}
