render() {
  const vals = this.renderVals();
  // Feature screens (settings tabs, board calendar, task extras, overlays) read the controller directly.
  vals.ctrl = this;
  if (typeof document !== 'undefined') document.title = this.pageTitle();
  return (
    <>
      <View v={vals} />
      {vals.showApp ? <GlobalLayer app={this} rev={this.state.rev} /> : null}
    </>
  );
}
