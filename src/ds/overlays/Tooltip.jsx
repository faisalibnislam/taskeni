import React from 'react';

/** Dark tooltip on hover/focus. Wraps its trigger; no portal, positions against the wrapper. */
export function Tooltip({ children, content, side = 'top', delay = 260, open: controlled, style = {} }) {
  const [hover, setHover] = React.useState(false);
  const timer = React.useRef(null);
  const open = controlled !== undefined ? controlled : hover;
  const show = () => { clearTimeout(timer.current); timer.current = setTimeout(() => setHover(true), delay); };
  const hide = () => { clearTimeout(timer.current); setHover(false); };
  React.useEffect(() => () => clearTimeout(timer.current), []);

  const pos = {
    top: { bottom: '100%', left: '50%', transform: 'translateX(-50%)', marginBottom: 8 },
    bottom: { top: '100%', left: '50%', transform: 'translateX(-50%)', marginTop: 8 },
    left: { right: '100%', top: '50%', transform: 'translateY(-50%)', marginRight: 8 },
    right: { left: '100%', top: '50%', transform: 'translateY(-50%)', marginLeft: 8 },
  }[side];

  return (
    <span
      style={{ position: 'relative', display: 'inline-flex', ...style }}
      onMouseEnter={show} onMouseLeave={hide} onFocus={show} onBlur={hide}
    >
      {children}
      <span role="tooltip" style={{
        position: 'absolute', zIndex: 'var(--z-tooltip)', pointerEvents: 'none',
        padding: '4px 8px', borderRadius: 'var(--radius-md)',
        background: 'var(--surface-inverse)', color: 'var(--text-inverse)',
        font: 'var(--weight-regular) var(--text-xs)/1.35 var(--font-core)',
        whiteSpace: 'nowrap', maxWidth: 240, boxShadow: 'var(--shadow-popover)',
        opacity: open ? 1 : 0,
        transition: 'opacity var(--duration-fast) var(--ease-standard)',
        ...pos,
      }}>
        {content}
      </span>
    </span>
  );
}
