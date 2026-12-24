import React from 'react';
import { Icon } from '../icon/Icon.jsx';
import { Spinner } from '../feedback/Spinner.jsx';

const buttonSizes = {
  sm: { height: 'var(--control-height-sm)', padding: '0 12px', font: 'var(--weight-medium) var(--text-sm)/1 var(--font-core)', radius: 'var(--radius-md)', icon: 14, gap: 4 },
  // Sits in a row with search fields, selects and view switches: their height, the small label.
  bar: { height: 'var(--control-height-lg)', padding: '0 12px', font: 'var(--weight-medium) var(--text-sm)/1 var(--font-core)', radius: 'var(--radius-lg)', icon: 15, gap: 6 },
  md: { height: 'var(--control-height-lg)', padding: '0 16px', font: 'var(--weight-medium) var(--text-md)/1 var(--font-core)', radius: 'var(--radius-lg)', icon: 16, gap: 8 },
  lg: { height: 'var(--control-height-xl)', padding: '0 20px', font: 'var(--weight-medium) var(--text-base)/1 var(--font-core)', radius: 'var(--radius-xl)', icon: 18, gap: 8 },
};

const buttonVariants = {
  primary: {
    rest: { background: 'var(--surface-accent)', color: 'var(--text-inverse)', borderWidth: 1, borderStyle: 'solid', borderColor: 'transparent', boxShadow: 'var(--shadow-xs)' },
    hover: { background: 'var(--surface-accent-hover)' },
  },
  secondary: {
    rest: { background: 'var(--surface-default)', color: 'var(--text-primary)', borderWidth: 1, borderStyle: 'solid', borderColor: 'var(--border-default)', boxShadow: 'var(--shadow-xs)' },
    hover: { background: 'var(--surface-subtle)', borderColor: 'var(--border-strong)' },
  },
  subtle: {
    rest: { background: 'transparent', color: 'var(--text-secondary)', borderWidth: 1, borderStyle: 'solid', borderColor: 'transparent', boxShadow: 'none' },
    hover: { background: 'var(--surface-hover)', color: 'var(--text-primary)' },
  },
  destructive: {
    rest: { background: 'var(--state-danger)', color: 'var(--text-inverse)', borderWidth: 1, borderStyle: 'solid', borderColor: 'transparent', boxShadow: 'var(--shadow-xs)' },
    hover: { background: 'var(--red-600)' },
  },
  // Keni AI's entry point: the brand yellow with ink text (12.6:1), in light and dark mode alike.
  keni: {
    rest: { background: '#F8E77F', color: '#1E2120', borderWidth: 1, borderStyle: 'solid', borderColor: 'rgba(30, 33, 32, .12)', boxShadow: 'var(--shadow-xs)' },
    hover: { background: '#F2DC5A', borderColor: 'rgba(30, 33, 32, .2)' },
  },
  'destructive-subtle': {
    rest: { background: 'var(--surface-danger-subtle)', color: 'var(--text-danger)', borderWidth: 1, borderStyle: 'solid', borderColor: 'transparent', boxShadow: 'none' },
    hover: { background: 'var(--red-100)' },
  },
};

export function Button({
  children,
  variant = 'secondary',
  size = 'md',
  iconLeft,
  iconRight,
  iconSize,
  loading = false,
  disabled = false,
  fullWidth = false,
  flush, // 'end' or 'start': a borderless button whose label lines up with that edge of its container
  type = 'button',
  onClick,
  style = {},
  ...rest
}) {
  const [hover, setHover] = React.useState(false);
  const [press, setPress] = React.useState(false);
  const s = buttonSizes[size] || buttonSizes.md;
  const v = buttonVariants[variant] || buttonVariants.secondary;
  const inactive = disabled || loading;

  const composed = {
    display: 'inline-flex',
    alignItems: 'center',
    justifyContent: 'center',
    gap: s.gap,
    height: s.height,
    padding: s.padding,
    width: fullWidth ? '100%' : undefined,
    borderRadius: s.radius,
    font: s.font,
    letterSpacing: 'var(--tracking-normal)',
    whiteSpace: 'nowrap',
    cursor: inactive ? 'not-allowed' : 'pointer',
    transition: 'var(--transition-control), transform var(--duration-instant) var(--ease-standard)',
    transform: press && !inactive ? 'scale(var(--press-scale))' : 'none',
    opacity: disabled ? 0.45 : 1,
    ...v.rest,
    ...(hover && !inactive ? v.hover : null),
    ...(flush === 'end' ? { marginRight: size === 'sm' || size === 'bar' ? -12 : -16 } : flush === 'start' ? { marginLeft: size === 'sm' || size === 'bar' ? -12 : -16 } : null),
    ...style,
  };

  return (
    <button
      type={type}
      data-tk-hit=""
      disabled={inactive}
      onClick={onClick}
      onMouseEnter={() => setHover(true)}
      onMouseLeave={() => { setHover(false); setPress(false); }}
      onMouseDown={() => setPress(true)}
      onMouseUp={() => setPress(false)}
      style={composed}
      aria-busy={loading || undefined}
      {...rest}
    >
      {loading ? <Spinner size={iconSize || s.icon} /> : iconLeft ? <Icon name={iconLeft} size={iconSize || s.icon} /> : null}
      {children ? <span style={{ opacity: loading ? 0.7 : 1 }}>{children}</span> : null}
      {iconRight && !loading ? <Icon name={iconRight} size={s.icon} /> : null}
    </button>
  );
}
