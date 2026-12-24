/* Settings → Audit log (owners and admins, Business plan): who changed what in the workspace, newest first. */
import { useState } from 'react';
import { useConvex, usePaginatedQuery } from 'convex/react';
import { api } from '../../../../convex/_generated/api';
import { DS } from '@/ds';
import { planOf } from '@/shared/plans';
import { toCsv } from '@/shared/csv';
import { AUDIT_AREAS, AUDIT_AREA_LABELS, AUDIT_SOURCE_LABELS, describeAudit } from '@/shared/audit';
import { Section, Note } from '../ui';
import { Loading, Meta, run, useWs } from './shared';

const DESCRIPTION = 'Who changed people, roles, boards, sharing, integrations, API tokens, and the plan in this workspace. Entries are kept for a year and can’t be edited or removed.';
const AREA_ICON = { members: 'users', workspace: 'settings', boards: 'columns-3', tasks: 'trash', integrations: 'link', billing: 'star' };

const fmtWhen = (ms) => new Date(ms).toLocaleString(undefined, { month: 'short', day: 'numeric', year: new Date(ms).getFullYear() === new Date().getFullYear() ? undefined : 'numeric', hour: 'numeric', minute: '2-digit' });

/** "Priya Raman" for a person, "Taskeni" when the system did it. */
function actorOf(r) {
  if (!r.actorId) return r.source === 'billing' ? 'Billing' : 'Taskeni';
  return r.names[r.actorId] || 'Someone';
}
const sentence = (r) => describeAudit(r, (id) => (id && r.names[id]) || 'someone');

