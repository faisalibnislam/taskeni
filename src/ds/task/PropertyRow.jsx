import React from 'react';
import { Icon } from '../icon/Icon.jsx';

/** One label/value row in a task detail pane. Value slot holds any control. */
export function PropertyRow({ icon, label, children, onClick, interactive = true, style = {}, ...rest }) {
  const [hover, setHover] = React.useState(false);
  return (
    <div {...rest} style={{ display: 'flex', alignItems: 'flex-start', gap: 12, minHeight: 34, ...style }}>
      <div style={{
        display: 'flex', alignItems: 'center', gap: 7, width: 116, flex: '0 0 auto', paddingTop: 7,
        color: 'var(--text-tertiary)', font: 'var(--type-label)',
      }}>
        {icon ? <Icon name={icon} size={14} /> : null}
        {label}
      </div>
      <div
        onClick={onClick}
        onMouseEnter={() => setHover(true)}
        onMouseLeave={() => setHover(false)}
        style={{
          flex: 1, minWidth: 0, display: 'flex', flexWrap: 'wrap', alignItems: 'center', gap: 6,
          minHeight: 32, padding: '4px 8px', margin: '1px -8px 0',
          borderRadius: 'var(--radius-md)',
          background: interactive && hover ? 'var(--surface-hover)' : 'transparent',
          cursor: interactive ? 'pointer' : 'default',
          font: 'var(--type-body-sm)', color: 'var(--text-primary)',
          transition: 'var(--transition-control)',
        }}
      >
        {children}
      </div>
    </div>
  );
}
