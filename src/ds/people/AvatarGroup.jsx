import React from 'react';
import { Avatar } from './Avatar.jsx';

const groupSizes = { xs: 20, sm: 24, md: 28, lg: 36, xl: 48 };

/** Overlapping avatar stack with a +N overflow chip. Members are { name, src, color }. */
export function AvatarGroup({ members = [], size = 'md', max = 4, overlap = 7, style = {} }) {
  const px = groupSizes[size] || groupSizes.md;
  const shown = members.slice(0, max);
  const rest = members.length - shown.length;
  return (
    <span style={{ display: 'inline-flex', alignItems: 'center', ...style }}>
      {shown.map((m, i) => (
        // Only what draws the face: a member also carries `id` and `role` (a job title), which aren't HTML attributes here.
        <Avatar key={m.name + i} name={m.name} src={m.src} color={m.color} icon={m.icon} presence={m.presence} size={size} ring style={{ marginLeft: i === 0 ? 0 : -overlap, zIndex: shown.length - i }} />
      ))}
      {rest > 0 ? (
        <span style={{
          display: 'inline-flex', alignItems: 'center', justifyContent: 'center',
          height: px, minWidth: px, padding: '0 4px', marginLeft: -overlap,
          borderRadius: 'var(--radius-pill)', background: 'var(--surface-muted)',
          color: 'var(--text-secondary)', font: 'var(--weight-medium) var(--text-2xs)/1 var(--font-core)',
          boxShadow: '0 0 0 2px var(--surface-default)',
        }}>+{rest}</span>
      ) : null}
    </span>
  );
}
