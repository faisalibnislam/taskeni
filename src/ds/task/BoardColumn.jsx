import React from 'react';
import { Icon } from '../icon/Icon.jsx';
import { IconButton } from '../buttons/IconButton.jsx';

/** A board column: sunken well, dot + name + count header, scrollable card list, add row. */
export function BoardColumn({ title, count, accent = 'var(--sage-400)', children, onAdd, limit, isOver = false, collapsed = false, style = {} }) {
  const [hover, setHover] = React.useState(false);
  if (collapsed) {
    return (
      <div style={{
        width: 44, flex: '0 0 auto', padding: '16px 0', display: 'flex', flexDirection: 'column',
        alignItems: 'center', gap: 12, background: 'var(--surface-sunken)', borderRadius: 'var(--radius-2xl)', ...style,
      }}>
        <span style={{ width: 7, height: 7, borderRadius: '50%', background: accent }} />
        <span style={{ writingMode: 'vertical-rl', font: 'var(--type-label)', color: 'var(--text-secondary)' }}>{title}</span>
        <span style={{ font: 'var(--type-label-sm)', color: 'var(--text-tertiary)' }}>{count}</span>
      </div>
    );
  }
  return (
    <section
      onMouseEnter={() => setHover(true)}
      onMouseLeave={() => setHover(false)}
      style={{
        display: 'flex', flexDirection: 'column', width: 'var(--board-column-width)', flex: '0 0 auto',
        maxHeight: '100%', padding: 12, borderRadius: 'var(--radius-2xl)',
        background: isOver ? 'var(--sage-150)' : 'var(--surface-sunken)',
        border: '1px solid ' + (isOver ? 'var(--border-accent)' : 'transparent'),
        transition: 'var(--transition-control)', ...style,
      }}
    >
      <header style={{ display: 'flex', alignItems: 'center', gap: 8, padding: '4px 8px 12px' }}>
        <span style={{ width: 7, height: 7, borderRadius: '50%', background: accent, flex: '0 0 auto' }} />
        <h3 style={{ font: 'var(--weight-medium) var(--text-sm)/1 var(--font-core)', color: 'var(--text-primary)' }}>{title}</h3>
        <span style={{ font: 'var(--type-label-sm)', color: 'var(--text-tertiary)' }}>
          {count}{limit ? ' / ' + limit : ''}
        </span>
        <div style={{ flex: 1 }} />
        <div data-tk-reveal="" style={{ display: 'flex', gap: 2, opacity: hover ? 1 : 0, transition: 'opacity var(--duration-fast) var(--ease-standard)' }}>
          <IconButton icon="plus" label={'Add task to ' + title} size="sm" onClick={onAdd} />
          <IconButton icon="ellipsis" label="Column options" size="sm" />
        </div>
      </header>
      <div style={{ display: 'flex', flexDirection: 'column', gap: 'var(--gap-board-card)', overflowY: 'auto', padding: '1px 1px 2px' }}>
        {children}
      </div>
      <button
        type="button"
        onClick={onAdd}
        style={{
          display: 'flex', alignItems: 'center', gap: 8, width: '100%', marginTop: 8, padding: '8px 8px',
          border: 'none', borderRadius: 'var(--radius-lg)', background: 'transparent',
          color: 'var(--text-tertiary)', font: 'var(--type-body-sm)', cursor: 'pointer',
          transition: 'var(--transition-control)',
        }}
        onMouseEnter={(e) => { e.currentTarget.style.background = 'var(--surface-default)'; e.currentTarget.style.color = 'var(--text-primary)'; }}
        onMouseLeave={(e) => { e.currentTarget.style.background = 'transparent'; e.currentTarget.style.color = 'var(--text-tertiary)'; }}
      >
        <Icon name="plus" size={15} /> Add task
      </button>
    </section>
  );
}
