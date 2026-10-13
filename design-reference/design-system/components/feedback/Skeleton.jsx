import React from 'react';

/** Shimmer keyframes. Mount once per page (the card HTMLs and UI kits do this). */
export function SkeletonKeyframes() {
  return <style>{'@keyframes taskeni-shimmer{0%{background-position:200% 0}100%{background-position:-200% 0}}'}</style>;
}

/** Loading placeholder. `variant` text | block | circle. */
export function Skeleton({ variant = 'block', width = '100%', height, lines = 1, radius, style = {} }) {
  const shimmer = {
    background: 'linear-gradient(90deg,var(--sage-150) 25%,var(--sage-100) 50%,var(--sage-150) 75%)',
    backgroundSize: '200% 100%',
    animation: 'taskeni-shimmer 1.5s var(--ease-inout) infinite',
  };
  if (variant === 'circle') {
    const d = height || width || 28;
    return <span style={{ display: 'inline-block', width: d, height: d, borderRadius: '50%', ...shimmer, ...style }} />;
  }
  if (variant === 'text') {
    return (
      <span style={{ display: 'flex', flexDirection: 'column', gap: 7, width, ...style }}>
        {Array.from({ length: lines }).map((_, i) => (
          <span key={i} style={{
            display: 'block', height: height || 10, width: i === lines - 1 && lines > 1 ? '62%' : '100%',
            borderRadius: 'var(--radius-xs)', ...shimmer,
          }} />
        ))}
      </span>
    );
  }
  return <span style={{ display: 'block', width, height: height || 60, borderRadius: radius || 'var(--radius-lg)', ...shimmer, ...style }} />;
}

/** Board-card shaped skeleton — used while a column loads. */
export function SkeletonCard({ style = {} }) {
  return (
    <div style={{
      padding: 'var(--pad-card-compact)', background: 'var(--surface-default)',
      border: '1px solid var(--border-subtle)', borderRadius: 'var(--radius-xl)', ...style,
    }}>
      <Skeleton variant="block" width={64} height={16} radius="var(--radius-sm)" style={{ marginBottom: 10 }} />
      <Skeleton variant="text" lines={2} height={9} />
      <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginTop: 12 }}>
        <Skeleton variant="block" width={54} height={14} radius="var(--radius-sm)" />
        <span style={{ flex: 1 }} />
        <Skeleton variant="circle" width={22} />
      </div>
    </div>
  );
}
