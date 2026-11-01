import React from 'react';
import { Icon } from '../icon/Icon.jsx';
import { IconButton } from '../buttons/IconButton.jsx';

const toastTones = {
  default: { icon: 'info', color: 'var(--text-secondary)' },
  success: { icon: 'circle-check', color: 'var(--state-success)' },
  error: { icon: 'circle-alert', color: 'var(--state-danger)' },
  warning: { icon: 'triangle-alert', color: 'var(--state-warning)' },
};

/** Single toast. White sheet, hairline border, soft shadow — never a colored fill. */
export function Toast({ title, description, tone = 'default', action, onDismiss, style = {} }) {
  const t = toastTones[tone] || toastTones.default;
  return (
    <div role="status" className="tk-anim-toast" style={{
      display: 'flex', alignItems: 'flex-start', gap: 12, width: 340, padding: '12px 12px 12px 16px',
      background: 'var(--surface-default)', border: '1px solid var(--border-subtle)',
      borderRadius: 'var(--radius-xl)', boxShadow: 'var(--shadow-popover)', ...style,
    }}>
      <Icon name={t.icon} size={17} color={t.color} style={{ marginTop: 1 }} />
      <div style={{ flex: 1, minWidth: 0 }}>
        <div style={{ font: 'var(--weight-medium) var(--text-sm)/1.4 var(--font-core)', color: 'var(--text-primary)' }}>{title}</div>
        {description ? <div style={{ marginTop: 2, font: 'var(--type-meta)', color: 'var(--text-secondary)', textWrap: 'pretty' }}>{description}</div> : null}
        {action ? <div style={{ marginTop: 8 }}>{action}</div> : null}
      </div>
      {onDismiss ? <IconButton icon="x" label="Dismiss" variant="subtle" size="sm" onClick={onDismiss} /> : null}
    </div>
  );
}

/** Stacked toast region. Bottom-right on desktop; `inline` for showcases. */
export function ToastStack({ children, inline = false, style = {} }) {
  return (
    <div style={{
      display: 'flex', flexDirection: 'column', gap: 12, alignItems: 'flex-end',
      ...(inline ? {} : { position: 'fixed', right: 24, bottom: 24, zIndex: 'var(--z-toast)' }),
      ...style,
    }}>{children}</div>
  );
}
