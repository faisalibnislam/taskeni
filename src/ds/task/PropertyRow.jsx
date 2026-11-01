import React from 'react';
import { Icon } from '../icon/Icon.jsx';

/** One label/value row in a task detail pane. Value slot holds any control. */
export function PropertyRow({ icon, label, children, onClick, interactive = true, style = {}, ...rest }) {
  const [hover, setHover] = React.useState(false);
  const value = React.useRef(null);
  // The whole row is the target: a click on the label or the empty space opens the row's control,
  // as if its button had been clicked. Clicks on the control itself (or inside its popover) pass.
  const rowClick = (e) => {
    if (!interactive) return;
    if (onClick) { onClick(e); return; }
    const box = value.current;
    if (!box) return;
    // A click on the control (or in its popover) is the control's own; only the label and the
    // empty space are passed on.
    if (box.contains(e.target) && e.target !== box) return;
    // A popover or menu renders elsewhere in the page but its clicks still reach this row; leave them.
    if (!e.currentTarget.contains(e.target)) return;
    // Click the control's innermost element so the click bubbles through whatever opens it
    // (a button, or a popover's trigger wrapper).
    let el = box.firstElementChild;
    while (el && el.firstElementChild) el = el.firstElementChild;
    if (el) el.dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true, view: window }));
  };
  return (
    <div
      {...rest}
      onClick={rowClick}
      onMouseEnter={() => setHover(true)}
      onMouseLeave={() => setHover(false)}
      style={{
        display: 'flex', alignItems: 'flex-start', gap: 12, minHeight: 34,
        padding: '1px 8px', margin: '0 -8px', borderRadius: 'var(--radius-md)',
        background: interactive && hover ? 'var(--surface-hover)' : 'transparent',
        cursor: interactive ? 'pointer' : 'default',
        transition: 'var(--transition-control)',
        ...style,
      }}
    >
      <div style={{
        display: 'flex', alignItems: 'center', gap: 7, width: 116, flex: '0 0 auto', paddingTop: 7,
        color: 'var(--text-tertiary)', font: 'var(--type-label)',
      }}>
        {icon ? <Icon name={icon} size={14} /> : null}
        {label}
      </div>
      <div
        ref={value}
        style={{
          flex: 1, minWidth: 0, display: 'flex', flexWrap: 'wrap', alignItems: 'center', gap: 6,
          minHeight: 32, padding: '4px 0',
          font: 'var(--type-body-sm)', color: 'var(--text-primary)',
        }}
      >
        {children}
      </div>
    </div>
  );
}
