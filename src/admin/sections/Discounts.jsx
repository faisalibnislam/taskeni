/*
 * Admin → Billing → Discount codes: Polar discounts, read live; create (percentage or fixed USD,
 * once / forever / for some months, optional code, limits, dates, products) and delete.
 */
import { useState } from 'react';
import { useAction } from 'convex/react';
import { api } from '../../../convex/_generated/api';
import { DS } from '@/ds';
import { Loading, Page, Pill, SearchBox, Table, Card, fmtCents, fmtDate, useConfirm, useRun } from '../ui';
import { LiveError, Pager, PolarGate, RefreshButton, useDebounced, useLive, usePolarInfo } from './Subscriptions';

const offLabel = (d) => (d.type === 'percentage' ? `${(d.basisPoints ?? 0) / 100}% off` : `${fmtCents(d.amount ?? 0)} off`);
const durationLabel = (d) => (d.duration === 'repeating' ? `${d.durationInMonths} month${d.durationInMonths === 1 ? '' : 's'}` : d.duration === 'forever' ? 'Forever' : 'Once');

/* ───────── create ───────── */

const EMPTY = { name: '', code: '', type: 'percentage', value: '', duration: 'once', months: '3', max: '', starts: '', ends: '', products: [] };

function validate(f) {
  const e = {};
  if (!f.name.trim()) e.name = 'Give it a name.';
  if (f.code && !/^[A-Z0-9]{3,64}$/.test(f.code)) e.code = '3 to 64 letters and digits.';
  const n = Number(f.value);
  if (f.type === 'percentage') {
    if (!f.value || !Number.isFinite(n) || n <= 0 || n > 100 || !/^\d+(\.\d{1,2})?$/.test(f.value)) e.value = 'A percentage from 0.01 to 100.';
  } else if (!f.value || !/^\d+(\.\d{1,2})?$/.test(f.value) || n <= 0) e.value = 'Dollars and cents, like 5 or 4.99.';
  if (f.duration === 'repeating' && (!/^\d+$/.test(f.months) || Number(f.months) < 1 || Number(f.months) > 999)) e.months = '1 to 999 months.';
  if (f.max && (!/^\d+$/.test(f.max) || Number(f.max) < 1)) e.max = 'A whole number, at least 1.';
  if (f.starts && f.ends && f.ends < f.starts) e.ends = 'Ends before it starts.';
  return e;
}

