import React from 'react';
import { Icon } from '../icon/Icon.jsx';

const errorTones = {
  error: { icon: 'triangle-alert', color: 'var(--state-danger)', tint: 'var(--surface-danger-subtle)', text: 'var(--text-danger)' },
  warning: { icon: 'circle-alert', color: 'var(--state-warning)', tint: 'var(--surface-warning-subtle)', text: 'var(--text-warning)' },
  info: { icon: 'info', color: 'var(--state-info)', tint: 'var(--surface-info-subtle)', text: 'var(--text-info)' },
};

/** Inline error banner for a failed load or save. `layout="page"` centers it as a full state. */
export function ErrorState({ tone = 'error', title, description, action, layout = 'banner', style = {} }) {
  const t = errorTones[tone] || errorTones.error;
  if (layout === 'page') {
    return (
      <div style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 4, padding: '48px 24px', textAlign: 'center', ...style }}>
        <span style={{
          display: 'flex', alignItems: 'center', justifyContent: 'center', width: 52, height: 52, marginBottom: 12,
          borderRadius: 'var(--radius-2xl)', background: t.tint, color: t.color,
        }}><Icon name={t.icon} size={24} strokeWidth={1.25} /></span>
        <h3 style={{ font: 'var(--type-h4)', color: 'var(--text-primary)' }}>{title}</h3>
        {description ? <p style={{ maxWidth: 340, font: 'var(--type-body-sm)', color: 'var(--text-secondary)', textWrap: 'pretty' }}>{description}</p> : null}
        {action ? <div style={{ marginTop: 14 }}>{action}</div> : null}
      </div>
    );
  }
  return (
    <div role="alert" style={{
      display: 'flex', alignItems: 'flex-start', gap: 10, padding: '11px 13px',
      background: t.tint, border: '1px solid ' + t.color + '33',
      borderRadius: 'var(--radius-lg)', ...style,
    }}>
      <Icon name={t.icon} size={16} color={t.color} style={{ marginTop: 1 }} />
      <div style={{ flex: 1, minWidth: 0 }}>
        <div style={{ font: 'var(--weight-medium) var(--text-sm)/1.4 var(--font-core)', color: t.text }}>{title}</div>
        {description ? <div style={{ marginTop: 2, font: 'var(--type-meta)', color: 'var(--text-secondary)', textWrap: 'pretty' }}>{description}</div> : null}
      </div>
      {action}
    </div>
  );
}
