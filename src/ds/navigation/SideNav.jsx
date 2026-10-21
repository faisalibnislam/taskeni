import React from 'react';
import { Icon } from '../icon/Icon.jsx';
import { BoardIcon } from '../icon/BoardIcon.jsx';

function NavRow({ item, active, collapsed, onSelect }) {
  const [hover, setHover] = React.useState(false);
  const on = active === item.id;
  return (
    <button
      type="button"
      data-ctx={item.ctx}
      onClick={() => onSelect && onSelect(item.id)}
      onMouseEnter={() => setHover(true)}
      onMouseLeave={() => setHover(false)}
      title={collapsed ? item.label : undefined}
      style={{
        display: 'flex', alignItems: 'center', gap: 10, width: '100%',
        height: 'var(--control-height-lg)', padding: collapsed ? 0 : '0 10px',
        justifyContent: collapsed ? 'center' : 'flex-start',
        border: 'none', borderRadius: 'var(--radius-lg)',
        background: on ? 'var(--surface-inverse)' : hover ? 'var(--surface-hover)' : 'transparent',
        color: on ? 'var(--text-inverse)' : hover ? 'var(--text-primary)' : 'var(--text-secondary)',
        font: 'var(--weight-medium) var(--text-sm)/1 var(--font-core)',
        cursor: 'pointer', textAlign: 'left', transition: 'var(--transition-control)',
      }}
    >
      {item.board ? <BoardIcon board={item.board} size="sm" /> : <Icon name={item.icon} size={17} />}
      {collapsed ? null : <span style={{ flex: 1, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{item.label}</span>}
      {!collapsed && item.count != null ? (
        <span style={{
          minWidth: 20, padding: '1px 6px', borderRadius: 'var(--radius-pill)', textAlign: 'center',
          background: on ? 'color-mix(in srgb, var(--text-inverse) 16%, transparent)' : 'var(--surface-muted)',
          color: on ? 'var(--text-inverse)' : 'var(--text-tertiary)',
          font: 'var(--weight-medium) var(--text-2xs)/18px var(--font-core)',
        }}>{item.count}</span>
      ) : null}
    </button>
  );
}

/** Desktop left sidebar: brand row, grouped nav sections, footer slot. An item with `board`
    ({ id, icon, color }) shows that board's colour tile instead of a plain icon. */
export function SideNav({ sections = [], active, onSelect, brand, footer, collapsed = false, style = {} }) {
  return (
    <nav style={{
      display: 'flex', flexDirection: 'column', gap: 4,
      width: collapsed ? 'var(--sidebar-width-collapsed)' : 'var(--sidebar-width)',
      flex: '0 0 auto', height: '100%', padding: collapsed ? '14px 10px' : '14px 12px',
      background: 'var(--surface-default)', borderRight: '1px solid var(--border-subtle)',
      transition: 'width var(--duration-normal) var(--ease-standard)', ...style,
    }}>
      {brand ? <div style={{ padding: collapsed ? '2px 0 14px' : '2px 6px 14px' }}>{brand}</div> : null}
      {sections.map((sec, si) => (
        <div key={sec.title || si} style={{ marginBottom: si === sections.length - 1 ? 0 : 10 }}>
          {/* A hairline between sections (above Boards, Workspace…), edge to edge across the sidebar. */}
          {si > 0 ? <div role="separator" style={{ height: 1, margin: collapsed ? '0 -10px 8px' : '0 -12px 8px', background: 'var(--border-subtle)' }} /> : null}
          {sec.title && !collapsed ? (
            <div style={{
              padding: '8px 10px 5px', font: 'var(--type-eyebrow)',
              letterSpacing: 'var(--tracking-caps)', textTransform: 'uppercase', color: 'var(--text-tertiary)',
            }}>{sec.title}</div>
          ) : null}
          <div style={{ display: 'flex', flexDirection: 'column', gap: 2 }}>
            {sec.items.map((it) => (
              <NavRow key={it.id} item={it} active={active} collapsed={collapsed} onSelect={onSelect} />
            ))}
          </div>
        </div>
      ))}
      <div style={{ flex: 1 }} />
      {footer}
    </nav>
  );
}
