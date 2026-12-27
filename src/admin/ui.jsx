/*
 * Building blocks for the admin panel's sections: page frame, cards, tables, stats, pills,
 * toasts, confirm dialogs and navigation. Pastel tokens only (no literal colors), like the app.
 */
import { createContext, useCallback, useContext, useMemo, useState } from 'react';
import { DS } from '@/ds';

/* ───────── navigation ───────── */

export const NavContext = createContext({ path: [], go: () => {} });

/** The current admin path as segments after /admin (e.g. ['users', 'k57…']) and a `go(href)` that stays in the SPA. */
export function useNav() {
  return useContext(NavContext);
}

/** An in-panel link: /admin/… paths navigate without a reload. */
export function AdminLink({ to, children, style }) {
  const { go } = useNav();
  return (
    <a
      href={to}
      onClick={(e) => { if (e.metaKey || e.ctrlKey || e.shiftKey || e.button !== 0) return; e.preventDefault(); go(to); }}
      style={{ color: 'var(--text-primary)', textDecoration: 'none', fontWeight: 500, ...style }}
    >
      {children}
    </a>
  );
}

/* ───────── toasts ───────── */

export const ToastContext = createContext(() => {});

/** `toast({ title, description?, tone? })` — tone: 'success' | 'error' | 'default'. */
export function useToast() {
  return useContext(ToastContext);
}

export function ToastHost({ children }) {
  const [items, setItems] = useState([]);
  const push = useCallback((t) => {
    const id = Math.random().toString(36).slice(2);
    setItems((xs) => [...xs, { id, ...t }]);
    setTimeout(() => setItems((xs) => xs.filter((x) => x.id !== id)), t.tone === 'error' ? 7000 : 4000);
  }, []);
  return (
    <ToastContext.Provider value={push}>
      {children}
      <div style={{ position: 'fixed', right: 16, bottom: 16, zIndex: 1000, display: 'flex', flexDirection: 'column', gap: 8, maxWidth: 380 }}>
        {items.map((t) => (
          <DS.Toast key={t.id} title={t.title} description={t.description} tone={t.tone || 'default'} onDismiss={() => setItems((xs) => xs.filter((x) => x.id !== t.id))} />
        ))}
      </div>
    </ToastContext.Provider>
  );
}

/** A server message without Convex's wrapping ("[CONVEX …] Uncaught ConvexError: …"). */
export function errorText(err) {
  if (!err) return '';
  if (err.data && typeof err.data === 'string') return err.data;
  const m = String(err.message || err);
  const i = m.lastIndexOf('ConvexError: ');
  return (i >= 0 ? m.slice(i + 13) : m).split('\n')[0].replace(/\s+at .*$/, '');
}

/** Runs a server call with a toast for success (`ok`) and failure. Returns the result or undefined. */
export function useRun() {
  const toast = useToast();
  return useCallback(async (fn, { ok, fail = 'That didn’t work' } = {}) => {
    try {
      const r = await fn();
      if (ok) toast({ title: ok, tone: 'success' });
      return r === undefined ? null : r;
    } catch (err) {
      toast({ title: fail, description: errorText(err), tone: 'error' });
      return undefined;
    }
  }, [toast]);
}

/* ───────── layout ───────── */

export function Page({ title, subtitle, actions, children, back }) {
  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 16, minWidth: 0 }}>
      {back ? <div><AdminLink to={back.to} style={{ font: 'var(--type-meta)', color: 'var(--text-secondary)', fontWeight: 400 }}>← {back.label}</AdminLink></div> : null}
      <div style={{ display: 'flex', alignItems: 'flex-end', gap: 12, flexWrap: 'wrap' }}>
        <div style={{ flex: '1 1 300px', minWidth: 0 }}>
          <h1 style={{ margin: 0, font: 'var(--weight-semibold) var(--text-2xl)/1.15 var(--font-core)', color: 'var(--text-primary)', overflowWrap: 'anywhere' }}>{title}</h1>
          {subtitle ? <p style={{ margin: '6px 0 0', font: 'var(--type-body-sm)', color: 'var(--text-secondary)' }}>{subtitle}</p> : null}
        </div>
        {actions ? <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap', alignItems: 'center' }}>{actions}</div> : null}
      </div>
      {children}
    </div>
  );
}

