/* Helpers shared by the settings feature screens: workspace context, confirm dialog, code blocks. */
import { Component, useState } from 'react';
import { DS } from '@/ds';
import { Note, errorText } from '../ui';

/** The current workspace, my role in it, and whether I can manage its settings. */
export function useWs(v) {
  const S = v.ctrl.S;
  const wsId = S.currentWorkspaceId;
  const meId = S.session && S.session.userId;
  const role = v.ctrl.T.roleOf(S, meId);
  return { S, wsId, meId, role, ws: S.workspaces[wsId] || {}, canManage: role === 'owner' || role === 'admin' };
}

/** Changes one of my synced preferences (S.prefs) and saves the store. */
export function setPref(ctrl, key, value) {
  const S = ctrl.S;
  if (!S.prefs) S.prefs = {};
  S.prefs[key] = value;
  ctrl.touch();
}

/** Runs a server call; toasts `ok` on success and the server's message on failure. Returns the result or undefined. */
export async function run(v, fn, { ok, fail = 'That didn’t work' } = {}) {
  try {
    const r = await fn();
    if (ok) v.ctrl.pushToast({ tone: 'success', title: ok });
    return r === undefined ? null : r;
  } catch (err) {
    v.ctrl.pushToast({ tone: 'error', title: fail, description: errorText(err) });
    return undefined;
  }
}

/** Public HTTP origin of the Convex deployment (…convex.site), without a trailing slash. */
export function siteOrigin(fromServer) {
  return (fromServer || process.env.NEXT_PUBLIC_CONVEX_SITE_URL || '').replace(/\/$/, '');
}

export function Loading({ label = 'Loading' }) {
  return (
    <div role="status" style={{ display: 'flex', alignItems: 'center', gap: '8px', padding: '8px 0', font: 'var(--type-body-sm)', color: 'var(--text-tertiary)' }}>
      <DS.Spinner size={16} />
      <span>{label}…</span>
    </div>
  );
}

export function Meta({ children, style }) {
  return <p style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)', margin: 0, textWrap: 'pretty', overflowWrap: 'anywhere', ...style }}>{children}</p>;
}

export function Actions({ children, style }) {
  return <div style={{ display: 'flex', gap: '8px', flexWrap: 'wrap', alignItems: 'center', ...style }}>{children}</div>;
}

/** Multi-line code with a copy button (commands, JSON snippets). */
export function CodeBlock({ code, label, v }) {
  return (
    <div style={{ minWidth: 0 }}>
      {label ? <div style={{ font: 'var(--type-label)', color: 'var(--text-secondary)', marginBottom: '8px' }}>{label}</div> : null}
      <div style={{ position: 'relative' }}>
        <pre style={{ margin: 0, padding: '12px 12px', paddingRight: '76px', borderRadius: 'var(--radius-md)', background: 'var(--surface-sunken, var(--surface-muted))', border: '1px solid var(--border-subtle)', font: 'var(--type-mono)', whiteSpace: 'pre-wrap', overflowWrap: 'anywhere' }}>{code}</pre>
        <DS.Button
          variant="secondary"
          size="sm"
          iconLeft="copy"
          style={{ position: 'absolute', top: '6px', right: '6px' }}
          onClick={() => { navigator.clipboard?.writeText(code); if (v) v.ctrl.pushToast({ title: 'Copied' }); }}
        >
          Copy
        </DS.Button>
      </div>
    </div>
  );
}

/** Numbered how-to steps. Items may be strings or elements. */
export function Steps({ items }) {
  return (
    <ol style={{ margin: 0, paddingLeft: '20px', display: 'flex', flexDirection: 'column', gap: '8px', font: 'var(--type-body-sm)', color: 'var(--text-secondary)' }}>
      {items.map((it, i) => <li key={i} style={{ overflowWrap: 'anywhere' }}>{it}</li>)}
    </ol>
  );
}

/** A destructive yes/no question. `onConfirm` may be async; the dialog closes when it resolves. */
export function ConfirmDialog({ open, title, description, confirmLabel, onConfirm, onClose }) {
  const [busy, setBusy] = useState(false);
  const confirm = async () => {
    setBusy(true);
    try { await onConfirm(); } finally { setBusy(false); onClose(); }
  };
  return (
    <DS.Dialog
      open={open}
      tone="danger"
      title={title}
      description={description}
      onClose={busy ? undefined : onClose}
      footer={(
        <>
          <DS.Button variant="subtle" disabled={busy} onClick={onClose}>Cancel</DS.Button>
          <DS.Button variant="destructive" loading={busy} onClick={confirm}>{confirmLabel}</DS.Button>
        </>
      )}
    />
  );
}

/** One confirm dialog driven by state: `ask({ title, description, confirmLabel, onConfirm })`. */
export function useConfirm() {
  const [req, setReq] = useState(null);
  const dialog = (
    <ConfirmDialog
      open={!!req}
      title={req?.title}
      description={req?.description}
      confirmLabel={req?.confirmLabel || 'Confirm'}
      onConfirm={req?.onConfirm || (() => {})}
      onClose={() => setReq(null)}
    />
  );
  return [setReq, dialog];
}

/** Keeps one failing section (a query that throws) from taking the whole settings page down. */
export class SectionBoundary extends Component {
  constructor(props) {
    super(props);
    this.state = { failed: false };
  }

  static getDerivedStateFromError() {
    return { failed: true };
  }

  render() {
    if (!this.state.failed) return this.props.children;
    return <Note tone="warning">{this.props.title ? this.props.title + ' couldn’t load.' : 'This section couldn’t load.'} Reload the page to try again.</Note>;
  }
}

/** One setting: what it is and a plain explanation on the left, the control on the right (stacked on narrow screens). */
export function SettingRow({ label, help, children, first }) {
  return (
    <div className="tk-setrow" style={{ display: 'flex', alignItems: 'center', gap: '12px 20px', flexWrap: 'wrap', minHeight: '36px', padding: '16px 0', borderTop: first ? 'none' : '1px solid var(--border-subtle)' }}>
      <div style={{ flex: '1 1 240px', minWidth: 0 }}>
        <div style={{ font: 'var(--weight-medium) var(--text-sm)/1.35 var(--font-core)', color: 'var(--text-primary)' }}>{label}</div>
        {help ? <div style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)', marginTop: '3px', textWrap: 'pretty' }}>{help}</div> : null}
      </div>
      <div style={{ flex: '0 1 300px', minWidth: 0, display: 'flex', justifyContent: 'flex-end', gap: '8px', flexWrap: 'wrap' }}>{children}</div>
    </div>
  );
}

// Dropdowns in a settings row fill it, like the text fields beside them.
export const FULL = { maxWidth: 'none' };
