import React from 'react';
import { Icon } from '../icon/Icon.jsx';

const avatarSizes = { xs: 20, sm: 24, md: 28, lg: 36, xl: 48 };
const avatarFonts = { xs: '9px', sm: '10px', md: '11px', lg: '13px', xl: '17px' };
const avatarTints = {
  melon: ['var(--melon-100)', 'var(--melon-700)'],
  leaf: ['var(--leaf-100)', 'var(--leaf-700)'],
  blue: ['var(--blue-100)', 'var(--blue-700)'],
  amber: ['var(--amber-100)', 'var(--amber-600)'],
  gray: ['var(--sage-200)', 'var(--sage-700)'],
};

export function initialsFrom(name = '') {
  return name.trim().split(/\s+/).slice(0, 2).map((p) => p[0]).join('').toUpperCase();
}

export function Avatar({
  name = '',
  src,
  size = 'md',
  color = 'gray',
  presence,
  ring = false,
  icon,
  style = {},
  ...rest
}) {
  const px = avatarSizes[size] || avatarSizes.md;
  const [bg, fg] = avatarTints[color] || avatarTints.gray;
  return (
    <span
      title={name || undefined}
      style={{
        position: 'relative', display: 'inline-flex', alignItems: 'center', justifyContent: 'center',
        width: px, height: px, flex: '0 0 auto', borderRadius: '50%',
        background: src ? 'var(--surface-muted)' : bg, color: fg,
        font: 'var(--weight-medium) ' + (avatarFonts[size] || '11px') + '/1 var(--font-core)',
        letterSpacing: '0.02em', overflow: 'hidden',
        boxShadow: ring ? '0 0 0 2px var(--surface-default)' : 'none', ...style,
      }}
      {...rest}
    >
      {src ? (
        <img src={src} alt={name} style={{ width: '100%', height: '100%', objectFit: 'cover' }} />
      ) : icon ? (
        <Icon name={icon} size={Math.round(px * 0.5)} color={fg} />
      ) : (
        initialsFrom(name)
      )}
      {presence ? (
        <span style={{
          position: 'absolute', right: -1, bottom: -1,
          width: Math.max(7, Math.round(px * 0.26)), height: Math.max(7, Math.round(px * 0.26)),
          borderRadius: '50%', border: '1.5px solid var(--surface-default)',
          background: presence === 'online' ? 'var(--state-success)' : presence === 'busy' ? 'var(--state-danger)' : 'var(--sage-400)',
        }} />
      ) : null}
    </span>
  );
}
