import React from 'react';
import { Icon } from '../icon/Icon.jsx';

/** No-content state. Thin outline glyph, light heading, one primary action. */
export function EmptyState({ icon = 'inbox', title, description, action, secondaryAction, size = 'md', style = {} }) {
  const big = size === 'lg';
  return (
    <div style={{
      display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center',
      gap: 4, padding: big ? '56px 24px' : '36px 20px', textAlign: 'center', ...style,
    }}>
      <span style={{
        display: 'flex', alignItems: 'center', justifyContent: 'center',
        width: big ? 60 : 48, height: big ? 60 : 48, marginBottom: 12,
        borderRadius: 'var(--radius-2xl)', background: 'var(--surface-muted)', color: 'var(--sage-500)',
      }}>
        <Icon name={icon} size={big ? 26 : 22} strokeWidth={1.25} />
      </span>
      <h3 style={{
        font: big ? 'var(--type-h3)' : 'var(--type-h4)', color: 'var(--text-primary)',
        letterSpacing: 'var(--tracking-tight)',
      }}>{title}</h3>
      {description ? (
        <p style={{ maxWidth: 320, font: 'var(--type-body-sm)', color: 'var(--text-secondary)', textWrap: 'pretty' }}>{description}</p>
      ) : null}
      {action || secondaryAction ? (
        <div style={{ display: 'flex', gap: 8, marginTop: 16 }}>{action}{secondaryAction}</div>
      ) : null}
    </div>
  );
}
