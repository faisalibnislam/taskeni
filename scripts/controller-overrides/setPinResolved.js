setPinResolved(taskId, commentId, resolved) {
  const t = this.S.tasks[taskId]; if (!t) return;
  const c = (t.comments || []).find((x) => x.id === commentId);
  if (!c || !c.pin) return;
  c.pin = Object.assign({}, c.pin, { resolved: !!resolved });
  this.logAct(t, (resolved ? 'resolved' : 'reopened') + ' pin ' + c.pin.n);
  this.touch();
}
