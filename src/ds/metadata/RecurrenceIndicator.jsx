import React from 'react';
import { Icon } from '../icon/Icon.jsx';

/** Marks a repeating task. Compact by default; `showLabel` prints the cadence. */
export function RecurrenceIndicator({ cadence = 'Weekly', showLabel = false, tone = 'neutral', size = 'md', style = {} }) {
  const fg = tone === 'accent' ? 'var(--text-accent)' : 'var(--text-tertiary)';
  return (
    <span title={'Repeats ' + cadence.toLowerCase()} style={{
      display: 'inline-flex', alignItems: 'center', gap: 5,
      height: size === 'sm' ? 18 : 22, padding: showLabel ? '0 7px' : 0,
      borderRadius: 'var(--radius-md)',
      background: showLabel ? (tone === 'accent' ? 'var(--melon-50)' : 'var(--surface-muted)') : 'transparent',
      color: fg, font: 'var(--weight-medium) var(--text-xs)/1 var(--font-core)', ...style,
    }}>
      <Icon name="repeat" size={size === 'sm' ? 12 : 13} />
      {showLabel ? cadence : null}
    </span>
  );
}
