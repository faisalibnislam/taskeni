import React from 'react';
import { Icon } from '../icon/Icon.jsx';
import { Avatar } from './Avatar.jsx';
import { AvatarGroup } from './AvatarGroup.jsx';
import { Floating, isInside } from '../overlays/Floating.jsx';

/** Assignee picker: avatar-group trigger opening a searchable member list. */
export function MemberPicker({
  members = [],
  value = [],
  multiple = true,
  placeholder = 'Assign',
  open: controlledOpen,
  onChange,
  style = {},
}) {
  const [open, setOpen] = React.useState(false);
  const [query, setQuery] = React.useState('');
  const [selected, setSelected] = React.useState(value);
  // Follows its owner: clearing the filters (or an edit from someone else) shows here too.
  const outside = value.join('|');
  const [seen, setSeen] = React.useState(outside);
  if (seen !== outside) { setSeen(outside); setSelected(outside ? outside.split('|') : []); }
  const isOpen = controlledOpen !== undefined ? controlledOpen : open;
  const ref = React.useRef(null);
  const trigger = React.useRef(null);
  const panel = React.useRef(null);

  const commit = (next) => { setSelected(next); if (onChange) onChange(next); };
  const toggle = (id) => {
    if (!multiple) { commit([id]); setOpen(false); return; }
    commit(selected.includes(id) ? selected.filter((x) => x !== id) : selected.concat([id]));
  };

  React.useEffect(() => {
    if (!isOpen || controlledOpen !== undefined) return;
    const away = (e) => { if (!isInside(e, ref, panel)) setOpen(false); };
    document.addEventListener('mousedown', away);
    return () => document.removeEventListener('mousedown', away);
  }, [isOpen, controlledOpen]);

  const chosen = members.filter((m) => selected.includes(m.id));
  const list = members.filter((m) => m.name.toLowerCase().includes(query.toLowerCase()));

  return (
    <div ref={ref} style={{ position: 'relative', display: 'inline-flex', ...style }}>
      <button
        ref={trigger}
        type="button"
        aria-haspopup="dialog"
        aria-expanded={isOpen}
        className="tk-picker-btn"
        onClick={() => setOpen(!isOpen)}
        style={{
          display: 'inline-flex', alignItems: 'center', gap: 8, height: 'var(--control-height-md)',
          padding: chosen.length ? '0 10px 0 4px' : '0 10px', borderRadius: 'var(--radius-pill)',
          background: 'var(--surface-default)', border: '1px dashed ' + (chosen.length ? 'transparent' : 'var(--border-default)'),
          boxShadow: chosen.length ? 'var(--shadow-xs)' : 'none',
          font: 'var(--type-label)', color: 'var(--text-secondary)', cursor: 'pointer',
          transition: 'var(--transition-control)',
        }}
      >
        {chosen.length ? (
          <>
            <AvatarGroup members={chosen} size="sm" max={3} />
            <span>{chosen.length === 1 ? chosen[0].name.split(' ')[0] : chosen.length + ' assignees'}</span>
          </>
        ) : (
          <>
            <Icon name="user" size={14} color="var(--text-tertiary)" />
            {placeholder}
          </>
        )}
      </button>
      <Floating ref={panel} anchorRef={trigger} open={isOpen} onClose={() => setOpen(false)} width={244} style={{
          background: 'var(--surface-default)', border: '1px solid var(--border-subtle)',
          borderRadius: 'var(--radius-3xl)', boxShadow: 'var(--shadow-popover)', overflow: 'hidden',
        }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 8, padding: '0 12px', height: 'var(--control-height-lg)', borderBottom: '1px solid var(--border-subtle)' }}>
            <Icon name="search" size={14} color="var(--text-tertiary)" />
            <input
              autoFocus
              value={query}
              placeholder="Find a teammate"
              onChange={(e) => setQuery(e.target.value)}
              style={{ flex: 1, border: 'none', outline: 'none', background: 'transparent', font: 'var(--type-body-sm)', color: 'var(--text-primary)' }}
            />
          </div>
          <div data-cut-lines="" style={{ maxHeight: 208, overflowY: 'auto', padding: 4 }}>
            {list.map((m) => (
              <button
                key={m.id}
                type="button"
                className="tk-menu-row"
                aria-pressed={selected.includes(m.id)}
                onClick={() => toggle(m.id)}
                style={{
                  display: 'flex', alignItems: 'center', gap: 8, width: '100%', padding: '8px 8px',
                  border: 'none', background: 'transparent', borderRadius: 'var(--radius-md)',
                  cursor: 'pointer', textAlign: 'left', font: 'var(--type-body-sm)', color: 'var(--text-primary)',
                }}
              >
                <Avatar name={m.name} src={m.src} color={m.color} size="sm" />
                <span style={{ flex: 1, overflow: 'hidden', whiteSpace: 'nowrap', textOverflow: 'ellipsis' }}>
                  {m.name}
                  {m.role ? <span style={{ display: 'block', font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{m.role}</span> : null}
                </span>
                {selected.includes(m.id) ? <Icon name="check" size={15} color="var(--accent-primary)" strokeWidth={2} /> : null}
              </button>
            ))}
            {list.length === 0 ? <div style={{ padding: '20px 12px', textAlign: 'center', font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>No teammates found</div> : null}
          </div>
      </Floating>
    </div>
  );
}
