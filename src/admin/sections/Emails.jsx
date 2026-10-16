/*
 * Admin → Email log: every send attempt recorded by sendEmail (convex/lib/email.ts) and moved on by
 * Resend delivery events (convex/inbound.ts → convex/admin/ops.ts emailEvent). Newest first; the
 * filters look at the newest 1,000 rows.
 */
import { useEffect, useState } from 'react';
import { useQuery } from 'convex/react';
import { api } from '../../../convex/_generated/api';
import { DS } from '@/ds';
import { Card, Grid, Note, Page, Pill, SearchBox, Stat, Table, fmtAgo, fmtDateTime, fmtNum, useMinute } from '../ui';

const STATUS = {
  sent: ['blue', 'Sent'],
  delivered: ['green', 'Delivered'],
  redirected: ['lavender', 'Sent to dev inbox'],
  skipped: ['gray', 'Skipped'],
  failed: ['red', 'Failed'],
  bounced: ['red', 'Bounced'],
  complained: ['amber', 'Marked as spam'],
};

function StatusPill({ status }) {
  const [tone, label] = STATUS[status] || ['gray', status];
  return <Pill tone={tone}>{label}</Pill>;
}

function useDebounced(value, ms = 250) {
  const [v, setV] = useState(value);
  useEffect(() => {
    const t = setTimeout(() => setV(value), ms);
    return () => clearTimeout(t);
  }, [value, ms]);
  return v;
}

export default function Emails() {
  const now = useMinute();
  const [status, setStatus] = useState('');
  const [kind, setKind] = useState('');
  const [text, setText] = useState('');
  const search = useDebounced(text.trim());
  const data = useQuery(api.admin.ops.emailList, { now, status: status || undefined, kind: kind || undefined, search: search || undefined });
  const w = data?.week;
  const pending = data === undefined;

  const columns = [
    { key: 'at', label: 'When', render: (r) => <span title={fmtDateTime(r.at)} style={{ whiteSpace: 'nowrap' }}>{fmtAgo(r.at)}</span> },
    {
      key: 'to',
      label: 'To',
      render: (r) => (
        <div style={{ minWidth: 0 }}>
          <div style={{ fontWeight: 500 }}>{r.to || '—'}</div>
          <div style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{r.subject}</div>
        </div>
      ),
    },
    { key: 'kind', label: 'Kind', render: (r) => <code style={{ font: 'var(--type-meta)' }}>{r.kind}</code> },
    {
      key: 'status',
      label: 'Status',
      render: (r) => (
        <div style={{ display: 'flex', flexDirection: 'column', gap: 4, alignItems: 'flex-start' }}>
          <StatusPill status={r.status} />
          {r.error ? <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{r.error}</span> : null}
        </div>
      ),
    },
  ];

  const statusOptions = [{ value: '', label: 'Any status' }, ...Object.entries(STATUS).map(([value, [, label]]) => ({ value, label }))];
  const kindOptions = [{ value: '', label: 'Any kind' }, ...(data?.kinds || []).map((k) => ({ value: k, label: k }))];
  const problems = w ? w.failed + w.bounced + w.complained : 0;

  return (
    <Page title="Email log" subtitle="Every email Taskeni tried to send, and what happened to it.">
      <Grid min={180}>
        <Stat label="Sent, last 7 days" value={pending ? '…' : `${fmtNum(w.total)}${w.capped ? '+' : ''}`} />
        <Stat label="Failed, last 7 days" value={pending ? '…' : fmtNum(w.failed)} tone={w?.failed ? 'danger' : undefined} hint="The email service refused it" />
        <Stat label="Bounced, last 7 days" value={pending ? '…' : fmtNum(w.bounced)} tone={w?.bounced ? 'danger' : undefined} hint={w?.complained ? `${fmtNum(w.complained)} marked as spam` : 'Address didn’t accept it'} />
        <Stat label="Skipped, last 7 days" value={pending ? '…' : fmtNum(w.skipped)} hint="No email API key on the server" />
      </Grid>
      {problems > 0 && w.total > 0 && problems / w.total > 0.05 ? (
        <Note tone="warning">More than 5% of this week’s emails failed, bounced or were marked as spam. Check the sending domain in Resend.</Note>
      ) : null}
      <Card padded={false}>
        <div style={{ display: 'flex', gap: 12, flexWrap: 'wrap', alignItems: 'center', padding: '14px 18px 4px' }}>
          <div style={{ width: 190 }}><DS.Select size="sm" value={status} onChange={setStatus} options={statusOptions} /></div>
          <div style={{ width: 190 }}><DS.Select size="sm" value={kind} onChange={setKind} options={kindOptions} /></div>
          <SearchBox value={text} onChange={setText} placeholder="Search by recipient" />
        </div>
        <div style={{ padding: '0 6px 8px' }}>
          <Table
            loading={pending}
            columns={columns}
            rows={data?.rows}
            empty={status || kind || search ? 'No emails match these filters.' : 'No emails logged yet.'}
          />
        </div>
        {data && data.scanned >= 1000 ? (
          <div style={{ padding: '0 18px 14px', font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>Filters look at the newest 1,000 emails.</div>
        ) : null}
      </Card>
    </Page>
  );
}