export function Card({ title, description, actions, children, padded = true, style }) {
  return (
    <section style={{ borderRadius: 'var(--radius-3xl)', background: 'var(--surface-default)', border: '1px solid var(--border-subtle)', boxShadow: 'var(--shadow-xs)', minWidth: 0, ...style }}>
      {title || actions ? (
        <div style={{ display: 'flex', alignItems: 'flex-start', gap: 12, flexWrap: 'wrap', padding: '16px 18px 0' }}>
          <div style={{ flex: '1 1 220px', minWidth: 0 }}>
            {title ? <h2 style={{ margin: 0, font: 'var(--weight-semibold) var(--text-md)/1.3 var(--font-core)', color: 'var(--text-primary)' }}>{title}</h2> : null}
            {description ? <p style={{ margin: '4px 0 0', font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{description}</p> : null}
          </div>
          {actions ? <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap', alignItems: 'center' }}>{actions}</div> : null}
        </div>
      ) : null}
      <div style={{ padding: padded ? 18 : '12px 0 0' }}>{children}</div>
    </section>
  );
}

export function Grid({ min = 220, gap = 12, children }) {
  return <div style={{ display: 'grid', gridTemplateColumns: `repeat(auto-fill, minmax(${min}px, 1fr))`, gap }}>{children}</div>;
}

/** A number on a dashboard: label, big value, optional hint and tone. */
export function Stat({ label, value, hint, tone }) {
  const color = tone === 'danger' ? 'var(--text-danger, var(--text-primary))' : tone === 'success' ? 'var(--text-success, var(--text-primary))' : 'var(--text-primary)';
  return (
    <div style={{ padding: 16, borderRadius: 'var(--radius-xl)', background: 'var(--surface-default)', border: '1px solid var(--border-subtle)', minWidth: 0 }}>
      <div style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{label}</div>
      <div style={{ marginTop: 6, font: 'var(--weight-semibold) var(--text-2xl)/1.1 var(--font-core)', color, fontVariantNumeric: 'tabular-nums' }}>{value}</div>
      {hint ? <div style={{ marginTop: 4, font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{hint}</div> : null}
    </div>
  );
}

/** Colored status label. tone: gray | green | amber | red | blue | lavender. */
export function Pill({ tone = 'gray', children }) {
  return <DS.Tag size="sm" tone={tone === 'red' ? 'danger' : tone}>{children}</DS.Tag>;
}

/**
 * A simple table. columns: [{ key, label, render?(row), width?, align? }]. rows: array with `_key` or `id`.
 * onRow(row) makes rows clickable. empty: text when there are no rows.
 */
export function Table({ columns, rows, onRow, empty = 'Nothing here yet.', loading }) {
  if (loading) return <Loading />;
  if (!rows || rows.length === 0) return <Empty>{empty}</Empty>;
  return (
    <div style={{ overflowX: 'auto' }}>
      <table className="tk-admin-table" style={{ '--cols': columns.length, width: '100%', borderCollapse: 'collapse', font: 'var(--type-body-sm)', color: 'var(--text-primary)' }}>
        <thead>
          <tr>
            {columns.map((c) => (
              <th key={c.key} style={{ textAlign: c.align || 'left', padding: '8px 12px', font: 'var(--type-meta)', color: 'var(--text-tertiary)', fontWeight: 500, borderBottom: '1px solid var(--border-subtle)', whiteSpace: 'nowrap', width: c.width }}>{c.label}</th>
            ))}
          </tr>
        </thead>
        <tbody>
          {rows.map((r, i) => (
            <tr
              key={r._key ?? r.id ?? r._id ?? i}
              data-ctx={'row:' + (r._key ?? r.id ?? r._id ?? i)}
              data-openable={onRow ? '' : undefined}
              onClick={onRow ? () => onRow(r) : undefined}
              tabIndex={onRow ? 0 : undefined}
              onKeyDown={onRow ? (e) => { if (e.key === 'Enter' && e.target === e.currentTarget) onRow(r); } : undefined}
              style={{ cursor: onRow ? 'pointer' : undefined, borderBottom: '1px solid var(--border-subtle)' }}
              onMouseEnter={onRow ? (e) => { e.currentTarget.style.background = 'var(--surface-subtle)'; } : undefined}
              onMouseLeave={onRow ? (e) => { e.currentTarget.style.background = ''; } : undefined}
            >
              {columns.map((c) => (
                <td key={c.key} style={{ padding: '9px 12px', textAlign: c.align || 'left', verticalAlign: 'top', overflowWrap: 'anywhere' }}>{c.render ? c.render(r) : r[c.key] ?? '—'}</td>
              ))}
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

export function Loading({ label = 'Loading' }) {
  return (
    <div role="status" style={{ display: 'flex', alignItems: 'center', gap: 8, padding: '10px 0', font: 'var(--type-body-sm)', color: 'var(--text-tertiary)' }}>
      <DS.Spinner size={16} />
      <span>{label}…</span>
    </div>
  );
}

export function Empty({ children }) {
  return <div style={{ padding: '18px 4px', font: 'var(--type-body-sm)', color: 'var(--text-tertiary)' }}>{children}</div>;
}

export function Note({ children, tone }) {
  const warn = tone === 'warning' || tone === 'danger';
  return (
    <div style={{ padding: '10px 12px', borderRadius: 'var(--radius-lg)', background: warn ? 'var(--surface-warning-subtle)' : 'var(--surface-subtle)', border: '1px solid var(--border-subtle)', font: 'var(--type-body-sm)', color: 'var(--text-secondary)' }}>
      {children}
    </div>
  );
}

/** Label/value pairs, two columns. items: [[label, value], …]. */
export function Facts({ items }) {
  return (
    <dl style={{ display: 'grid', gridTemplateColumns: 'minmax(120px, max-content) 1fr', gap: '8px 16px', margin: 0, font: 'var(--type-body-sm)' }}>
      {items.filter(Boolean).map(([k, v]) => (
        <div key={k} style={{ display: 'contents' }}>
          <dt style={{ color: 'var(--text-tertiary)' }}>{k}</dt>
          <dd style={{ margin: 0, color: 'var(--text-primary)', overflowWrap: 'anywhere' }}>{v ?? '—'}</dd>
        </div>
      ))}
    </dl>
  );
}

/** Search box with a short debounce; calls onChange with the trimmed text. */
export function SearchBox({ value, onChange, placeholder = 'Search' }) {
  return <div style={{ maxWidth: 360, width: '100%' }}><DS.SearchField value={value} onChange={(e) => onChange(typeof e === 'string' ? e : e.target.value)} placeholder={placeholder} /></div>;
}

/* ───────── confirm ───────── */

/**
 * `const [ask, dialog] = useConfirm()` then `ask({ title, description, confirmLabel, danger, typeToConfirm?, onConfirm })`.
 * typeToConfirm: a word the admin must type (for deletes and refunds). Render `dialog` once.
 */
export function useConfirm() {
  const [req, setReq] = useState(null);
  const [typed, setTyped] = useState('');
  const [busy, setBusy] = useState(false);
  const close = () => { if (!busy) { setReq(null); setTyped(''); } };
  const confirm = async () => {
    setBusy(true);
    try { await req.onConfirm(); } finally { setBusy(false); setReq(null); setTyped(''); }
  };
  const blocked = req?.typeToConfirm && typed.trim() !== req.typeToConfirm;
  const dialog = (
    <DS.Dialog
      open={!!req}
      tone={req?.danger ? 'danger' : undefined}
      title={req?.title}
      description={req?.description}
      onClose={close}
      footer={(
        <>
          <DS.Button variant="subtle" disabled={busy} onClick={close}>Cancel</DS.Button>
          <DS.Button variant={req?.danger ? 'destructive' : 'primary'} loading={busy} disabled={blocked} onClick={confirm}>{req?.confirmLabel || 'Confirm'}</DS.Button>
        </>
      )}
    >
      {req?.typeToConfirm ? (
        <div style={{ marginTop: 8 }}>
          <div style={{ font: 'var(--type-meta)', color: 'var(--text-secondary)', marginBottom: 6 }}>Type <b>{req.typeToConfirm}</b> to confirm.</div>
          <DS.Input value={typed} onChange={(e) => setTyped(e.target.value)} autoFocus />
        </div>
      ) : null}
      {req?.body || null}
    </DS.Dialog>
  );
  return [setReq, dialog];
}

/* ───────── formatting ───────── */

export const fmtNum = (n) => (n === null || n === undefined ? '—' : Math.round(n).toLocaleString());
export const fmtUsd = (n, digits) => (n === null || n === undefined ? '—' : '$' + Number(n).toLocaleString(undefined, { minimumFractionDigits: digits ?? (Number.isInteger(n) ? 0 : 2), maximumFractionDigits: digits ?? 2 }));
export const fmtCents = (c) => fmtUsd((c ?? 0) / 100, 2);
export const fmtPct = (x) => (x === null || x === undefined ? '—' : `${Math.round(x * 100)}%`);
export const fmtDate = (ms) => (ms ? new Date(ms).toLocaleDateString(undefined, { year: 'numeric', month: 'short', day: 'numeric' }) : '—');
export const fmtDateTime = (ms) => (ms ? new Date(ms).toLocaleString(undefined, { year: 'numeric', month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit' }) : '—');
export function fmtAgo(ms) {
  if (!ms) return '—';
  const s = Math.round((Date.now() - ms) / 1000);
  if (s < 60) return 'just now';
  if (s < 3600) return `${Math.floor(s / 60)}m ago`;
  if (s < 86400) return `${Math.floor(s / 3600)}h ago`;
  if (s < 86400 * 30) return `${Math.floor(s / 86400)}d ago`;
  return fmtDate(ms);
}

/** Memoised `now` that changes once a minute (queries must not read the clock themselves). */
export function useMinute() {
  const [now] = useState(() => Math.floor(Date.now() / 60e3) * 60e3);
  return useMemo(() => now, [now]);
}
