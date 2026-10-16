/*
 * Admin → Billing → Orders & refunds: Polar orders, newest first (plan payments and AI credit
 * packs). Detail at /admin/orders/<id> with line items, refunds, the invoice, and a refund form.
 * Exports OrderList for the subscription and customer pages.
 */
import { useState } from 'react';
import { useAction } from 'convex/react';
import { api } from '../../../convex/_generated/api';
import { DS } from '@/ds';
import { AdminLink, Card, Facts, Loading, Note, Page, Pill, SearchBox, Table, fmtCents, fmtDate, fmtDateTime, useConfirm, useNav, useRun } from '../ui';
import { CustomerCell, LiveError, Pager, PolarGate, RefreshButton, WorkspaceCell, openFromServer, statusLabel, useDebounced, useLive, usePolarInfo } from './Subscriptions';

const ORDER_TONES = { paid: 'green', pending: 'blue', refunded: 'gray', partially_refunded: 'amber', void: 'gray', draft: 'gray' };
function OrderStatus({ status }) {
  return <Pill tone={ORDER_TONES[status] || 'gray'}>{statusLabel(status)}</Pill>;
}
const REFUND_TONES = { succeeded: 'green', pending: 'blue', failed: 'red', canceled: 'gray' };

const REASONS = [
  { value: 'customer_request', label: 'Customer asked for it' },
  { value: 'duplicate', label: 'Duplicate charge' },
  { value: 'service_disruption', label: 'Service problem' },
  { value: 'satisfaction_guarantee', label: 'Satisfaction guarantee' },
  { value: 'fraudulent', label: 'Fraudulent' },
  { value: 'other', label: 'Other' },
];
const reasonLabel = (r) => REASONS.find((x) => x.value === r)?.label || statusLabel(r);

const KIND_OPTIONS = [
  { value: '', label: 'All products' },
  { value: 'plan', label: 'Plans' },
  { value: 'pack', label: 'Credit packs' },
];

/* ───────── list ───────── */

/** Orders, optionally only one customer's or one subscription's. */
export function OrderList({ customerId, subscriptionId, title = 'Orders' }) {
  const { go } = useNav();
  const scoped = !!(customerId || subscriptionId);
  const [page, setPage] = useState(1);
  const [kind, setKind] = useState('');
  const [search, setSearch] = useState('');
  const email = useDebounced(search.trim());
  const args = { page, ...(kind ? { kind } : {}), ...(email && !scoped ? { email } : {}), ...(customerId ? { customerId } : {}), ...(subscriptionId ? { subscriptionId } : {}) };
  const live = useLive(api.admin.polar.listOrders, args);
  const columns = [
    { key: 'date', label: 'Date', render: (o) => <span style={{ whiteSpace: 'nowrap' }}>{fmtDate(o.createdAt)}</span> },
    customerId ? null : { key: 'customer', label: 'Customer', render: (o) => <CustomerCell email={o.customerEmail} name={o.customerName} customerId={o.customerId} /> },
    { key: 'product', label: 'Product', render: (o) => o.productLabel },
    { key: 'amount', label: 'Amount', align: 'right', render: (o) => fmtCents(o.totalAmount) },
    { key: 'refunded', label: 'Refunded', align: 'right', render: (o) => (o.refundedAmount ? fmtCents(o.refundedAmount + o.refundedTaxAmount) : '—') },
    { key: 'status', label: 'Status', render: (o) => <OrderStatus status={o.status} /> },
    subscriptionId ? null : { key: 'ws', label: 'Workspace', render: (o) => <WorkspaceCell wsId={o.wsId} wsName={o.wsName} /> },
  ].filter(Boolean);
  return (
    <Card
      title={title}
      padded={false}
      actions={(
        <>
          {!subscriptionId ? <div style={{ minWidth: 150 }}><DS.Select size="sm" options={KIND_OPTIONS} value={kind} onChange={(v) => { setKind(v); setPage(1); }} /></div> : null}
          <RefreshButton onClick={live.reload} loading={live.loading && !!live.data} />
        </>
      )}
    >
      <div style={{ padding: '0 6px 12px' }}>
        {!scoped ? <div style={{ padding: '0 12px 10px' }}><SearchBox value={search} onChange={(v) => { setSearch(v); setPage(1); }} placeholder="Search by customer email" /></div> : null}
        <LiveError error={live.error} onRetry={live.reload} />
        {live.loading && !live.data ? <div style={{ padding: '0 12px' }}><Loading /></div> : (
          <Table
            columns={columns}
            rows={live.data?.items || []}
            onRow={(o) => go(`/admin/orders/${o.id}`)}
            empty={email ? `No orders from customers matching “${email}”.` : kind ? 'No orders of this kind.' : 'No orders yet.'}
          />
        )}
        <Pager data={live.data} page={page} onPage={setPage} />
      </div>
    </Card>
  );
}

