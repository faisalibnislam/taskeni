/* Shared looks of the Team pages, also used by Home. Kept apart from TeamPage.jsx so Home doesn't
   pull the whole Team page into the first download. */
export const card = { padding: '20px 20px', borderRadius: 'var(--radius-3xl)', background: 'var(--surface-default)', border: '1px solid var(--border-subtle)', boxShadow: 'var(--shadow-xs)', minWidth: 0 };
export const h2 = { margin: 0, font: 'var(--type-section)', textTransform: 'uppercase', letterSpacing: 'var(--tracking-section)' };
export const meta = { font: 'var(--type-meta)', color: 'var(--text-tertiary)' };

export const BAND_LOOK = {
  support: { ink: 'var(--text-danger)', bg: 'var(--surface-danger-subtle)', bar: 'var(--state-danger)' },
  track: { ink: 'var(--text-primary)', bg: 'var(--surface-muted)', bar: 'var(--state-info)' },
  great: { ink: 'var(--text-success)', bg: 'var(--surface-success-subtle)', bar: 'var(--state-success)' },
  new: { ink: 'var(--text-secondary)', bg: 'var(--surface-muted)', bar: 'var(--text-tertiary)' },
};

export const fmtMin = (m) => (m >= 60 ? (Math.round((m / 60) * 10) / 10) + 'h' : m + 'm');
