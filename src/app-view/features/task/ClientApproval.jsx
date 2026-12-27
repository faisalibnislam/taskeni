/* The task's client approval: waiting, approved or changes asked for, with what the team can do next. */
import { DS } from '@/ds';
import { APPROVAL_ICONS, APPROVAL_LABELS } from '@/shared/approval';
import * as ops from '../ops';

export function ClientApproval({ app, t }) {
  const a = t.clientApproval;
  if (!a) return null;
  const waiting = a.state === 'waiting';
  const asked = (app.S.users[a.requestedBy] || {}).name;
  const meta = waiting
    ? (asked ? asked + ' asked ' : 'Asked ') + app.T.relTime(a.requestedAt, app.nowMs())
    : [a.answeredBy, a.answeredAt ? app.T.relTime(a.answeredAt, app.nowMs()) : null].filter(Boolean).join(' · ');
  const set = (state) => ops.answerApproval(app, t.id, state);
  return (
    <section aria-label="Client approval" style={{ display: 'flex', flexDirection: 'column', gap: 12, padding: '12px 16px', borderRadius: 'var(--radius-lg)', background: 'var(--surface-subtle)', border: '1px solid var(--border-subtle)', font: 'var(--type-body-sm)' }}>
      <div style={{ display: 'flex', alignItems: 'center', gap: 8, flexWrap: 'wrap' }}>
        <DS.Icon name={APPROVAL_ICONS[a.state]} size={15} color="var(--text-secondary)" />
        <span style={{ fontWeight: 'var(--weight-medium)' }}>{APPROVAL_LABELS[a.state]}</span>
        <span style={{ color: 'var(--text-secondary)' }}>{meta}</span>
      </div>
      {a.message ? <div style={{ color: 'var(--text-secondary)', whiteSpace: 'pre-wrap', overflowWrap: 'anywhere' }}>{a.message}</div> : null}
      {ops.canAskClient(app, t) ? (
        <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
          {waiting ? (
            <>
              <DS.Button variant="secondary" size="sm" onClick={() => set('approved')}>Client approved</DS.Button>
              <DS.Button variant="secondary" size="sm" onClick={() => set('changes_requested')}>Client wants changes</DS.Button>
              <DS.Button variant="subtle" size="sm" onClick={() => ops.clearApproval(app, t.id)}>Withdraw</DS.Button>
            </>
          ) : (
            <>
              <DS.Button variant="secondary" size="sm" onClick={() => app._fx && app._fx.open('approval', { ids: [t.id] })}>Ask again</DS.Button>
              <DS.Button variant="subtle" size="sm" onClick={() => ops.clearApproval(app, t.id)}>Clear</DS.Button>
            </>
          )}
        </div>
      ) : null}
    </section>
  );
}
