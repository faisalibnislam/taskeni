/*
 * Admin → Billing → Subscriptions: every Polar subscription, read live (convex/admin/polar.ts),
 * with the workspace it pays for. Detail at /admin/subscriptions/<id>: cancel at period end or
 * undo, revoke now, and re-sync to Taskeni.
 *
 * Also exports the small pieces the other billing sections share (live list hook, pager, gate,
 * status pills, links), and SubscriptionList for the customer page.
 */
import { useCallback, useEffect, useState } from 'react';
import { useAction, useQuery } from 'convex/react';
import { api } from '../../../convex/_generated/api';
import { DS } from '@/ds';
import { AdminLink, Card, Facts, Loading, Note, Page, Pill, Table, errorText, fmtCents, fmtDate, fmtDateTime, useConfirm, useNav, useRun, useToast } from '../ui';
import { OrderList } from './Orders';

/* ───────── shared ───────── */

export function usePolarInfo() {
  return useQuery(api.admin.polar.info, {});
}

/** Shows children once Polar is known to be connected; a note otherwise. */
export function PolarGate({ info, children }) {
  if (info === undefined) return <Loading />;
  if (!info.configured) {
    return (
      <Note tone="warning">
        Polar isn’t connected on this server, so there’s no billing data to show. Set <code>POLAR_ACCESS_TOKEN</code> (and <code>POLAR_PRODUCTS</code>) on the Convex deployment, for example with <code>scripts/polar-setup.mjs</code>.
      </Note>
    );
  }
  return (
    <>
      {info.sandbox ? <Note>Connected to Polar’s sandbox. Nothing here is real money.</Note> : null}
      {children}
    </>
  );
}

/**
 * Calls a Polar admin action and keeps the answer: `{ data, error, loading, reload, setData }`.
 * Re-runs when `args` change (compared by value). Pass `args = null` to skip.
 */
export function useLive(fn, args) {
  const call = useAction(fn);
  const key = args === null ? null : JSON.stringify(args ?? {});
  const [tick, setTick] = useState(0);
  const [res, setRes] = useState({ for: null, data: null, error: null });
  const want = key === null ? null : `${key}#${tick}`;
  useEffect(() => {
    if (want === null) return undefined;
    let alive = true;
    call(JSON.parse(key)).then(
      (data) => { if (alive) setRes({ for: want, data, error: null }); },
      (err) => { if (alive) setRes((r) => ({ for: want, data: r.data, error: errorText(err) })); },
    );
    return () => { alive = false; };
  }, [call, key, want]);
  const reload = useCallback(() => setTick((t) => t + 1), []);
  const setData = useCallback((d) => setRes((r) => ({ ...r, data: typeof d === 'function' ? d(r.data) : d })), []);
  return { data: res.data, error: res.error, loading: want !== null && res.for !== want, reload, setData };
}

/** The search text, settled for a moment before it's used. */
export function useDebounced(value, ms = 350) {
  const [v, setV] = useState(value);
  useEffect(() => {
    const t = setTimeout(() => setV(value), ms);
    return () => clearTimeout(t);
  }, [value, ms]);
  return v;
}

