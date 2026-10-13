render() {
  const vals = this.renderVals();
  if (typeof document !== 'undefined') document.title = this.pageTitle();
  return <View v={vals} />;
}
