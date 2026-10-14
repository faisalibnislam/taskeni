/* When I last looked at a task (for "Catch me up"); the newest 200 are kept with my preferences. */
markSeen(taskId) {
  if (!this.S || !this.S.tasks[taskId]) return;
  const seen = Object.assign({}, this.S.prefs.seen || {});
  seen[taskId] = Date.now();
  const keys = Object.keys(seen).sort((a, b) => seen[b] - seen[a]).slice(0, 200);
  this.S.prefs.seen = Object.fromEntries(keys.map((k) => [k, seen[k]]));
  this.touch();
}
