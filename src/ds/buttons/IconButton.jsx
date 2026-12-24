import React from 'react';
import { Icon } from '../icon/Icon.jsx';
import { Spinner } from '../feedback/Spinner.jsx';

const iconButtonSizes = {
  sm: { box: 'var(--control-height-sm)', icon: 14, radius: 'var(--radius-md)' },
  md: { box: 'var(--control-height-md)', icon: 16, radius: 'var(--radius-lg)' },
  bar: { box: 'var(--control-height-lg)', icon: 15, radius: 'var(--radius-lg)' },
  lg: { box: 'var(--control-height-lg)', icon: 18, radius: 'var(--radius-xl)' },
  xl: { box: 'var(--control-height-xl)', icon: 20, radius: 'var(--radius-xl)' },
};

const iconButtonVariants = {
  secondary: { rest: { background: 'var(--surface-default)', color: 'var(--text-secondary)', borderWidth: 1, borderStyle: 'solid', borderColor: 'var(--border-default)' }, hover: { color: 'var(--text-primary)', background: 'var(--surface-subtle)', borderColor: 'var(--border-strong)' } },
  subtle: { rest: { background: 'transparent', color: 'var(--text-tertiary)', borderWidth: 1, borderStyle: 'solid', borderColor: 'transparent' }, hover: { background: 'var(--surface-hover)', color: 'var(--text-primary)' } },
  primary: { rest: { background: 'var(--surface-accent)', color: 'var(--text-inverse)', borderWidth: 1, borderStyle: 'solid', borderColor: 'transparent' }, hover: { background: 'var(--surface-accent-hover)' } },
  inverse: { rest: { background: 'var(--surface-inverse)', color: 'var(--text-inverse)', borderWidth: 1, borderStyle: 'solid', borderColor: 'transparent' }, hover: { background: 'var(--sage-800)' } },
  keni: { rest: { background: '#F8E77F', color: '#1E2120', borderWidth: 1, borderStyle: 'solid', borderColor: 'rgba(30, 33, 32, .12)' }, hover: { background: '#F2DC5A', borderColor: 'rgba(30, 33, 32, .2)' } },
  destructive: { rest: { background: 'transparent', color: 'var(--text-danger)', borderWidth: 1, borderStyle: 'solid', borderColor: 'transparent' }, hover: { background: 'var(--surface-danger-subtle)' } },
};

export function IconButton({
  icon,
  label,
  variant = 'subtle',
  size = 'md',
  selected = false,
  loading = false,
  disabled = false,
  badge,
  onClick,
  style = {},
  ...rest
}) {
  const [hover, setHover] = React.useState(false);
  const [press, setPress] = React.useState(false);
  const s = iconButtonSizes[size] || iconButtonSizes.md;
  const v = iconButtonVariants[variant] || iconButtonVariants.subtle;
  const inactive = disabled || loading;

  const composed = {
    position: 'relative',
    display: 'inline-flex',
    alignItems: 'center',
    justifyContent: 'center',
    width: s.box,
    height: s.box,
    borderRadius: s.radius,
    cursor: inactive ? 'not-allowed' : 'pointer',
    flex: '0 0 auto',
    padding: 0,
    transition: 'var(--transition-control), transform var(--duration-instant) var(--ease-standard)',
    transform: press && !inactive ? 'scale(.94)' : 'none',
    opacity: disabled ? 0.45 : 1,
    ...v.rest,
    ...(selected ? { background: 'var(--surface-inverse)', color: 'var(--text-inverse)', borderColor: 'transparent' } : null),
    ...(hover && !inactive && !selected ? v.hover : null),
    ...style,
  };

  return (
    <button
      type="button"
      aria-label={label}
      aria-pressed={selected || undefined}
      data-tk-hit=""
      disabled={inactive}
      onClick={onClick}
      onMouseEnter={() => setHover(true)}
      onMouseLeave={() => { setHover(false); setPress(false); }}
      onMouseDown={() => setPress(true)}
      onMouseUp={() => setPress(false)}
      style={composed}
      {...rest}
    >
      {loading ? <Spinner size={s.icon} /> : <Icon name={icon} size={s.icon} />}
      {badge != null ? (
        <span style={{
          position: 'absolute', top: -4, right: -4, minWidth: 17, height: 17, padding: '0 4px', boxSizing: 'border-box',
          display: 'inline-flex', alignItems: 'center', justifyContent: 'center',
          borderRadius: 'var(--radius-pill)', background: 'var(--accent-primary)', color: 'var(--text-inverse)',
          font: 'var(--weight-medium) var(--text-3xs)/1 var(--font-core)', fontVariantNumeric: 'tabular-nums',
          border: '1.5px solid var(--surface-default)',
        }}>{badge}</span>
      ) : null}
    </button>
  );
}