function CreateDialog({ open, onClose, onCreated, products }) {
  const create = useAction(api.admin.polar.createDiscount);
  const run = useRun();
  const [f, setF] = useState(EMPTY);
  const [busy, setBusy] = useState(false);
  const [tried, setTried] = useState(false);
  const set = (k) => (val) => setF((x) => ({ ...x, [k]: val }));
  const errors = validate(f);
  const shown = tried ? errors : {};
  const close = () => { if (!busy) { setF(EMPTY); setTried(false); onClose(); } };

  const submit = async () => {
    setTried(true);
    if (Object.keys(errors).length) return;
    setBusy(true);
    const args = {
      name: f.name.trim(),
      ...(f.code ? { code: f.code } : {}),
      type: f.type,
      ...(f.type === 'percentage' ? { percent: Number(f.value) } : { amountCents: Math.round(Number(f.value) * 100) }),
      duration: f.duration,
      ...(f.duration === 'repeating' ? { months: Number(f.months) } : {}),
      ...(f.max ? { maxRedemptions: Number(f.max) } : {}),
      ...(f.starts ? { startsAt: Date.parse(`${f.starts}T00:00:00Z`) } : {}),
      ...(f.ends ? { endsAt: Date.parse(`${f.ends}T23:59:59Z`) } : {}),
      ...(f.products.length ? { products: f.products } : {}),
    };
    const r = await run(() => create(args), { ok: `Discount “${args.name}” created`, fail: 'Couldn’t create the discount' });
    setBusy(false);
    if (r) { setF(EMPTY); setTried(false); onCreated(r); }
  };

  return (
    <DS.Dialog
      open={open}
      onClose={close}
      width={560}
      title="New discount"
      description="Customers enter the code at checkout. It’s created in Polar straight away."
      footer={(
        <>
          <DS.Button variant="subtle" disabled={busy} onClick={close}>Cancel</DS.Button>
          <DS.Button variant="primary" loading={busy} onClick={submit}>Create discount</DS.Button>
        </>
      )}
    >
      <div style={{ display: 'flex', flexDirection: 'column', gap: 12, marginTop: 4 }}>
        <DS.Input label="Name" required value={f.name} onChange={(e) => set('name')(e.target.value)} placeholder="Launch week" error={shown.name} hint="Shown to the customer on the checkout and invoice." />
        <DS.Input
          label="Code"
          value={f.code}
          onChange={(e) => set('code')(e.target.value.toUpperCase().replace(/[^A-Z0-9]/g, ''))}
          placeholder="LAUNCH25"
          error={shown.code}
          hint="Letters and digits. Leave empty for a discount that can only be applied through the API."
        />
        <div>
          <div style={{ font: 'var(--type-label)', color: 'var(--text-secondary)', marginBottom: 6 }}>Type</div>
          <DS.SegmentedControl options={[{ value: 'percentage', label: 'Percentage' }, { value: 'fixed', label: 'Fixed amount' }]} value={f.type} onChange={(v) => setF((x) => ({ ...x, type: v, value: '' }))} />
        </div>
        <div style={{ display: 'flex', gap: 12, flexWrap: 'wrap' }}>
          <div style={{ flex: '1 1 160px' }}>
            <DS.Input label={f.type === 'percentage' ? 'Percent off' : 'Amount off (USD)'} required value={f.value} onChange={(e) => set('value')(e.target.value.trim())} inputMode="decimal" suffix={f.type === 'percentage' ? '%' : 'USD'} error={shown.value} />
          </div>
          <div style={{ flex: '1 1 200px' }}>
            <DS.Select
              label="Applies"
              options={[{ value: 'once', label: 'Once (first payment)' }, { value: 'forever', label: 'Forever' }, { value: 'repeating', label: 'For a number of months' }]}
              value={f.duration}
              onChange={set('duration')}
            />
          </div>
        </div>
        {f.duration === 'repeating' ? (
          <DS.Input label="Months" value={f.months} onChange={(e) => set('months')(e.target.value.trim())} inputMode="numeric" error={shown.months} hint="Counted in months, also on yearly plans: 24 covers two yearly payments." />
        ) : null}
        <DS.Input label="Maximum redemptions" value={f.max} onChange={(e) => set('max')(e.target.value.trim())} inputMode="numeric" placeholder="No limit" error={shown.max} />
        <div style={{ display: 'flex', gap: 12, flexWrap: 'wrap' }}>
          <div style={{ flex: '1 1 160px' }}><DS.Input label="Starts (UTC)" type="date" value={f.starts} onChange={(e) => set('starts')(e.target.value)} /></div>
          <div style={{ flex: '1 1 160px' }}><DS.Input label="Ends (UTC, end of day)" type="date" value={f.ends} onChange={(e) => set('ends')(e.target.value)} error={shown.ends} /></div>
        </div>
        <div>
          <div style={{ font: 'var(--type-label)', color: 'var(--text-secondary)', marginBottom: 6 }}>Only for these products</div>
          <DS.MultiSelect
            options={(products || []).map((p) => ({ value: p.id, label: `${p.label}${p.active ? '' : ' (withdrawn)'}` }))}
            value={f.products}
            onChange={set('products')}
            placeholder="Every product"
          />
        </div>
      </div>
    </DS.Dialog>
  );
}

/* ───────── list ───────── */

