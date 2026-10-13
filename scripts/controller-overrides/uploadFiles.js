uploadFiles(t, files) {
  const T = this.T;
  Array.from(files).forEach((f) => {
    const id = T.uid('f');
    const a = { id, name: f.name, mime: f.type, size: f.size, uploaderId: this.S.session.userId, uploadedAt: Date.now(), progress: 5, storage: null, error: null, url: URL.createObjectURL(f) };
    t.attachments = (t.attachments || []).concat([a]);
    this._uploads[id] = { taskId: t.id, att: a, file: f };
    this.setState((s) => ({ rev: s.rev + 1 }));
    this.readInto(t, a, f);
  });
}
