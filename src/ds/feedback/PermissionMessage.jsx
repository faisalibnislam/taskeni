import React from 'react';
import { Icon } from '../icon/Icon.jsx';

/** Access-denied notice. Neutral, never alarming — a permission gap is not an error. */
export function PermissionMessage({ title = 'You don’t have access to this board', description, action, requestedFrom, layout = 'card', style = {} }) {
  const inner = (
    <React.Fragment>
      <span style={{
        display: 'flex', alignItems: 'center', justifyContent: 'center', width: 44, height: 44,
        borderRadius: 'var(--radius-2xl)', background: 'var(--surface-muted)', color: 'var(--sage-500)', flex: '0 0 auto',
      }}><Icon name="lock" size={19} strokeWidth={1.25} /></span>
      <div style={{ flex: 1, minWidth: 0, textAlign: layout === 'page' ? 'center' : 'left' }}>
        <div style={{ font: 'var(--type-h4)', color: 'var(--text-primary)', textWrap: 'pretty' }}>{title}</div>
        {description ? <p style={{ marginTop: 4, font: 'var(--type-body-sm)', color: 'var(--text-secondary)', textWrap: 'pretty' }}>{description}</p> : null}
        {requestedFrom ? (
          <p style={{ marginTop: 8, font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>Workspace owner: {requestedFrom}</p>
        ) : null}
        {action ? <div style={{ marginTop: 16, display: 'flex', gap: 8, justifyContent: layout === 'page' ? 'center' : 'flex-start' }}>{action}</div> : null}
      </div>
    </React.Fragment>
  );
  return (
    <div style={{
      display: 'flex', gap: 16,
      ...(layout === 'page'
        ? { flexDirection: 'column', alignItems: 'center', padding: '52px 24px' }
        : { alignItems: 'flex-start', padding: 20, background: 'var(--surface-default)', border: '1px solid var(--border-subtle)', borderRadius: 'var(--radius-2xl)', boxShadow: 'var(--shadow-xs)' }),
      ...style,
    }}>{inner}</div>
  );
}
