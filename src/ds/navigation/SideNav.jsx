import React from 'react';
import { Icon } from '../icon/Icon.jsx';
import { BoardIcon } from '../icon/BoardIcon.jsx';

/*
 * Desktop left sidebar: brand row, grouped nav sections, footer slot.
 *
 * Sections sit in one of three regions: `region: 'top'` stays put under the brand, `'scroll'`
 * (the default) scrolls, `'bottom'` stays pinned under the scrolling part. A section can be
 * `collapsible` (chevron on its header; `collapsed` + `onToggle`), carry header `actions` (shown
 * while the section is hovered or focused), a `hint` for when it has no items, and a `ctx`
 * (right-click menu key) for its header.
 *
 * Items: { id, label, icon | board ({ id, icon, color }: the board's colour tile), count, alert (count in
 * white on red, for unread), ctx,
 * star ({ on, onToggle, label }: a star shown on hover), dragId + draggable }.
 *
 * Drag and drop (pointer, not in the collapsed rail): an item with `draggable` can be dropped in
 * any section with `accepts`; the drop reports onMoveItem({ id: dragId, from, to, before }) where
 * `before` is the dragId it lands above (null = at the end). Sections with `sortable` can be
 * dragged by their header among the other sortable sections: onMoveSection({ id, before }).
 * A thin line marks where the drop lands; Esc cancels.
 */

const ROW_H = 'var(--control-height-lg)';

function StarButton({ star, onRow, show }) {
  const [hover, setHover] = React.useState(false);
  return (
    <button
      type="button"
      aria-label={star.label}
      aria-pressed={!!star.on}
      title={star.label}
      onClick={(e) => { e.stopPropagation(); star.onToggle(); }}
      onMouseEnter={() => setHover(true)}
      onMouseLeave={() => setHover(false)}
      style={{
        position: 'absolute', right: 6, top: '50%', transform: 'translateY(-50%)',
        display: 'inline-flex', alignItems: 'center', justifyContent: 'center', width: 24, height: 24, padding: 0,
        border: 'none', borderRadius: 'var(--radius-md)', cursor: 'pointer',
        background: hover ? (onRow ? 'color-mix(in srgb, var(--text-inverse) 16%, transparent)' : 'var(--surface-active)') : 'transparent',
        color: onRow ? 'var(--text-inverse)' : star.on ? 'var(--text-warning)' : 'var(--text-secondary)',
        opacity: show ? 1 : 0, transition: 'opacity var(--duration-fast, 120ms) var(--ease-standard)',
      }}
    >
      <Icon name="star" size={15} strokeWidth={1.75} fill={star.on ? 'currentColor' : 'none'} />
    </button>
  );
}