export function Pager({ data, page, onPage }) {
  if (!data) return null;
  const max = Math.max(1, data.maxPage || 1);
  return (
    <div style={{ display: 'flex', alignItems: 'center', gap: 8, flexWrap: 'wrap', justifyContent: 'space-between', padding: '10px 12px 0', font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>
      <span>{data.total.toLocaleString()} in all · page {Math.min(page, max)} of {max}</span>
      <span style={{ display: 'flex', gap: 6 }}>
        <DS.Button size="sm" variant="subtle" iconLeft="chevron-left" disabled={page <= 1} onClick={() => onPage(page - 1)}>Previous</DS.Button>
        <DS.Button size="sm" variant="subtle" iconRight="chevron-right" disabled={page >= max} onClick={() => onPage(page + 1)}>Next</DS.Button>
      </span>
    </div>
  );
}

/** Error box with a retry. */
export function LiveError({ error, onRetry }) {
  if (!error) return null;
  return (
    <div style={{ marginBottom: 10 }}>
      <Note tone="danger">
        <div style={{ display: 'flex', gap: 10, alignItems: 'center', flexWrap: 'wrap' }}>
          <span style={{ flex: '1 1 200px' }}>Couldn’t load from Polar: {error}</span>
          {onRetry ? <DS.Button size="sm" variant="secondary" onClick={onRetry}>Try again</DS.Button> : null}
        </div>
      </Note>
    </div>
  );
}

export function RefreshButton({ onClick, loading }) {
  return <DS.Button size="sm" variant="secondary" iconLeft="repeat" loading={loading} onClick={onClick}>Refresh</DS.Button>;
}

const SUB_TONES = { active: 'green', trialing: 'blue', past_due: 'amber', canceled: 'gray', incomplete: 'amber', incomplete_expired: 'gray', unpaid: 'red', paused: 'lavender' };
export function statusLabel(s) {
  return s ? (s.charAt(0).toUpperCase() + s.slice(1)).replace(/_/g, ' ') : '—';
}
export function SubStatus({ status }) {
  return <Pill tone={SUB_TONES[status] || 'gray'}>{statusLabel(status)}</Pill>;
}

/** A link inside a clickable row (doesn't also open the row). */
export function RowLink({ to, children }) {
  return <span onClick={(e) => e.stopPropagation()}><AdminLink to={to}>{children}</AdminLink></span>;
}

export function WorkspaceCell({ wsId, wsName }) {
  if (!wsId) return <span style={{ color: 'var(--text-tertiary)' }}>—</span>;
  return <RowLink to={`/admin/workspaces/${encodeURIComponent(wsId)}`}>{wsName || <span title={wsId}>Deleted workspace</span>}</RowLink>;
}

export function CustomerCell({ email, name, customerId }) {
  const label = email || name || 'Unknown';
  return (
    <div style={{ minWidth: 0 }}>
      {customerId ? <RowLink to={`/admin/customers/${customerId}`}>{label}</RowLink> : label}
      {email && name ? <div style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{name}</div> : null}
    </div>
  );
}

/** Opens a link from a server call in a new tab (the tab opens first so it isn't blocked as a pop-up). */
export async function openFromServer(run, getUrl, opts) {
  const w = window.open('', '_blank');
  const r = await run(getUrl, opts);
  if (r?.url && w) { w.opener = null; w.location.href = r.url; } else if (r?.url) window.open(r.url, '_blank', 'noopener');
  else if (w) w.close();
}

const intervalLabel = (i) => (i === 'year' ? 'yearly' : i === 'month' ? 'monthly' : i || '');

/* ───────── list ───────── */

const STATUS_OPTIONS = [
  { value: '', label: 'All statuses' },
  { value: 'live', label: 'Live (active, trialing, past due)' },
  { value: 'active', label: 'Active' },
  { value: 'trialing', label: 'Trialing' },
  { value: 'past_due', label: 'Past due' },
  { value: 'canceled', label: 'Canceled' },
];

const columns = (showCustomer) => [
  { key: 'ws', label: 'Workspace', render: (s) => <WorkspaceCell wsId={s.wsId} wsName={s.wsName} /> },
  showCustomer ? { key: 'customer', label: 'Customer', render: (s) => <CustomerCell email={s.customerEmail} name={s.customerName} customerId={s.customerId} /> } : null,
  { key: 'plan', label: 'Plan', render: (s) => s.productLabel },
  { key: 'seats', label: 'Seats', align: 'right', render: (s) => s.seats ?? '—' },
  { key: 'status', label: 'Status', render: (s) => <SubStatus status={s.status} /> },
  { key: 'amount', label: 'Amount', align: 'right', render: (s) => (s.amount === null ? '—' : <span style={{ whiteSpace: 'nowrap' }}>{fmtCents(s.amount)}{s.interval ? <span style={{ color: 'var(--text-tertiary)' }}> / {s.interval === 'year' ? 'yr' : 'mo'}</span> : null}</span>) },
  { key: 'period', label: 'Period ends', render: (s) => <span style={{ whiteSpace: 'nowrap' }}>{fmtDate(s.currentPeriodEnd)}</span> },
  { key: 'cancel', label: 'Cancels', render: (s) => (s.cancelAtPeriodEnd ? <Pill tone="amber">At period end</Pill> : s.endedAt ? <span style={{ color: 'var(--text-tertiary)' }}>Ended {fmtDate(s.endedAt)}</span> : '—') },
].filter(Boolean);

/** Subscriptions, optionally only one customer's (used on the customer page). */
export function SubscriptionList({ customerId, status: fixedStatus, title = 'Subscriptions', products }) {
  const { go } = useNav();
  const [page, setPage] = useState(1);
  const [status, setStatus] = useState(fixedStatus ?? '');
  const [productId, setProductId] = useState('');
  const args = { page, ...(status ? { status } : {}), ...(productId ? { productId } : {}), ...(customerId ? { customerId } : {}) };
  const live = useLive(api.admin.polar.listSubscriptions, args);
  const planProducts = (products || []).filter((p) => p.kind === 'plan');
  return (
    <Card
      title={title}
      padded={false}
      actions={(
        <>
          {!customerId ? (
            <>
              <div style={{ minWidth: 180 }}><DS.Select size="sm" options={STATUS_OPTIONS} value={status} onChange={(v) => { setStatus(v); setPage(1); }} /></div>
              <div style={{ minWidth: 160 }}><DS.Select size="sm" options={[{ value: '', label: 'All plans' }, ...planProducts.map((p) => ({ value: p.id, label: p.label }))]} value={productId} onChange={(v) => { setProductId(v); setPage(1); }} /></div>
            </>
          ) : null}
          <RefreshButton onClick={live.reload} loading={live.loading && !!live.data} />
        </>
      )}
    >
      <div style={{ padding: '0 6px 12px' }}>
        <LiveError error={live.error} onRetry={live.reload} />
        {live.loading && !live.data ? <div style={{ padding: '0 12px' }}><Loading /></div> : (
          <Table
            columns={columns(!customerId)}
            rows={live.data?.items || []}
            onRow={(s) => go(`/admin/subscriptions/${s.id}`)}
            empty={status || productId ? 'No subscriptions match these filters.' : 'No subscriptions yet.'}
          />
        )}
        <Pager data={live.data} page={page} onPage={setPage} />
      </div>
    </Card>
  );
}

/* ───────── detail ───────── */

function SubscriptionDetail({ id }) {
  const live = useLive(api.admin.polar.getSubscription, { id });
  const setCancel = useAction(api.admin.polar.setSubscriptionCancel);
  const revoke = useAction(api.admin.polar.revokeSubscription);
  const resync = useAction(api.admin.polar.resyncSubscription);
  const run = useRun();
  const toast = useToast();
  const [ask, dialog] = useConfirm();
  const [syncing, setSyncing] = useState(false);
  const s = live.data;

  const back = { to: '/admin/subscriptions', label: 'Subscriptions' };
  if (live.loading && !s) return <Page title="Subscription" back={back}><Loading /></Page>;
  if (!s) return <Page title="Subscription" back={back}><LiveError error={live.error || 'Not found.'} onRetry={live.reload} /></Page>;

  const ended = !!s.endedAt || s.status === 'canceled';
  const doResync = async () => {
    setSyncing(true);
    const r = await run(() => resync({ id }), { fail: 'Couldn’t re-sync' });
    setSyncing(false);
    if (r) toast({ title: 'Re-synced to Taskeni', description: s.wsName ? `${s.wsName} now matches Polar.` : undefined, tone: 'success' });
  };

  return (
    <Page
      back={back}
      title={`${s.productLabel}${s.wsName ? ` for ${s.wsName}` : ''}`}
      subtitle={<span style={{ display: 'inline-flex', gap: 8, alignItems: 'center', flexWrap: 'wrap' }}><SubStatus status={s.status} />{s.cancelAtPeriodEnd ? <Pill tone="amber">Cancels {fmtDate(s.currentPeriodEnd)}</Pill> : null}<span>{s.id}</span></span>}
      actions={(
        <>
          <RefreshButton onClick={live.reload} loading={live.loading} />
          <DS.Button size="sm" variant="secondary" loading={syncing} disabled={!s.wsId} onClick={doResync}>Re-sync to Taskeni</DS.Button>
          {!ended ? (
            s.cancelAtPeriodEnd ? (
              <DS.Button size="sm" variant="secondary" onClick={() => ask({
                title: 'Undo the cancellation?',
                description: 'The subscription will renew as normal at the end of this period, and the customer will be charged.',
                confirmLabel: 'Keep subscription',
                onConfirm: async () => { const r = await run(() => setCancel({ id, cancel: false }), { ok: 'Cancellation undone', fail: 'Couldn’t undo the cancellation' }); if (r) live.setData(r); },
              })}>Undo cancel</DS.Button>
            ) : (
              <DS.Button size="sm" variant="destructive" onClick={() => ask({
                title: 'Cancel at the end of the period?',
                description: `It stays ${s.status === 'trialing' ? 'in trial' : 'paid'} until ${fmtDate(s.currentPeriodEnd)}, then ends and the workspace goes back to Free. Nothing is refunded. You can undo this until then.`,
                confirmLabel: 'Cancel at period end',
                danger: true,
                onConfirm: async () => { const r = await run(() => setCancel({ id, cancel: true }), { ok: 'Set to cancel at period end', fail: 'Couldn’t cancel' }); if (r) live.setData(r); },
              })}>Cancel at period end</DS.Button>
            )
          ) : null}
          {!ended ? (
            <DS.Button size="sm" variant="destructive" iconLeft="x" onClick={() => ask({
              title: 'Revoke this subscription now?',
              description: 'It ends immediately and the workspace goes back to Free right away. Nothing is refunded automatically; refund the latest order separately if needed. This can’t be undone.',
              confirmLabel: 'Revoke now',
              danger: true,
              typeToConfirm: 'revoke',
              onConfirm: async () => { const r = await run(() => revoke({ id }), { ok: 'Subscription revoked', fail: 'Couldn’t revoke' }); if (r) live.setData(r); },
            })}>Revoke now</DS.Button>
          ) : null}
        </>
      )}
    >
      <LiveError error={live.error} onRetry={live.reload} />
      {!s.wsId ? <Note tone="warning">This subscription has no workspace in its metadata, so Taskeni can’t tell which workspace it pays for. Re-sync is unavailable.</Note> : null}
      <Card title="Details">
        <Facts items={[
          ['Workspace', s.wsId ? <AdminLink to={`/admin/workspaces/${encodeURIComponent(s.wsId)}`}>{s.wsName || 'Deleted workspace'}</AdminLink> : null],
          ['Workspace id', s.wsId],
          ['Customer', s.customerId ? <AdminLink to={`/admin/customers/${s.customerId}`}>{s.customerEmail || s.customerName || s.customerId}</AdminLink> : null],
          ['Taskeni user', s.externalCustomerId ? <AdminLink to={`/admin/users/${encodeURIComponent(s.externalCustomerId)}`}>{s.externalCustomerId}</AdminLink> : 'Not linked'],
          ['Plan', `${s.productLabel}${s.interval && !s.plan ? ` (${intervalLabel(s.interval)})` : ''}`],
          ['Seats', s.seats ?? '—'],
          ['Amount', s.amount === null ? '—' : `${fmtCents(s.amount)} ${s.currency.toUpperCase()} per ${s.interval === 'year' ? 'year' : 'month'}`],
          ['Discount', s.discountCode],
          ['Started', fmtDateTime(s.startedAt)],
          ['Current period', `${fmtDate(s.currentPeriodStart)} – ${fmtDate(s.currentPeriodEnd)}`],
          s.trialEnd ? ['Trial ends', fmtDateTime(s.trialEnd)] : null,
          ['Cancel at period end', s.cancelAtPeriodEnd ? 'Yes' : 'No'],
          s.canceledAt ? ['Canceled', fmtDateTime(s.canceledAt)] : null,
          s.endsAt ? ['Ends', fmtDateTime(s.endsAt)] : null,
          s.endedAt ? ['Ended', fmtDateTime(s.endedAt)] : null,
          s.cancellationReason ? ['Reason given', statusLabel(s.cancellationReason)] : null,
          s.cancellationComment ? ['Customer comment', s.cancellationComment] : null,
          s.pendingLabel ? ['Scheduled change', s.pendingLabel] : null,
          ['Polar product', s.productId],
          ['Metadata', <code key="m" style={{ font: 'var(--type-meta)' }}>{s.metadata}</code>],
        ]} />
      </Card>
      <OrderList subscriptionId={id} title="Orders for this subscription" />
      {dialog}
    </Page>
  );
}

/* ───────── section ───────── */

export default function Subscriptions({ rest = [] }) {
  const info = usePolarInfo();
  if (rest[0]) return <PolarGate info={info}><SubscriptionDetail key={rest[0]} id={rest[0]} /></PolarGate>;
  return (
    <Page title="Subscriptions" subtitle="Every paid plan in Polar, newest first, with the workspace it pays for.">
      <PolarGate info={info}>
        <SubscriptionList products={info?.products} />
      </PolarGate>
    </Page>
  );
}