function DiscountList({ products }) {
  const [page, setPage] = useState(1);
  const [search, setSearch] = useState('');
  const query = useDebounced(search.trim());
  const live = useLive(api.admin.polar.listDiscounts, { page, ...(query ? { query } : {}) });
  const del = useAction(api.admin.polar.deleteDiscount);
  const run = useRun();
  const [ask, dialog] = useConfirm();
  const [creating, setCreating] = useState(false);
  const productName = (id, fallback) => products?.find((p) => p.id === id)?.label || fallback;

  const remove = (d) => ask({
    title: `Delete ${d.code ? `the code ${d.code}` : `“${d.name}”`}?`,
    description: `It can’t be used for new checkouts after this. It has been used ${d.redemptions} time${d.redemptions === 1 ? '' : 's'}. This can’t be undone.`,
    confirmLabel: 'Delete discount',
    danger: true,
    onConfirm: async () => {
      const r = await run(() => del({ id: d.id }), { ok: 'Discount deleted', fail: 'Couldn’t delete the discount' });
      if (r !== undefined) live.reload();
    },
  });

  const columns = [
    { key: 'name', label: 'Discount', render: (d) => <div><div style={{ fontWeight: 500 }}>{d.code ? <code>{d.code}</code> : <span style={{ color: 'var(--text-tertiary)' }}>No code (API only)</span>}</div><div style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{d.name}</div></div> },
    { key: 'off', label: 'Off', render: (d) => <Pill tone={d.type === 'percentage' ? 'lavender' : 'blue'}>{offLabel(d)}</Pill> },
    { key: 'duration', label: 'Applies', render: durationLabel },
    { key: 'used', label: 'Used', align: 'right', render: (d) => `${d.redemptions}${d.maxRedemptions ? ` / ${d.maxRedemptions}` : ''}` },
    { key: 'products', label: 'Products', render: (d) => (d.products.length ? d.products.map((p) => productName(p.id, p.name)).join(', ') : <span style={{ color: 'var(--text-tertiary)' }}>All</span>) },
    { key: 'dates', label: 'Valid', render: (d) => (d.startsAt || d.endsAt ? <span style={{ whiteSpace: 'nowrap' }}>{d.startsAt ? fmtDate(d.startsAt) : 'Now'} – {d.endsAt ? fmtDate(d.endsAt) : 'no end'}</span> : 'Always') },
    { key: 'created', label: 'Created', render: (d) => <span style={{ whiteSpace: 'nowrap' }}>{fmtDate(d.createdAt)}</span> },
    { key: 'x', label: '', align: 'right', render: (d) => <DS.Button size="sm" variant="subtle" iconLeft="trash" onClick={() => remove(d)} aria-label={`Delete ${d.code || d.name}`}>Delete</DS.Button> },
  ];

  return (
    <>
      <Card
        title="Discounts"
        padded={false}
        actions={(
          <>
            <RefreshButton onClick={live.reload} loading={live.loading && !!live.data} />
            <DS.Button size="sm" variant="primary" iconLeft="plus" onClick={() => setCreating(true)}>New discount</DS.Button>
          </>
        )}
      >
        <div style={{ padding: '0 6px 12px' }}>
          <div style={{ padding: '0 12px 10px' }}><SearchBox value={search} onChange={(v) => { setSearch(v); setPage(1); }} placeholder="Search by name" /></div>
          <LiveError error={live.error} onRetry={live.reload} />
          {live.loading && !live.data ? <div style={{ padding: '0 12px' }}><Loading /></div> : (
            <Table columns={columns} rows={live.data?.items || []} empty={query ? `No discounts named like “${query}”.` : 'No discounts yet.'} />
          )}
          <Pager data={live.data} page={page} onPage={setPage} />
        </div>
      </Card>
      <CreateDialog open={creating} onClose={() => setCreating(false)} onCreated={() => { setCreating(false); setPage(1); live.reload(); }} products={products} />
      {dialog}
    </>
  );
}

export default function Discounts() {
  const info = usePolarInfo();
  return (
    <Page title="Discount codes" subtitle="Codes customers can enter at checkout, managed in Polar.">
      <PolarGate info={info}>
        <DiscountList products={info?.products} />
      </PolarGate>
    </Page>
  );
}
