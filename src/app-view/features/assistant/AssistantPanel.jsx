/*
 * Keni AI (⌘J / Ctrl+J, or the Keni AI button in the top bar). The person asks in plain
 * language; the answer comes back with a checklist of proposed changes. Nothing changes until
 * Apply, and the accepted changes are one batch with one Undo (./apply.js).
 */
import { useEffect, useRef, useState } from 'react';
import { useAction, useQuery } from 'convex/react';
import { api } from '../../../../convex/_generated/api';
import { DS } from '@/ds';
import { errorText, Note } from '../ui';
import { keyLabel } from '../keys';
import { applyChanges } from './apply';

const EXAMPLES = ['What’s overdue for me this week?', 'Move everything tagged launch to next Monday', 'Who has the most open tasks?'];

const fmtCredits = (n) => (n < 0.1 ? 'less than 0.1 Keni AI credits' : (Math.round(n * 10) / 10) + (n === 1 ? ' Keni AI credit' : ' Keni AI credits'));

export function AssistantPanel({ app, onClose, initialQuestion = '' }) {
  const wsId = app.S.currentWorkspaceId;
  const [now] = useState(() => Date.now());
  const status = useQuery(api.ai.status, wsId ? { wsId, now } : 'skip');
  const ask = useAction(api.assistant.ask);
  const [q, setQ] = useState(initialQuestion);
  const [asked, setAsked] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [result, setResult] = useState(null);
  const [picked, setPicked] = useState({});
  const [applied, setApplied] = useState(null);
  const inputRef = useRef(null);

  useEffect(() => { const t = setTimeout(() => inputRef.current?.querySelector('textarea')?.focus(), 30); return () => clearTimeout(t); }, []);

  const ready = status && status.configured && status.enabled && !status.exhausted;

  const submit = async (text) => {
    const question = (text ?? q).trim();
    if (!question || busy || !ready) return;
    setBusy(true); setError(''); setResult(null); setApplied(null); setAsked(question);
    try {
      const r = await ask({ wsId, question });
      setResult(r);
      setPicked(Object.fromEntries(r.changes.map((_, i) => [i, true])));
      setQ('');
    } catch (err) {
      setError(errorText(err));
    } finally {
      setBusy(false);
    }
  };

  const chosen = result ? result.changes.filter((_, i) => picked[i]) : [];
  const apply = () => {
    if (!chosen.length) return;
    const r = applyChanges(app, chosen);
    setApplied(r);
    setResult((cur) => (cur ? { ...cur, changes: [] } : cur));
  };

  const header = (
    <span style={{ display: 'inline-flex', alignItems: 'center', gap: 8 }}>
      {/* eslint-disable-next-line @next/next/no-img-element */}
      <img src="/brand/keni-ai-mark.svg" alt="" width={22} height={22} style={{ display: 'block', borderRadius: 5 }} />Keni AI
    </span>
  );

  let body;
  if (status === undefined) body = <DS.Spinner size={18} />;
  else if (!status.configured) body = <Note>Keni AI isn’t set up on this server yet.</Note>;
  else if (!status.enabled) {
    body = (
      <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
        <Note>Keni AI is off for this workspace. While it’s off, nothing from this workspace is sent anywhere. {status.canManage ? 'You can turn it on in Settings → This workspace.' : 'An owner or admin can turn it on in Settings → This workspace.'}</Note>
        {status.canManage ? <div><DS.Button variant="secondary" iconRight="arrow-right" onClick={() => { onClose(); app.go('/settings/workspace'); }}>Open workspace settings</DS.Button></div> : null}
      </div>
    );
  } else if (status.exhausted) {
    body = <Note tone="warning">This workspace has used its Keni AI credits for the month. {status.canManage ? 'You can add a top-up, or the allowance renews on the 1st.' : 'An owner or admin can add a top-up, or the allowance renews on the 1st.'}</Note>;
  } else {
    body = (
      <div style={{ display: 'flex', flexDirection: 'column', gap: 16 }}>
        <div ref={inputRef}>
          <DS.Textarea
            label="Ask Keni AI about your work, or describe a change"
            rows={3}
            value={q}
            placeholder="What’s overdue for Priya this week?"
            disabled={busy}
            onChange={(e) => setQ(e.target.value)}
            onKeyDown={(e) => { if (e.key === 'Enter' && !e.shiftKey && !e.nativeEvent.isComposing) { e.preventDefault(); submit(); } }}
          />
        </div>
        <div style={{ display: 'flex', alignItems: 'center', gap: 10, flexWrap: 'wrap' }}>
          <DS.Button variant="primary" iconLeft="keni-ai" onClick={() => submit()} disabled={busy || !q.trim()}>{busy ? 'Keni AI is thinking…' : 'Ask Keni AI'}</DS.Button>
          <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>Enter to ask · Shift+Enter for a new line</span>
        </div>
        {!result && !busy && !error && !applied ? (
          <div style={{ display: 'flex', flexDirection: 'column', gap: 6 }}>
            <div style={{ font: 'var(--type-eyebrow)', letterSpacing: 'var(--tracking-caps)', textTransform: 'uppercase', color: 'var(--text-tertiary)' }}>Try</div>
            {EXAMPLES.map((x) => (
              <button key={x} type="button" className="tk-palette-item" onClick={() => setQ(x)} style={{ textAlign: 'left', padding: '7px 9px', border: '1px solid var(--border-subtle)', borderRadius: 'var(--radius-md)', background: 'var(--surface-subtle)', font: 'var(--type-body-sm)', color: 'var(--text-secondary)', cursor: 'pointer' }}>{x}</button>
            ))}
          </div>
        ) : null}
        {busy ? (
          <div role="status" style={{ display: 'flex', alignItems: 'center', gap: 8, font: 'var(--type-body-sm)', color: 'var(--text-tertiary)' }}><DS.Spinner size={16} /> Looking through the work you can see…</div>
        ) : null}
        {error ? <Note tone="warning">{error}</Note> : null}
        {result ? (
          <section aria-live="polite" style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
            <div style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>You asked: {asked}</div>
            {result.answer ? <p style={{ margin: 0, font: 'var(--type-body)', color: 'var(--text-primary)', whiteSpace: 'pre-wrap', textWrap: 'pretty' }}>{result.answer}</p> : null}
            {result.changes.length ? (
              <div>
                <div style={{ font: 'var(--type-label)', color: 'var(--text-secondary)', marginBottom: 8 }}>Proposed changes</div>
                <div style={{ display: 'flex', flexDirection: 'column', gap: 8, padding: '10px 12px', borderRadius: 'var(--radius-lg)', border: '1px solid var(--border-subtle)', background: 'var(--surface-subtle)' }}>
                  {result.changes.map((c, i) => (
                    <DS.Checkbox key={i} size="sm" label={c.line} checked={!!picked[i]} onChange={() => setPicked((p) => ({ ...p, [i]: !p[i] }))} />
                  ))}
                </div>
                <p style={{ margin: '8px 0 0', font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>Nothing changes until you click Apply. One Undo ({keyLabel('mod+z')}) reverts the whole batch.</p>
              </div>
            ) : null}
            {result.dropped.length ? (
              <div>
                <div style={{ font: 'var(--type-label)', color: 'var(--text-secondary)', marginBottom: 6 }}>Left out</div>
                <ul style={{ margin: 0, paddingLeft: 18, font: 'var(--type-body-sm)', color: 'var(--text-tertiary)', display: 'flex', flexDirection: 'column', gap: 4 }}>
                  {result.dropped.map((d, i) => <li key={i}>{d}</li>)}
                </ul>
              </div>
            ) : null}
            {result.note ? <p style={{ margin: 0, font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{result.note}</p> : null}
            <p style={{ margin: 0, font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>Used {fmtCredits(result.credits)}.</p>
          </section>
        ) : null}
        {applied ? (
          <Note>{applied.applied === 1 ? '1 change applied.' : applied.applied + ' changes applied.'}{applied.skipped.length ? ' ' + applied.skipped.length + ' no longer fit and were skipped.' : ''} Press {keyLabel('mod+z')} to undo the batch.</Note>
        ) : null}
      </div>
    );
  }

  const footer = result && result.changes.length ? (
    <div style={{ display: 'flex', gap: 8, justifyContent: 'flex-end', flexWrap: 'wrap' }}>
      <DS.Button variant="subtle" onClick={() => setResult({ ...result, changes: [] })}>Discard</DS.Button>
      <DS.Button variant="primary" iconLeft="check" disabled={!chosen.length} onClick={apply}>{chosen.length === 1 ? 'Apply 1 change' : 'Apply ' + chosen.length + ' changes'}</DS.Button>
    </div>
  ) : null;

  return (
    <DS.Drawer open title={header} subtitle={'Answers from the work you can see · ' + keyLabel('mod+j')} width="min(480px, 100vw)" onClose={onClose} footer={footer}>
      {body}
    </DS.Drawer>
  );
}
