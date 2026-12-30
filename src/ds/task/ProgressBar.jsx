import React from 'react';

/** Linear progress bar. Accent fill by default; `tone` switches to a semantic color. */
export function ProgressBar({ value = 0, max = 100, tone = 'accent', size = 'md', label, ariaLabel, showValue = false, style = {} }) {
  const pct = Math.max(0, Math.min(100, (value / max) * 100));
  const fills = {
    accent: 'var(--accent-primary)', success: 'var(--state-success)',
    info: 'var(--state-info)', warning: 'var(--state-warning)',
    danger: 'var(--state-danger)', neutral: 'var(--sage-400)',
  };
  const h = size === 'sm' ? 4 : size === 'lg' ? 8 : 6;
  return (
    <div style={{ width: '100%', ...style }}>
      {label || showValue ? (
        <div style={{ display: 'flex', alignItems: 'baseline', gap: 8, marginBottom: 8 }}>
          {label ? <span style={{ font: 'var(--type-label)', color: 'var(--text-secondary)' }}>{label}</span> : null}
          <span style={{ flex: 1 }} />
          {showValue ? <span style={{ font: 'var(--type-label-sm)', color: 'var(--text-tertiary)' }}>{Math.round(pct)}%</span> : null}
        </div>
      ) : null}
      <div role="progressbar" aria-label={ariaLabel || (typeof label === 'string' ? label : 'Progress')} aria-valuenow={value} aria-valuemax={max} style={{
        height: h, borderRadius: 'var(--radius-pill)', background: 'var(--surface-muted)',
        boxShadow: 'var(--shadow-inset-track)', overflow: 'hidden',
      }}>
        <div style={{
          width: pct + '%', height: '100%', borderRadius: 'var(--radius-pill)',
          background: fills[tone] || fills.accent,
          transition: 'width var(--duration-slow) var(--ease-standard)',
        }} />
      </div>
    </div>
  );
}

/** Small circular progress ring for card corners and column headers. */
export function ProgressRing({ value = 0, max = 100, size = 28, thickness = 3, tone = 'accent', style = {} }) {
  const pct = Math.max(0, Math.min(1, value / max));
  const r = (size - thickness) / 2;
  const c = 2 * Math.PI * r;
  const fills = { accent: 'var(--accent-primary)', success: 'var(--state-success)', neutral: 'var(--sage-400)' };
  return (
    <svg width={size} height={size} viewBox={'0 0 ' + size + ' ' + size} style={{ display: 'block', flex: '0 0 auto', ...style }}>
      <circle cx={size / 2} cy={size / 2} r={r} fill="none" stroke="var(--surface-muted)" strokeWidth={thickness} />
      <circle
        cx={size / 2} cy={size / 2} r={r} fill="none"
        stroke={fills[tone] || fills.accent} strokeWidth={thickness} strokeLinecap="round"
        strokeDasharray={c} strokeDashoffset={c * (1 - pct)}
        transform={'rotate(-90 ' + size / 2 + ' ' + size / 2 + ')'}
      />
    </svg>
  );
}
