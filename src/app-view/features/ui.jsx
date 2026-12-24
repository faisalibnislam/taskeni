/*
 * Small building blocks for the feature screens, matching the settings and home cards of the
 * design (Pastel skin tokens only; no literal colors).
 */
import { DS } from '@/ds';

/** A settings card: title in plain sentence case, a one-line explanation, then its controls. `tone="danger"` outlines it in red. */
export function Section({ title, description, actions, children, id, icon, tone }) {
  const danger = tone === 'danger';
  return (
    <section id={id} style={{ padding: '24px', borderRadius: 'var(--radius-3xl)', background: 'var(--surface-default)', border: '1px solid ' + (danger ? 'var(--border-danger, var(--text-danger))' : 'var(--border-subtle)'), boxShadow: 'var(--shadow-xs)', scrollMarginTop: '84px' }}>
      <div style={{ display: 'flex', alignItems: 'flex-start', gap: '12px', flexWrap: 'wrap' }}>
        <div style={{ flex: '1 1 260px', minWidth: 0, display: 'flex', gap: '12px', alignItems: 'flex-start' }}>
          {icon || null}
          <div style={{ flex: 1, minWidth: 0 }}>
            <h2 style={{ font: 'var(--type-card-title)', fontWeight: 'var(--weight-semibold)', margin: icon ? '4px 0 0' : 0, color: danger ? 'var(--text-danger)' : 'var(--text-primary)' }}>{title}</h2>
            {description ? <p style={{ font: 'var(--type-body-sm)', color: 'var(--text-secondary)', margin: '4px 0 0', textWrap: 'pretty' }}>{description}</p> : null}
          </div>
        </div>
        {actions ? <div style={{ display: 'flex', gap: '8px', flexWrap: 'wrap', alignItems: 'center' }}>{actions}</div> : null}
      </div>
      {children ? <div style={{ marginTop: '16px' }}>{children}</div> : null}
    </section>
  );
}

export function Stack({ gap = 16, children, style }) {
  return <div style={{ display: 'flex', flexDirection: 'column', gap: gap + 'px', ...style }}>{children}</div>;
}

/** One row in a settings list: title + meta on the left, controls on the right. */
export function Row({ title, meta, children, first, ctx }) {
  return (
    <div data-ctx={ctx} className="tk-setrow" style={{ display: 'flex', alignItems: 'center', gap: '12px', flexWrap: 'wrap', padding: '12px 0', borderTop: first ? 'none' : '1px solid var(--border-subtle)' }}>
      <div style={{ flex: '1 1 220px', minWidth: 0 }}>
        <div style={{ font: 'var(--weight-medium) var(--text-sm)/1.35 var(--font-core)', color: 'var(--text-primary)', overflowWrap: 'anywhere' }}>{title}</div>
        {meta ? <div style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)', marginTop: '2px', overflowWrap: 'anywhere' }}>{meta}</div> : null}
      </div>
      {children ? <div style={{ display: 'flex', gap: '8px', alignItems: 'center', flexWrap: 'wrap' }}>{children}</div> : null}
    </div>
  );
}

export function Note({ children, tone }) {
  const warn = tone === 'warning';
  return (
    <div role={warn ? 'status' : undefined} style={{ padding: '12px 16px', borderRadius: 'var(--radius-lg)', background: warn ? 'var(--surface-warning-subtle)' : 'var(--surface-subtle)', border: '1px solid ' + (warn ? 'var(--border-warning, var(--border-subtle))' : 'var(--border-subtle)'), font: 'var(--type-body-sm)', color: 'var(--text-secondary)', textWrap: 'pretty' }}>
      {children}
    </div>
  );
}

/** A secret shown once (API token, webhook secret): monospace, selectable, with a copy button. */
export function SecretBox({ label, value, onCopied }) {
  return (
    <div>
      {label ? <div style={{ font: 'var(--type-label)', color: 'var(--text-secondary)', marginBottom: '8px' }}>{label}</div> : null}
      <div style={{ display: 'flex', gap: '8px', alignItems: 'center' }}>
        <code style={{ flex: 1, minWidth: 0, padding: '8px 12px', borderRadius: 'var(--radius-md)', background: 'var(--surface-sunken, var(--surface-muted))', border: '1px solid var(--border-subtle)', font: 'var(--type-mono, 13px ui-monospace, Menlo, monospace)', overflowWrap: 'anywhere', userSelect: 'all' }}>{value}</code>
        <DS.Button variant="secondary" size="sm" iconLeft="copy" onClick={() => { navigator.clipboard?.writeText(value); if (onCopied) onCopied(); }}>Copy</DS.Button>
      </div>
    </div>
  );
}

export function Eyebrow({ children }) {
  return <div style={{ font: 'var(--type-eyebrow)', letterSpacing: 'var(--tracking-caps)', textTransform: 'uppercase', color: 'var(--text-tertiary)', margin: '4px 0 8px' }}>{children}</div>;
}

/** The message a Convex function threw with ConvexError("…"), or a generic fallback. */
export function errorText(err) {
  if (err && typeof err.data === 'string') return err.data;
  if (err && err.data && typeof err.data.message === 'string') return err.data.message;
  return 'Something went wrong. Check your connection and try again.';
}

export const relDate = (at) => {
  if (!at) return 'never';
  const d = Date.now() - at;
  if (d < 60e3) return 'just now';
  if (d < 3600e3) return Math.round(d / 60e3) + ' min ago';
  if (d < 86400e3) return Math.round(d / 3600e3) + ' h ago';
  return new Date(at).toLocaleDateString(undefined, { month: 'short', day: 'numeric', year: new Date(at).getFullYear() === new Date().getFullYear() ? undefined : 'numeric' });
};

/** A one-click filter above a list: outlined, filled with ink while it's on. `count` sits after the label. */
export function FilterChip({ on, onClick, icon, count, children }) {
  return (
    <button type="button" aria-pressed={!!on} onClick={onClick} className="tk-chip" data-on={on ? '' : undefined}>
      {icon ? <DS.Icon name={icon} size={14} color="currentColor" /> : null}
      {children}
      {count != null ? <span className="tk-chip-count">{count}</span> : null}
    </button>
  );
}
