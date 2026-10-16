/*
 * Admin → Billing → Customers: Polar customers (the people who pay), searchable by email, name or
 * Taskeni user id. Detail at /admin/customers/<id> with their subscriptions and orders, and a
 * logged "Open customer portal" that shows Polar's portal as the customer sees it.
 */
import { useState } from 'react';
import { useAction } from 'convex/react';
import { api } from '../../../convex/_generated/api';
import { DS } from '@/ds';
import { AdminLink, Card, Facts, Loading, Page, Pill, SearchBox, Table, fmtDate, fmtDateTime, useConfirm, useNav, useRun } from '../ui';
import { LiveError, Pager, PolarGate, RefreshButton, RowLink, SubscriptionList, openFromServer, useDebounced, useLive, usePolarInfo } from './Subscriptions';
import { OrderList } from './Orders';

function CustomerList() {
  const { go } = useNav();
  const [page, setPage] = useState(1);
  const [search, setSearch] = useState('');
  const query = useDebounced(search.trim());
  const live = useLive(api.admin.polar.listCustomers, { page, ...(query ? { query } : {}) });
  const columns = [
    { key: 'email', label: 'Email', render: (c) => <span style={{ fontWeight: 500 }}>{c.email || '—'}</span> },
    { key: 'name', label: 'Name', render: (c) => c.name || '—' },
    { key: 'ext', label: 'Taskeni user', render: (c) => (c.externalId ? <RowLink to={`/admin/users/${encodeURIComponent(c.externalId)}`}>Open user</RowLink> : <span style={{ color: 'var(--text-tertiary)' }}>Not linked</span>) },
    { key: 'created', label: 'Customer since', render: (c) => <span style={{ whiteSpace: 'nowrap' }}>{fmtDate(c.createdAt)}</span> },
    { key: 'subs', label: 'Live subscriptions', align: 'right', render: (c) => (c.activeSubs ? <Pill tone="green">{c.activeSubs}</Pill> : '0') },
  ];
  return (
    <Card title="Customers" padded={false} actions={<RefreshButton onClick={live.reload} loading={live.loading && !!live.data} />}>
      <div style={{ padding: '0 6px 12px' }}>
        <div style={{ padding: '0 12px 10px' }}><SearchBox value={search} onChange={(v) => { setSearch(v); setPage(1); }} placeholder="Search by email, name or user id" /></div>
        <LiveError error={live.error} onRetry={live.reload} />
        {live.loading && !live.data ? <div style={{ padding: '0 12px' }}><Loading /></div> : (
          <Table columns={columns} rows={live.data?.items || []} onRow={(c) => go(`/admin/customers/${c.id}`)} empty={query ? `No customers match “${query}”.` : 'No customers yet.'} />
        )}
        <Pager data={live.data} page={page} onPage={setPage} />
      </div>
    </Card>
  );
}

function CustomerDetail({ id }) {
  const live = useLive(api.admin.polar.getCustomer, { id });
  const portal = useAction(api.admin.polar.customerPortal);
  const run = useRun();
  const [ask, dialog] = useConfirm();
  const c = live.data;
  const back = { to: '/admin/customers', label: 'Customers' };
  if (live.loading && !c) return <Page title="Customer" back={back}><Loading /></Page>;
  if (!c) return <Page title="Customer" back={back}><LiveError error={live.error || 'Not found.'} onRetry={live.reload} /></Page>;

  const openPortal = () => ask({
    title: 'Open their customer portal?',
    description: 'You’ll be signed in to Polar’s portal as this customer and can see their invoices and payment method, and change their subscriptions. Opening it is recorded in the audit log.',
    confirmLabel: 'Open portal',
    onConfirm: () => openFromServer(run, () => portal({ customerId: id }), { fail: 'Couldn’t open the portal' }),
  });

  return (
    <Page
      back={back}
      title={c.email || c.name || 'Customer'}
      subtitle={c.name && c.email ? c.name : c.id}
      actions={(
        <>
          <RefreshButton onClick={live.reload} loading={live.loading} />
          <DS.Button size="sm" variant="secondary" iconLeft="arrow-up-right" onClick={openPortal}>Open customer portal</DS.Button>
        </>
      )}
    >
      <LiveError error={live.error} onRetry={live.reload} />
      <Card title="Details">
        <Facts items={[
          ['Email', c.email ? <>{c.email}{c.emailVerified ? null : <> <Pill tone="amber">Unverified</Pill></>}</> : null],
          ['Name', c.name],
          ['Billing name', c.billingName],
          ['Country', c.country],
          ['Taskeni user', c.externalId ? <AdminLink to={`/admin/users/${encodeURIComponent(c.externalId)}`}>{c.externalId}</AdminLink> : 'Not linked'],
          ['Customer since', fmtDateTime(c.createdAt)],
          c.deletedAt ? ['Deleted', fmtDateTime(c.deletedAt)] : null,
          ['Live subscriptions', c.activeSubs ?? 0],
          ['Polar id', c.id],
        ]} />
      </Card>
      <SubscriptionList key={`s-${id}`} customerId={id} title="Their subscriptions" />
      <OrderList key={`o-${id}`} customerId={id} title="Their orders" />
      {dialog}
    </Page>
  );
}

export default function Customers({ rest = [] }) {
  const info = usePolarInfo();
  if (rest[0]) return <PolarGate info={info}><CustomerDetail key={rest[0]} id={rest[0]} /></PolarGate>;
  return (
    <Page title="Customers" subtitle="The people who pay, as Polar knows them. Each is linked to their Taskeni account.">
      <PolarGate info={info}>
        <CustomerList />
      </PolarGate>
    </Page>
  );
}
