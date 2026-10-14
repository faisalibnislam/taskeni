/* One of my preferences (synced with my account). */
setPref(key, value) {
  if (!this.S) return;
  this.S.prefs[key] = value;
  this.touch();
}
