componentDidMount() {
  this.T = Store;
  this._pendingOps = [];
  this._uploads = {};
  this._pop = () => this.setState((s) => ({
    route: this.parseHash(),
    dialog: null,
    searchOpen: false,
    ui: Object.assign({}, s.ui, { openTaskId: null, previewTask: null, previewId: null, previewText: null, recOpen: false, editingTitle: false, taskTab: 'overview', editingComment: null, editingItem: null, editingCl: null, calExpanded: null, dueY: null, dueM: null, stY: null, stM: null }),
  }));
  this._resize = () => this.setState({ w: window.innerWidth });
  this._key = (e) => this.hotkeys(e);
  this._onMove = (e) => this.dragMove(e);
  this._onUp = () => { const started = this._press && this._press.started; this.dragEnd(); if (started) { this._justDragged = true; setTimeout(() => { this._justDragged = false; }, 60); } };
  this._onCancel = () => this.cancelPress();
  this._onFrame = () => this.dragFrame();
  window.addEventListener('popstate', this._pop);
  window.addEventListener('resize', this._resize);
  window.addEventListener('keydown', this._key);
  // Keep "today" honest across midnight, and tick running timers.
  this._minute = setInterval(() => {
    if (!this.S) return;
    const today = this.T.todayISO();
    if (this.S.demoDate !== today) { this.S.demoDate = today; this.forceUpdate(); return; }
    if (Object.values(this.S.tasks).some((x) => x.timer)) this.forceUpdate();
  }, 30000);
  this.setState({ w: window.innerWidth });
  this.ingest();
}
