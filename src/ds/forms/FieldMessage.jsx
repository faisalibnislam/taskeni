import React from 'react';
import { Icon } from '../icon/Icon.jsx';

export function FieldMessage({ tone = 'hint', children, icon, style = {} }) {
  const tones = {
    hint: { color: 'var(--text-tertiary)', icon: null },
    error: { color: 'var(--text-danger)', icon: 'circle-alert' },
    success: { color: 'var(--text-success)', icon: 'circle-check' },
    warning: { color: 'var(--text-warning)', icon: 'triangle-alert' },
  };
  const t = tones[tone] || tones.hint;
  const glyph = icon === undefined ? t.icon : icon;
  return (
    <div style={{ display: 'flex', alignItems: 'flex-start', gap: 4, marginTop: 8, color: t.color, font: 'var(--type-meta)', ...style }}>
      {glyph ? <Icon name={glyph} size={13} style={{ marginTop: 1 }} /> : null}
      <span>{children}</span>
    </div>
  );
}