/* ───────── refund ───────── */

function parseDollars(s) {
  const t = String(s).trim().replace(/^\$/, '');
  if (!/^\d+(\.\d{1,2})?$/.test(t)) return null;
  return Math.round(Number(t) * 100);
}

function RefundCard({ order, onDone }) {
  const refund = useAction(api.admin.polar.refundOrder);
  const run = useRun();
  const [ask, dialog] = useConfirm();
  const refundable = order.refundableAmount ?? Math.max(0, order.netAmount - order.refundedAmount);
  const [amount, setAmount] = useState(() => (refundable / 100).toFixed(2));
  const [reason, setReason] = useState('customer_request');
  const [comment, setComment] = useState('');
  const cents = parseDollars(amount);
  const error = amount.trim() === '' ? null : cents === null ? 'Dollars and cents, like 12.50.' : cents < 1 ? 'At least $0.01.' : cents > refundable ? `At most ${fmtCents(refundable)}.` : null;
  const full = cents === refundable;

  if (refundable <= 0) {
    return <Card title="Refund"><Note>{order.refundedAmount ? 'This order has been refunded in full.' : 'There’s nothing to refund on this order.'}</Note></Card>;
  }

  const submit = () => ask({
    title: `Refund ${fmtCents(cents)}?`,
    description: `${full ? 'A full refund' : `A partial refund of ${fmtCents(cents)} out of ${fmtCents(refundable)}`} to ${order.customerEmail || 'the customer'}, plus the matching sales tax. Reason: ${reasonLabel(reason).toLowerCase()}. Money goes back to their card through Polar and this can’t be undone.`,
    confirmLabel: `Refund ${fmtCents(cents)}`,
    danger: true,
    typeToConfirm: 'refund',
    onConfirm: async () => {
      const r = await run(() => refund({ orderId: order.id, amount: cents, reason, ...(comment.trim() ? { comment: comment.trim() } : {}) }), { ok: `Refunded ${fmtCents(cents)}`, fail: 'Refund didn’t go through' });
      if (r) { setComment(''); onDone(); }
    },
  });

  return (
    <Card title="Refund" description={`Up to ${fmtCents(refundable)} before tax can still be refunded${order.refundableTaxAmount ? ` (plus ${fmtCents(order.refundableTaxAmount)} tax)` : ''}.`}>
      <div style={{ display: 'flex', flexDirection: 'column', gap: 12, maxWidth: 520 }}>
        {order.kind === 'pack' ? (
          <Note>Refunding a credit-pack order in full takes its credits back from the workspace automatically (whatever is left of them). A partial refund leaves the credits in place.</Note>
        ) : null}
        {order.kind === 'plan' || order.subscriptionId ? (
          <Note>
            Refunding a plan payment doesn’t cancel the subscription; it keeps renewing.
            {order.subscriptionId ? <> To stop it, <AdminLink to={`/admin/subscriptions/${order.subscriptionId}`}>cancel or revoke the subscription</AdminLink>.</> : null}
          </Note>
        ) : null}
        <div style={{ display: 'flex', gap: 12, flexWrap: 'wrap' }}>
          <div style={{ flex: '1 1 160px' }}>
            <DS.Input label="Amount (USD, before tax)" value={amount} onChange={(e) => setAmount(e.target.value)} inputMode="decimal" suffix={full ? 'Full' : 'Partial'} error={error} />
          </div>
          <div style={{ flex: '1 1 200px' }}>
            <DS.Select label="Reason" options={REASONS} value={reason} onChange={setReason} />
          </div>
        </div>
        <DS.Textarea label="Internal comment (optional)" value={comment} onChange={(e) => setComment(e.target.value)} rows={2} maxLength={500} placeholder="Why, for the record. The customer doesn’t see this." />
        <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
          <DS.Button variant="destructive" disabled={!!error || cents === null} onClick={submit}>Refund…</DS.Button>
          {!full ? <DS.Button variant="subtle" onClick={() => setAmount((refundable / 100).toFixed(2))}>Use full amount</DS.Button> : null}
        </div>
      </div>
      {dialog}
    </Card>
  );
}

/* ───────── detail ───────── */