export function AuditTab({ v }) {
  const { S, wsId, ws, canManage } = useWs(v);
  const plan = planOf(ws.plan);
  const allowed = canManage && plan.features.auditLog;
  const [area, setArea] = useState('all');
  const [actorId, setActorId] = useState('anyone');
  const [exporting, setExporting] = useState(false);
  const convex = useConvex();
  const filters = { wsId, ...(area === 'all' ? {} : { area }), ...(actorId === 'anyone' ? {} : { actorId }) };
  const { results, status, loadMore } = usePaginatedQuery(api.audit.list, allowed ? filters : 'skip', { initialNumItems: 50 });

  if (!canManage) {
    return <Section title="Who changed what" description={DESCRIPTION}><Note>Only the workspace owner and admins can see the audit log.</Note></Section>;
  }
  if (!plan.features.auditLog) {
    return (
      <Section title="Who changed what" description={DESCRIPTION}>
        <div style={{ padding: '28px 16px', borderRadius: 'var(--radius-3xl)', border: '1px dashed var(--border-default)' }}>
          <DS.EmptyState
            icon="eye"
            title="The audit log is part of Business"
            description={`This workspace is on ${plan.name}. Taskeni already records these changes, so when you move to Business the last year of history is there.`}
            action={<DS.Button variant="primary" size="sm" onClick={() => v.ctrl.go('/settings/billing')}>See plans</DS.Button>}
            size="lg"
          />
        </div>
      </Section>
    );
  }

  const people = (ws.memberIds || []).map((id) => S.users[id]).filter((u) => u && !u.deleted).sort((a, b) => a.name.localeCompare(b.name));
  const exportCsv = async () => {
    setExporting(true);
    const rows = await run(v, () => convex.query(api.audit.exportRows, filters), { fail: 'Couldn’t export the audit log' });
    setExporting(false);
    if (!rows) return;
    const csv = toCsv([['When (UTC)', 'Who', 'What happened', 'Action', 'Area', 'Via']].concat(rows.map((r) => [
      new Date(r.at).toISOString().replace('T', ' ').slice(0, 19), actorOf(r), sentence(r), r.action, AUDIT_AREA_LABELS[r.area] || r.area, AUDIT_SOURCE_LABELS[r.source] || r.source,
    ])));
    const a = document.createElement('a');
    a.href = URL.createObjectURL(new Blob([csv], { type: 'text/csv;charset=utf-8' }));
    a.download = ('audit-log-' + (ws.name || 'workspace') + '-' + new Date().toISOString().slice(0, 10)).replace(/[^\w.-]+/g, '-') + '.csv';
    document.body.appendChild(a);
    a.click();
    setTimeout(() => { URL.revokeObjectURL(a.href); a.remove(); }, 0);
  };

  let body;
  if (status === 'LoadingFirstPage') body = <Loading />;
  else if (!results.length) {
    body = <DS.EmptyState icon="eye" title={area === 'all' && actorId === 'anyone' ? 'Nothing recorded yet' : 'No entries match these filters'} description={area === 'all' && actorId === 'anyone' ? 'Changes to people, boards, integrations, and the plan show up here.' : 'Try another area or person.'} />;
  } else {
    body = (
      <div style={{ display: 'flex', flexDirection: 'column' }}>
        {results.map((r, i) => {
          const via = r.source && r.source !== 'app' ? AUDIT_SOURCE_LABELS[r.source] || r.source : null;
          const who = r.actorId ? S.users[r.actorId] : null;
          return (
            <div key={r.id} style={{ display: 'flex', gap: '12px', alignItems: 'flex-start', padding: '12px 0', borderTop: i ? '1px solid var(--border-subtle)' : 'none' }}>
              {r.actorId
                ? <DS.Avatar name={actorOf(r)} src={who && who.avatar} color={(who && who.color) || 'gray'} size="sm" />
                : <span style={{ display: 'inline-flex', alignItems: 'center', justifyContent: 'center', width: 24, height: 24, borderRadius: '50%', background: 'var(--surface-subtle)', flex: '0 0 auto' }}><DS.Icon name={AREA_ICON[r.area] || 'info'} size={13} color="var(--text-secondary)" /></span>}
              <div style={{ flex: 1, minWidth: 0 }}>
                <div style={{ font: 'var(--type-body-sm)', color: 'var(--text-primary)', overflowWrap: 'anywhere', textWrap: 'pretty' }}>
                  <strong style={{ fontWeight: 'var(--weight-medium)' }}>{actorOf(r)}</strong> {sentence(r)}
                </div>
                <Meta style={{ marginTop: '2px' }}>{fmtWhen(r.at)} · {AUDIT_AREA_LABELS[r.area] || r.area}{via ? ' · via ' + via : ''}</Meta>
              </div>
            </div>
          );
        })}
        {status === 'CanLoadMore' || status === 'LoadingMore' ? (
          <div style={{ display: 'flex', justifyContent: 'center', paddingTop: '12px' }}>
            <DS.Button variant="secondary" size="sm" loading={status === 'LoadingMore'} onClick={() => loadMore(50)}>Show older entries</DS.Button>
          </div>
        ) : null}
      </div>
    );
  }

  return (
    <Section
      title="Who changed what"
      description={DESCRIPTION}
      actions={<DS.Button variant="secondary" size="sm" iconLeft="download" loading={exporting} disabled={!results.length} onClick={exportCsv}>Export CSV</DS.Button>}
    >
      <div style={{ display: 'flex', gap: '12px', flexWrap: 'wrap', marginBottom: '8px' }}>
        <div style={{ width: 230, maxWidth: '100%' }}>
          <DS.Select value={area} aria-label="Area" options={[{ value: 'all', label: 'Everything' }].concat(AUDIT_AREAS.map((a) => ({ value: a, label: AUDIT_AREA_LABELS[a] })))} onChange={setArea} />
        </div>
        <div style={{ width: 200, maxWidth: '100%' }}>
          <DS.Select value={actorId} aria-label="Person" options={[{ value: 'anyone', label: 'Anyone' }].concat(people.map((u) => ({ value: u.id, label: u.name })))} onChange={setActorId} />
        </div>
      </div>
      {body}
    </Section>
  );
}