function NavRow({ item, sectionId, active, collapsed, onSelect, onPress, dragging }) {
  const [hover, setHover] = React.useState(false);
  const [focus, setFocus] = React.useState(false);
  const on = active === item.id;
  const showStar = !!item.star && !collapsed && !dragging && (hover || focus);
  return (
    <div
      data-nav-item={item.dragId || item.id}
      style={{ position: 'relative', opacity: dragging === (item.dragId || item.id) ? 0.4 : 1 }}
      onMouseEnter={() => setHover(true)}
      onMouseLeave={() => setHover(false)}
      onFocus={() => setFocus(true)}
      onBlur={(e) => { if (!e.currentTarget.contains(e.relatedTarget)) setFocus(false); }}
    >
      <button
        type="button"
        data-ctx={item.ctx}
        data-nav-section={sectionId}
        aria-current={on ? 'page' : undefined}
        onClick={() => onSelect && onSelect(item.id)}
        onPointerDown={item.draggable && onPress ? (e) => onPress(e, { kind: 'item', id: item.dragId || item.id, section: sectionId, item }) : undefined}
        title={collapsed ? item.label : undefined}
        style={{
          display: 'flex', alignItems: 'center', gap: 12, width: '100%',
          height: ROW_H, padding: collapsed ? 0 : '0 10px',
          justifyContent: collapsed ? 'center' : 'flex-start',
          border: 'none', borderRadius: 'var(--radius-lg)',
          background: on ? 'var(--surface-inverse)' : hover && !dragging ? 'var(--surface-hover)' : 'transparent',
          color: on ? 'var(--text-inverse)' : hover && !dragging ? 'var(--text-primary)' : 'var(--text-secondary)',
          font: 'var(--weight-medium) var(--text-sm)/1 var(--font-core)',
          cursor: 'pointer', textAlign: 'left', transition: 'var(--transition-control)',
          touchAction: item.draggable ? 'pan-y' : undefined,
        }}
      >
        {/* Icons and board tiles share one 20px column, so every label starts on the same line. */}
        <span style={{ display: 'inline-flex', alignItems: 'center', justifyContent: 'center', width: 20, flex: '0 0 auto' }}>
          {item.board ? <BoardIcon board={item.board} size="sm" /> : <Icon name={item.icon} size={17} />}
        </span>
        {collapsed ? null : <span style={{ flex: 1, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap', paddingRight: item.star && showStar ? 22 : 0 }}>{item.label}</span>}
        {!collapsed && item.count != null ? (
          <span style={{
            minWidth: 20, padding: '1px 7px', borderRadius: 'var(--radius-md)', textAlign: 'center', fontVariantNumeric: 'tabular-nums',
            // Unread: white on the deep terracotta red in both themes (6.4:1).
            background: item.alert ? '#A23F28' : on ? 'color-mix(in srgb, var(--text-inverse) 16%, transparent)' : 'var(--surface-muted)',
            color: item.alert ? '#FFFFFF' : on ? 'var(--text-inverse)' : 'var(--text-tertiary)',
            font: 'var(--weight-medium) var(--text-2xs)/18px var(--font-core)',
            visibility: showStar ? 'hidden' : 'visible',
          }}>{item.count}</span>
        ) : null}
      </button>
      {item.star && !collapsed ? <StarButton star={item.star} onRow={on} show={showStar} /> : null}
    </div>
  );
}

/** The thin line that marks where a drop lands. */
function DropLine({ inset = 6 }) {
  return (
    <div aria-hidden="true" style={{ position: 'relative', height: 0 }}>
      <div style={{ position: 'absolute', left: inset, right: inset, top: -2, height: 2, borderRadius: 2, background: 'var(--border-focus)' }} />
    </div>
  );
}

function SectionHead({ sec, onPress, dragging }) {
  const head = {
    flex: 1, minWidth: 0, display: 'flex', alignItems: 'center', gap: 4,
    padding: '8px 10px 4px', font: 'var(--type-eyebrow)',
    letterSpacing: 'var(--tracking-caps)', textTransform: 'uppercase', color: 'var(--text-tertiary)',
  };
  const title = <span style={{ minWidth: 0, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{sec.title}</span>;
  return (
    <div data-ctx={sec.ctx} data-nav-head={sec.id} style={{ display: 'flex', alignItems: 'center', gap: 2, minHeight: 28 }}>
      {sec.collapsible ? (
        <button className="tk-quiet"
          type="button"
          aria-expanded={!sec.collapsed}
          aria-label={(sec.collapsed ? 'Expand ' : 'Collapse ') + sec.title}
          onClick={sec.onToggle}
          onPointerDown={sec.sortable && onPress ? (e) => onPress(e, { kind: 'section', id: sec.id, section: sec.id, title: sec.title }) : undefined}
          style={{ ...head, border: 'none', background: 'none', borderRadius: 'var(--radius-md)', cursor: sec.sortable ? (dragging ? 'grabbing' : 'pointer') : 'pointer', textAlign: 'left', touchAction: sec.sortable ? 'pan-y' : undefined }}
        >
          {title}
          <Icon name={sec.collapsed ? 'chevron-right' : 'chevron-down'} size={12} strokeWidth={2} style={{ flex: '0 0 auto' }} />
        </button>
      ) : <div style={head}>{title}</div>}
      {sec.actions && sec.actions.length ? (
        <span data-nav-actions="" data-tk-reveal="" style={{ display: 'inline-flex', alignItems: 'center', gap: 2, flex: '0 0 auto', paddingRight: 2, opacity: sec.showActions ? 1 : 0, transition: 'opacity var(--duration-fast, 120ms) var(--ease-standard)' }}>
          {sec.actions}
        </span>
      ) : null}
    </div>
  );
}

function Section({ sec, first, last, active, collapsed, onSelect, onPress, drag, region }) {
  const [hover, setHover] = React.useState(false);
  const [focus, setFocus] = React.useState(false);
  const target = drag && drag.target;
  const itemTarget = target && drag.kind === 'item' && target.section === sec.id ? target : null;
  const open = collapsed || !sec.collapsed;
  // Dropping a board on Starred from another section adds a shortcut: the whole section lights up.
  const adding = itemTarget && sec.addOnly && drag.section !== sec.id;
  const items = open ? sec.items : [];
  const empty = open && !items.length && sec.hint && !collapsed;
  return (
    <div
      data-nav-section={sec.id}
      data-nav-drop={sec.accepts ? '' : undefined}
      data-nav-sortable={sec.sortable ? '' : undefined}
      data-region={region}
      onMouseEnter={() => setHover(true)}
      onMouseLeave={() => setHover(false)}
      onFocus={() => setFocus(true)}
      onBlur={(e) => { if (!e.currentTarget.contains(e.relatedTarget)) setFocus(false); }}
      style={{ marginBottom: last ? 0 : 10, opacity: drag && drag.kind === 'section' && drag.id === sec.id ? 0.4 : 1 }}
    >
      {drag && drag.kind === 'section' && target && target.before === sec.id ? <DropLine inset={0} /> : null}
      {/* A hairline between sections (above Boards, Workspace…), edge to edge across the sidebar. */}
      {!first ? <div role="separator" style={{ height: 1, margin: collapsed ? '0 -10px 8px' : '0 -12px 8px', background: 'var(--border-subtle)' }} /> : null}
      <div style={{
        borderRadius: 'var(--radius-lg)',
        background: itemTarget ? 'var(--surface-subtle)' : 'transparent',
        boxShadow: adding ? 'inset 0 0 0 1px var(--border-focus)' : 'none',
        transition: 'background var(--duration-fast, 120ms) var(--ease-standard)',
      }}>
        {sec.title && !collapsed ? <SectionHead sec={{ ...sec, showActions: (hover || focus) && !drag }} onPress={onPress} dragging={!!drag} /> : null}
        <div style={{ display: 'flex', flexDirection: 'column', gap: 2 }}>
          {items.map((it) => (
            <React.Fragment key={it.id}>
              {itemTarget && itemTarget.before === (it.dragId || it.id) ? <DropLine /> : null}
              <NavRow item={it} sectionId={sec.id} active={active} collapsed={collapsed} onSelect={onSelect} onPress={collapsed ? null : onPress} dragging={drag && drag.kind === 'item' ? drag.id : null} />
            </React.Fragment>
          ))}
          {empty ? (
            <div style={{ padding: '6px 10px 6px', font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{adding ? sec.dropHint || sec.hint : sec.hint}</div>
          ) : null}
          {itemTarget && itemTarget.before == null && items.length ? <div style={{ height: 2 }}><DropLine /></div> : null}
        </div>
      </div>
    </div>
  );
}

export function SideNav({ sections = [], active, onSelect, brand, footer, collapsed = false, onMoveItem, onMoveSection, style = {} }) {
  const scrollRef = React.useRef(null);
  const press = React.useRef(null);
  const [drag, setDrag] = React.useState(null);
  const dragRef = React.useRef(null);
  const props = React.useRef({});
  // The drag handlers read the latest sections and callbacks.
  React.useLayoutEffect(() => { props.current = { sections, onMoveItem, onMoveSection }; });
  const setBoth = (d) => { dragRef.current = d; setDrag(d); };

  const hitTest = React.useCallback((x, y, p) => {
    const { sections: secs } = props.current;
    if (p.kind === 'section') {
      const heads = Array.from(document.querySelectorAll('[data-tk-sidenav] [data-nav-sortable]')).filter((el) => el.getAttribute('data-nav-section') !== p.id);
      let before = null;
      for (const el of heads) {
        const r = el.getBoundingClientRect();
        if (y < r.top + Math.min(r.height, 40) / 2) { before = el.getAttribute('data-nav-section'); break; }
      }
      return { section: p.id, before };
    }
    const el = document.elementFromPoint(x, y);
    const secEl = el && el.closest ? el.closest('[data-tk-sidenav] [data-nav-drop]') : null;
    if (!secEl) return null;
    const id = secEl.getAttribute('data-nav-section');
    const sec = secs.find((s) => s.id === id);
    if (!sec || !sec.accepts) return null;
    const rows = Array.from(secEl.querySelectorAll('[data-nav-item]')).filter((r) => r.getAttribute('data-nav-item') !== p.id);
    let before = null;
    for (const r of rows) {
      const b = r.getBoundingClientRect();
      if (y < b.top + b.height / 2) { before = r.getAttribute('data-nav-item'); break; }
    }
    return { section: id, before };
  }, []);

  const finish = React.useCallback((commit) => {
    const p = press.current;
    press.current = null;
    window.removeEventListener('pointermove', p && p.move);
    window.removeEventListener('pointerup', p && p.up);
    window.removeEventListener('pointercancel', p && p.cancel);
    window.removeEventListener('keydown', p && p.key, true);
    if (p) { clearTimeout(p.hold); cancelAnimationFrame(p.raf); }
    const d = dragRef.current;
    setBoth(null);
    if (!p || !p.started) return;
    document.body.classList.remove('tk-dragging');
    // The pointerup after a drag must not also click (open) the row under it.
    const swallow = (e) => { e.preventDefault(); e.stopPropagation(); };
    window.addEventListener('click', swallow, true);
    setTimeout(() => window.removeEventListener('click', swallow, true), 0);
    if (!commit || !d || !d.target) return;
    const { onMoveItem: mi, onMoveSection: ms } = props.current;
    if (d.kind === 'item' && mi) mi({ id: d.id, from: d.section, to: d.target.section, before: d.target.before });
    if (d.kind === 'section' && ms) ms({ id: d.id, before: d.target.before });
  }, []);

  const onPress = React.useCallback((e, payload) => {
    if (e.button !== 0 || press.current) return;
    const el = e.currentTarget;
    const r = el.getBoundingClientRect();
    const p = {
      payload, started: false, touch: e.pointerType !== 'mouse',
      startX: e.clientX, startY: e.clientY, x: e.clientX, y: e.clientY,
      grabX: e.clientX - r.left, grabY: e.clientY - r.top, w: r.width,
    };
    const begin = () => {
      p.started = true;
      document.body.classList.add('tk-dragging');
      setBoth({ ...payload, x: p.x - p.grabX, y: p.y - p.grabY, w: p.w, target: hitTest(p.x, p.y, payload) });
      const frame = () => {
        // Near the top or bottom of the scrolling part, scroll it (and re-aim the drop).
        const sc = scrollRef.current;
        if (sc && press.current === p) {
          const b = sc.getBoundingClientRect();
          const EDGE = 36;
          let dy = 0;
          if (p.y < b.top + EDGE && p.y > b.top - 60) dy = -Math.ceil((b.top + EDGE - p.y) / 4);
          else if (p.y > b.bottom - EDGE && p.y < b.bottom + 60) dy = Math.ceil((p.y - (b.bottom - EDGE)) / 4);
          if (dy && ((dy < 0 && sc.scrollTop > 0) || (dy > 0 && sc.scrollTop + sc.clientHeight < sc.scrollHeight))) {
            sc.scrollTop += dy;
            const d = dragRef.current;
            if (d) setBoth({ ...d, target: hitTest(p.x, p.y, payload) });
          }
          p.raf = requestAnimationFrame(frame);
        }
      };
      p.raf = requestAnimationFrame(frame);
    };
    p.move = (ev) => {
      p.x = ev.clientX; p.y = ev.clientY;
      const dist = Math.hypot(ev.clientX - p.startX, ev.clientY - p.startY);
      if (!p.started) {
        if (p.touch) { if (dist > 10) finish(false); return; }
        if (dist < 5) return;
        begin();
      }
      ev.preventDefault();
      const d = dragRef.current;
      if (d) setBoth({ ...d, x: ev.clientX - p.grabX, y: ev.clientY - p.grabY, target: hitTest(ev.clientX, ev.clientY, payload) });
    };
    p.up = () => finish(true);
    p.cancel = () => finish(false);
    p.key = (ev) => { if (ev.key === 'Escape' && p.started) { ev.preventDefault(); ev.stopPropagation(); finish(false); } };
    // Touch: hold before lifting, so a flick still scrolls the sidebar.
    if (p.touch) p.hold = setTimeout(() => { if (press.current === p && !p.started) begin(); }, 280);
    press.current = p;
    window.addEventListener('pointermove', p.move, { passive: false });
    window.addEventListener('pointerup', p.up);
    window.addEventListener('pointercancel', p.cancel);
    window.addEventListener('keydown', p.key, true);
  }, [finish, hitTest]);

  React.useEffect(() => () => { if (press.current) finish(false); }, [finish]);

  const region = (name) => sections.filter((s) => (s.region || 'scroll') === name);
  const top = region('top');
  const mid = region('scroll');
  const bottom = region('bottom');
  const dnd = collapsed ? null : onPress;
  const renderSecs = (list, regionName, firstOverall, lastOverall) => list.map((sec, i) => (
    <Section key={sec.id || sec.title || i} sec={sec} first={firstOverall && i === 0} last={lastOverall && i === list.length - 1} region={regionName} active={active} collapsed={collapsed} onSelect={onSelect} onPress={dnd} drag={drag} />
  ));
  const ghostItem = drag && drag.kind === 'item' ? drag.item : null;
  const ghostAdds = drag && drag.kind === 'item' && drag.target && drag.target.section !== drag.section && (sections.find((s) => s.id === drag.target.section) || {}).addOnly;

  return (
    <nav data-tk-sidenav="" style={{
      display: 'flex', flexDirection: 'column', gap: 4,
      width: collapsed ? 'var(--sidebar-width-collapsed)' : 'var(--sidebar-width)',
      flex: '0 0 auto', height: '100%', minHeight: 0, padding: collapsed ? '14px 10px' : '14px 12px',
      background: 'var(--surface-default)', borderRight: '1px solid var(--border-subtle)',
      transition: 'width var(--duration-normal) var(--ease-standard)', ...style,
      overflow: 'hidden',
    }}>
      {brand ? <div style={{ flex: '0 0 auto', padding: collapsed ? '2px 0 14px' : '2px 0 12px' }}>{brand}</div> : null}
      {top.length ? <div style={{ flex: '0 0 auto' }}>{renderSecs(top, 'top', true)}</div> : null}
      {mid.length ? (
        <div
          ref={scrollRef}
          data-nav-scroll=""
          style={{
            // Fills the space between the fixed parts, so its tint runs right up to both edge lines.
            flex: '1 1 auto', minHeight: 0, overflowY: 'auto', overscrollBehavior: 'contain',
            // Edge to edge so the section hairlines and the scrollbar reach the sidebar's sides.
            margin: collapsed ? '0 -10px' : '0 -12px', padding: collapsed ? '8px 10px' : '8px 12px',
            // Its edges are fixed lines: they stay put while the list scrolls under them.
            borderTop: top.length ? '1px solid var(--border-subtle)' : 'none',
            borderBottom: bottom.length ? '1px solid var(--border-subtle)' : 'none',
          }}
        >
          {renderSecs(mid, 'scroll', true, true)}
        </div>
      ) : <div style={{ flex: '1 1 0', minHeight: 0 }} />}
      {bottom.length ? <div style={{ flex: '0 0 auto', paddingTop: mid.length ? 6 : 0 }}>{renderSecs(bottom, 'bottom', !!mid.length, true)}</div> : null}
      {footer}
      {drag ? (
        <div aria-hidden="true" style={{
          // Nudged off the pointer's row so the drop line under it stays visible.
          position: 'fixed', left: drag.x + 10, top: drag.y + 12, width: drag.w, zIndex: 2147483000, pointerEvents: 'none', opacity: 0.94,
          display: 'flex', alignItems: 'center', gap: 12, height: drag.kind === 'item' ? ROW_H : 28, padding: '0 12px',
          borderRadius: 'var(--radius-lg)', background: 'var(--surface-default)', boxShadow: 'var(--shadow-popover)',
          color: 'var(--text-primary)', font: drag.kind === 'item' ? 'var(--weight-medium) var(--text-sm)/1 var(--font-core)' : 'var(--type-eyebrow)',
          letterSpacing: drag.kind === 'item' ? undefined : 'var(--tracking-caps)', textTransform: drag.kind === 'item' ? undefined : 'uppercase',
        }}>
          {ghostItem ? (ghostItem.board ? <BoardIcon board={ghostItem.board} size="sm" /> : <Icon name={ghostItem.icon} size={17} />) : null}
          <span style={{ flex: 1, minWidth: 0, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{ghostItem ? ghostItem.label : drag.title}</span>
          {ghostAdds ? <Icon name="star" size={14} strokeWidth={1.75} fill="currentColor" color="var(--text-warning)" /> : null}
        </div>
      ) : null}
    </nav>
  );
}
