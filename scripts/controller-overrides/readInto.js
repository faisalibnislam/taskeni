/* Upload one file to Convex storage with progress, then attach it to the task. */
readInto(t, a, f) {
  const MAX = 50 * 1024 * 1024;
  a.error = null; a.progress = 5;
  if (f.size > MAX) { a.progress = null; a.error = 'Files can be up to 50 MB.'; this.setState((s) => ({ rev: s.rev + 1 })); return; }
  const bump = () => this.setState((s) => ({ rev: s.rev + 1 }));
  const fail = (msg) => { a.progress = null; a.error = msg; bump(); };
  this.props.api.generateUploadUrl().then((url) => {
    const xhr = new XMLHttpRequest();
    xhr.open('POST', url);
    xhr.setRequestHeader('Content-Type', f.type || 'application/octet-stream');
    xhr.upload.onprogress = (ev) => { if (ev.lengthComputable) { a.progress = Math.max(5, Math.round((ev.loaded / ev.total) * 92)); bump(); } };
    xhr.onerror = () => fail("Couldn't upload this file. Check your connection and retry.");
    xhr.onload = () => {
      let storageId = null;
      try { storageId = JSON.parse(xhr.responseText).storageId; } catch (e) { storageId = null; }
      if (xhr.status >= 300 || !storageId) { fail("Couldn't upload this file."); return; }
      a.storageId = storageId; a.progress = 100; bump();
      setTimeout(() => {
        a.progress = null;
        delete this._uploads[a.id];
        const live = this.S.tasks[t.id] || t;
        if (!(live.attachments || []).some((x) => x.id === a.id)) live.attachments = (live.attachments || []).concat([a]);
        this.logAct(live, 'attached ' + a.name);
        this.touch();
        this.pushToast({ tone: 'success', title: 'Uploaded ' + a.name });
      }, 260);
    };
    xhr.send(f);
  }).catch((err) => fail(errorText(err)));
}
