downloadAttachment(a) {
  const src = this.attSrc(a);
  if (!src) { this.pushToast({ tone: 'error', title: "This file isn't available", description: 'The upload may not have finished.' }); return; }
  // Storage URLs are cross-origin, so fetch the bytes to keep the original file name.
  fetch(src).then((r) => r.blob()).then((blob) => {
    const url = URL.createObjectURL(blob);
    const link = document.createElement('a');
    link.href = url; link.download = a.name;
    document.body.appendChild(link); link.click(); link.remove();
    setTimeout(() => URL.revokeObjectURL(url), 2000);
  }).catch(() => window.open(src, '_blank', 'noopener'));
}