function OrderDetail({ id }) {
  const live = useLive(api.admin.polar.getOrder, { id });
  const invoice = useAction(api.admin.polar.orderInvoice);
  const run = useRun();
  const o = live.data;
  const back = { to: '/admin/orders', label: 'Orders & refunds' };
  if (live.loading && !o) return <Page title="Order" back={back}><Loading /></Page>;
  if (!o) return <Page title="Order" back={back}><LiveError error={live.error || 'Not found.'} onRetry={live.reload} /></Page>;

  return (
    <Page
      back={back}
      title={`${o.productLabel} · ${fmtCents(o.totalAmount)}`}
      subtitle={<span style={{ display: 'inline-flex', gap: 8, alignItems: 'center', flexWrap: 'wrap' }}><OrderStatus status={o.status} /><span>{fmtDateTime(o.createdAt)}</span><span>{o.id}</span></span>}
      actions={(
        <>
          <RefreshButton onClick={live.reload} loading={live.loading} />
          {o.invoiceReady ? <DS.Button size="sm" variant="secondary" iconLeft="arrow-up-right" onClick={() => openFromServer(run, () => invoice({ id }), { fail: 'Couldn’t open the invoice' })}>Open invoice</DS.Button> : null}
        </>
      )}
    >
      <LiveError error={live.error} onRetry={live.reload} />
      <Card title="Details">
        <Facts items={[
          ['Customer', o.customerId ? <AdminLink to={`/admin/customers/${o.customerId}`}>{o.customerEmail || o.customerName || o.customerId}</AdminLink> : null],
          ['Taskeni user', o.externalCustomerId ? <AdminLink to={`/admin/users/${encodeURIComponent(o.externalCustomerId)}`}>{o.externalCustomerId}</AdminLink> : 'Not linked'],
          ['Workspace', o.wsId ? <AdminLink to={`/admin/workspaces/${encodeURIComponent(o.wsId)}`}>{o.wsName || 'Deleted workspace'}</AdminLink> : null],
          ['Product', o.productLabel],
          ['Why', o.billingReason ? statusLabel(o.billingReason) : null],
          o.subscriptionId ? ['Subscription', <AdminLink key="s" to={`/admin/subscriptions/${o.subscriptionId}`}>{o.subscriptionId}</AdminLink>] : null,
          o.seats ? ['Seats', o.seats] : null,
          ['Subtotal', fmtCents(o.subtotalAmount)],
          o.discountAmount ? ['Discount', `−${fmtCents(o.discountAmount)}${o.discountCode ? ` (${o.discountCode})` : ''}`] : null,
          ['Net', fmtCents(o.netAmount)],
          ['Tax', fmtCents(o.taxAmount)],
          ['Total', `${fmtCents(o.totalAmount)} ${o.currency.toUpperCase()}`],
          ['Refunded', o.refundedAmount ? `${fmtCents(o.refundedAmount)} + ${fmtCents(o.refundedTaxAmount)} tax` : 'Nothing'],
          ['Billing name', o.billingName],
          ['Invoice', o.invoiceNumber ? `${o.invoiceNumber}${o.invoiceReady ? '' : ' (not generated yet)'}` : null],
          o.receiptNumber ? ['Receipt', o.receiptNumber] : null,
          o.pack ? ['Credit pack', o.pack] : null,
        ]} />
      </Card>
      <Card title="Line items" padded={false}>
        <div style={{ padding: '0 6px 12px' }}>
          <Table
            columns={[
              { key: 'label', label: 'Item', render: (i) => <>{i.label}{i.proration ? <> <Pill tone="lavender">Proration</Pill></> : null}</> },
              { key: 'amount', label: 'Amount', align: 'right', render: (i) => fmtCents(i.amount) },
              { key: 'tax', label: 'Tax', align: 'right', render: (i) => fmtCents(i.taxAmount) },
            ]}
            rows={o.items}
            empty="No line items."
          />
        </div>
      </Card>
      <Card title="Refunds" padded={false}>
        <div style={{ padding: '0 6px 12px' }}>
          <Table
            columns={[
              { key: 'date', label: 'Date', render: (r) => fmtDateTime(r.createdAt) },
              { key: 'amount', label: 'Amount', align: 'right', render: (r) => fmtCents(r.amount) },
              { key: 'tax', label: 'Tax', align: 'right', render: (r) => fmtCents(r.taxAmount) },
              { key: 'reason', label: 'Reason', render: (r) => reasonLabel(r.reason) },
              { key: 'status', label: 'Status', render: (r) => <><Pill tone={REFUND_TONES[r.status] || 'gray'}>{statusLabel(r.status)}</Pill>{r.disputed ? <> <Pill tone="red">Dispute</Pill></> : null}</> },
            ]}
            rows={o.refunds}
            empty="No refunds on this order."
          />
        </div>
      </Card>
      <RefundCard key={`${o.refundedAmount}`} order={o} onDone={live.reload} />
    </Page>
  );
}

/* ───────── section ───────── */

export default function Orders({ rest = [] }) {
  const info = usePolarInfo();
  if (rest[0]) return <PolarGate info={info}><OrderDetail key={rest[0]} id={rest[0]} /></PolarGate>;
  return (
    <Page title="Orders & refunds" subtitle="Plan payments and Keni AI credit packs from Polar, newest first. Open an order to refund it.">
      <PolarGate info={info}>
        <OrderList />
      </PolarGate>
    </Page>
  );
}
