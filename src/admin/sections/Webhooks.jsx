/*
 * Admin → Webhooks: outgoing webhook deliveries that gave up after every retry, across all
 * workspaces, and which endpoints fail most (convex/admin/ops.ts webhookFailures). Retry sends a
 * failed delivery once more through the normal delivery path in convex/webhooks.ts.
 */
import { useMutation, useQuery } from 'convex/react';
import { api } from '../../../convex/_generated/api';
import { DS } from '@/ds';
import { AdminLink, Card, Grid, Page, Pill, Stat, Table, fmtAgo, fmtDateTime, fmtNum, useConfirm, useRun } from '../ui';

function Workspace({ wsId, name }) {
  return <AdminLink to={`/admin/workspaces/${encodeURIComponent(wsId)}`}>{name || wsId}</AdminLink>;
}

export default function Webhooks() {
  const data = useQuery(api.admin.ops.webhookFailures, {});
  const retry = useMutation(api.admin.ops.retryWebhookDelivery);
  const run = useRun();
  const [ask, dialog] = useConfirm();
  const pending = data === undefined;

  const onRetry = (d) => ask({
    title: 'Retry this delivery?',
    description: `Taskeni sends the ${d.event} event to ${d.host} once more. If it fails again it stays failed.`,
    confirmLabel: 'Retry',
    onConfirm: () => run(() => retry({ id: d.id }), { ok: 'Retry queued' }),
  });

  const failureColumns = [
    { key: 'at', label: 'When', render: (d) => <span title={fmtDateTime(d.at)} style={{ whiteSpace: 'nowrap' }}>{fmtAgo(d.at)}</span> },
    { key: 'ws', label: 'Workspace', render: (d) => <Workspace wsId={d.wsId} name={d.workspace} /> },
    {
      key: 'event',
      label: 'Event',
      render: (d) => (
        <div style={{ minWidth: 0 }}>
          <code style={{ font: 'var(--type-meta)' }}>{d.event}</code>
          <div style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{d.host}</div>
        </div>
      ),
    },
    { key: 'attempts', label: 'Attempts', align: 'right', render: (d) => fmtNum(d.attempts) },
    {
      key: 'error',
      label: 'Last error',
      render: (d) => (
        <div style={{ display: 'flex', gap: 6, flexWrap: 'wrap', alignItems: 'center' }}>
          {d.responseCode ? <Pill tone="red">{d.responseCode}</Pill> : null}
          <span style={{ font: 'var(--type-meta)', color: 'var(--text-secondary)' }}>{d.lastError || 'No response'}</span>
        </div>
      ),
    },
    {
      key: 'retry',
      label: '',
      align: 'right',
      render: (d) => (d.canRetry
        ? <DS.Button variant="secondary" size="sm" onClick={() => onRetry(d)}>Retry</DS.Button>
        : <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>Webhook off</span>),
    },
  ];

  const hookColumns = [
    { key: 'host', label: 'Endpoint', render: (h) => <span style={{ fontWeight: 500 }}>{h.host}</span> },
    { key: 'ws', label: 'Workspace', render: (h) => <Workspace wsId={h.wsId} name={h.workspace} /> },
    { key: 'active', label: 'Status', render: (h) => (h.active ? <Pill tone="green">On</Pill> : <Pill tone="gray">Off or deleted</Pill>) },
    { key: 'failures', label: 'Failures', align: 'right', render: (h) => fmtNum(h.failures) },
    { key: 'lastAt', label: 'Last failure', render: (h) => <span title={fmtDateTime(h.lastAt)}>{fmtAgo(h.lastAt)}</span> },
  ];

  const failed = data?.failures.length ?? 0;

  return (
    <Page title="Webhooks" subtitle="Outgoing webhooks that customers set up. A delivery fails after six tries over about 15 hours; logs are kept for 30 days.">
      <Grid min={180}>
        <Stat label="Failed deliveries" value={pending ? '…' : `${fmtNum(failed)}${failed >= 100 ? '+' : ''}`} tone={failed ? 'danger' : undefined} hint={pending || !data.scanned ? 'Last 30 days' : `Among the newest ${fmtNum(data.scanned)} deliveries`} />
        <Stat label="Retrying now" value={pending ? '…' : fmtNum(data.retrying)} hint="Failed at least once, will try again" />
        <Stat label="Endpoints failing" value={pending ? '…' : fmtNum(data.hooks.length)} />
      </Grid>
      <Card title="Endpoints with failures" description="Host only; the full URL can hold a secret." padded={false}>
        <div style={{ padding: '0 6px 8px' }}>
          <Table loading={pending} columns={hookColumns} rows={data?.hooks.map((h) => ({ ...h, _key: h.webhookId }))} empty="No endpoint is failing." />
        </div>
      </Card>
      <Card title="Recent failures" description="Newest first, up to 100." padded={false}>
        <div style={{ padding: '0 6px 8px' }}>
          <Table loading={pending} columns={failureColumns} rows={data?.failures} empty="No failed deliveries. Everything got through." />
        </div>
      </Card>
      {dialog}
    </Page>
  );
}
