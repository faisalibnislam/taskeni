copyLink(t) {
  const url = location.origin + '/b/' + t.boardId + '/t/' + t.id;
  if (navigator.clipboard) navigator.clipboard.writeText(url).catch(() => {});
  this.pushToast({ title: 'Link copied', description: 'Anyone opening it still needs access to this board.' });
}
