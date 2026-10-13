import React from 'react';
import { SegmentedControl } from '../forms/SegmentedControl.jsx';

const defaultViews = [
  { value: 'board', label: 'Board', icon: 'columns-3' },
  { value: 'list', label: 'List', icon: 'list' },
  { value: 'calendar', label: 'Calendar', icon: 'calendar-days' },
  { value: 'table', label: 'Table', icon: 'table-2' },
];

/** Board / List / Calendar / Table switcher — a preset SegmentedControl. */
export function ViewSwitcher({ views = defaultViews, value, defaultValue = 'board', iconOnly = false, size = 'md', onChange, style = {} }) {
  const options = views.map((v) => (iconOnly ? { value: v.value, label: '', icon: v.icon } : v));
  return <SegmentedControl options={options} value={value} defaultValue={defaultValue} size={size} onChange={onChange} style={style} />;
}
