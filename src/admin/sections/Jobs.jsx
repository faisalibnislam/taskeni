/*
 * Admin → Background jobs: functions scheduled in the last 24 hours that are waiting, running,
 * failed or canceled (Convex's _scheduled_functions table, via convex/admin/ops.ts `jobs`), and the
 * recurring jobs (convex/crons.ts, listed by hand). Successful runs are only counted.
 */
import { useState } from 'react';
import { useQuery } from 'convex/react';
import { api } from '../../../convex/_generated/api';
import { DS } from '@/ds';
import { Card, Grid, Note, Page, Pill, Stat, Table, fmtAgo, fmtDateTime, fmtNum, useMinute } from '../ui';

// Copied from convex/crons.ts — keep in step when a cron is added, renamed or rescheduled.
const CRONS = [
  { name: 'materialize recurring series', fn: 'jobs.runSchedules', schedule: 'Every hour', what: 'Keeps a week of upcoming recurring tasks on every board.' },
  { name: 'daily digest', fn: 'emails.planDigests', schedule: 'Hourly, on the hour', what: 'Sends digests at 8:00 in each person’s time zone.' },
  { name: 'due date automations', fn: 'automations.dueSweep', schedule: 'Hourly, at :05', what: 'Runs “due date passed” automations.' },
  { name: 'embed changed tasks and comments', fn: 'smartSearch.processQueue', schedule: 'Every 2 minutes', what: 'Keni AI search embeddings for workspaces with Keni AI on.' },
  { name: 'purge trash and files', fn: 'platform.purge', schedule: 'Daily, 03:30 UTC', what: 'Trash older than 30 days and unreferenced files.' },
  { name: 'prune webhook deliveries', fn: 'webhooks.pruneDeliveries', schedule: 'Daily, 03:45 UTC', what: 'Webhook delivery logs older than 30 days.' },
  { name: 'reconcile billing', fn: 'billing.reconcile', schedule: 'Daily, 04:15 UTC', what: 'Re-reads paying workspaces’ subscriptions from Polar.' },
  { name: 'prune email log', fn: 'admin.ops.pruneEmailLog', schedule: 'Daily, 03:50 UTC', what: 'Deletes email log rows older than 90 days.' },
];

const STATE = {
  pending: ['blue', 'Waiting'],
  inProgress: ['amber', 'Running'],
  failed: ['red', 'Failed'],
  canceled: ['gray', 'Canceled'],
  success: ['green', 'Done'],
};

const FILTERS = [
  { value: 'all', label: 'All' },
  { value: 'failed', label: 'Failed' },
  { value: 'pending', label: 'Waiting' },
  { value: 'inProgress', label: 'Running' },
];

/** "webhooks.js:deliver" → "webhooks.deliver" */
const fnName = (n) => n.replace(/\.js:/, '.').replace(/:/, '.').replace(/\//g, '.');

export default function Jobs() {
  const now = useMinute();
  const data = useQuery(api.admin.ops.jobs, { now });
  const [filter, setFilter] = useState('all');
  const pending = data === undefined;
  const c = data?.counts;
  const rows = data ? data.rows.filter((r) => filter === 'all' || r.state === filter) : undefined;

  const columns = [
    { key: 'name', label: 'Function', render: (r) => <code style={{ font: 'var(--type-meta)', fontWeight: 500 }}>{fnName(r.name)}</code> },
    {
      key: 'scheduledTime',
      label: 'Scheduled for',
      render: (r) => <span title={fmtDateTime(r.scheduledTime)} style={{ whiteSpace: 'nowrap' }}>{r.scheduledTime > Date.now() ? `in ${until(r.scheduledTime)}` : fmtAgo(r.scheduledTime)}</span>,
    },
    {
      key: 'state',
      label: 'State',
      render: (r) => {
        const [tone, label] = STATE[r.state] || ['gray', r.state];
        return (
          <div style={{ display: 'flex', flexDirection: 'column', gap: 4, alignItems: 'flex-start' }}>
            <Pill tone={tone}>{label}</Pill>
            {r.error ? <span style={{ font: 'var(--type-meta)', color: 'var(--text-secondary)', whiteSpace: 'pre-wrap' }}>{r.error.slice(0, 400)}</span> : null}
          </div>
        );
      },
    },
  ];

  return (
    <Page title="Background jobs" subtitle="Work Taskeni scheduled in the last 24 hours, and the jobs that run on a timer.">
      <Grid min={160}>
        <Stat label="Failed" value={pending ? '…' : fmtNum(c.failed)} tone={c?.failed ? 'danger' : undefined} hint="Last 24 hours" />
        <Stat label="Waiting" value={pending ? '…' : fmtNum(c.pending)} />
        <Stat label="Running" value={pending ? '…' : fmtNum(c.inProgress)} />
        <Stat label="Done" value={pending ? '…' : `${fmtNum(c.success)}${data.capped ? '+' : ''}`} tone="success" />
      </Grid>
      {c?.failed ? <Note tone="warning">{fmtNum(c.failed)} scheduled {c.failed === 1 ? 'function' : 'functions'} failed in the last 24 hours. The error is shown below; the Convex dashboard’s logs have the full stack.</Note> : null}
      <Card title="Scheduled functions" description={data?.capped ? 'Only the newest 1,000 are counted.' : 'Successful runs are counted, not listed.'} padded={false}>
        <div style={{ padding: '4px 18px 0' }}>
          <DS.SegmentedControl size="sm" value={filter} onChange={setFilter} options={FILTERS} />
        </div>
        <div style={{ padding: '0 6px 8px' }}>
          <Table loading={pending} columns={columns} rows={rows} empty={filter === 'failed' ? 'Nothing failed in the last 24 hours.' : 'Nothing waiting, running or failed.'} />
        </div>
      </Card>
      <Card title="Recurring jobs" description="Set in convex/crons.ts. Their runs aren’t listed above; the Convex dashboard’s Schedules page shows each run." padded={false}>
        <div style={{ padding: '0 6px 8px' }}>
          <Table
            columns={[
              { key: 'name', label: 'Job', render: (j) => <div><div style={{ fontWeight: 500 }}>{j.name}</div><div style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{j.what}</div></div> },
              { key: 'schedule', label: 'Runs', render: (j) => <span style={{ whiteSpace: 'nowrap' }}>{j.schedule}</span> },
              { key: 'fn', label: 'Function', render: (j) => <code style={{ font: 'var(--type-meta)' }}>{j.fn}</code> },
            ]}
            rows={CRONS.map((j) => ({ ...j, _key: j.name }))}
          />
        </div>
      </Card>
    </Page>
  );
}

function until(ms) {
  const s = Math.max(0, Math.round((ms - Date.now()) / 1000));
  if (s < 60) return `${s}s`;
  if (s < 3600) return `${Math.round(s / 60)}m`;
  if (s < 86400) return `${Math.round(s / 3600)}h`;
  return `${Math.round(s / 86400)}d`;
}
