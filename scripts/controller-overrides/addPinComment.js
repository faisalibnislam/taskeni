/* A feedback pin on an image: a comment with its position on the attachment. */
addPinComment(taskId, pin, body) {
  const t = this.S.tasks[taskId]; if (!t) return;
  const meId = this.S.session.userId;
  t.comments = (t.comments || []).concat([{ id: this.T.uid('c'), authorId: meId, body, createdAt: Date.now(), editedAt: null, reactions: {}, pin }]);
  if ((t.followers || []).indexOf(meId) < 0) t.followers = (t.followers || []).concat([meId]);
  const mentioned = this.mentionsIn(body);
  mentioned.forEach((u) => { if (u.id !== meId) this.notify(u.id, 'mention', t, 'mentioned you on'); });
  (t.followers || []).forEach((id) => { if (id !== meId && !mentioned.some((m) => m.id === id)) this.notify(id, 'comment', t, 'left feedback on'); });
  t.updatedAt = Date.now();
  this.touch();
  this.pushToast({ tone: 'success', title: 'Pin ' + pin.n + ' posted' });
}
