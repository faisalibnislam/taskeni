/*
 * Admin → Billing → Products & prices: plan prices (monthly and yearly, per member), the Pro
 * trial, and AI credit packs. Each edit shows the margin on cost live; anything under cost +
 * MIN_MARKUP is refused unless the admin turns on the override. Saving pushes to Polar.
 */
import { useMemo, useState } from 'react';
import { useAction, useMutation, useQuery } from 'convex/react';
import { api } from '../../../convex/_generated/api';
import { DS } from '@/ds';
import { costPerPaidUser, markupAt, PLANS, topupMarkup } from '@/shared/plans';
import { Card, Facts, Grid, Loading, Note, Page, Pill, Table, fmtAgo, fmtPct, fmtUsd, useConfirm, useRun, useToast } from '../ui';

const num = (s) => (s === '' || s === null || s === undefined ? NaN : Number(s));

function Margin({ value, min }) {
  if (!Number.isFinite(value)) return <Pill>—</Pill>;
  return <Pill tone={value >= min ? 'green' : 'red'}>{fmtPct(value)} margin</Pill>;
}

function Synced({ at, error, exists }) {
  if (error) return <Pill tone="red">Polar: {error.length > 60 ? error.slice(0, 60) + '…' : error}</Pill>;
  if (at) return <Pill tone="green">In Polar · {fmtAgo(at)}</Pill>;
  return exists ? <Pill tone="green">In Polar</Pill> : <Pill tone="amber">Not in Polar yet</Pill>;
}

export default function Catalog() {
  const data = useQuery(api.admin.catalog.get, {});
  const pushAll = useAction(api.admin.catalog.pushAll);
  const run = useRun();
  const toast = useToast();
  const [busy, setBusy] = useState(false);
  const pushEverything = async () => {
    setBusy(true);
    const r = await run(() => pushAll({}), { fail: 'Couldn’t push to Polar' });
    setBusy(false);
    if (r) toast(r.failed ? { title: `${r.pushed} pushed, ${r.failed} failed`, description: 'The failed ones show the reason below.', tone: 'error' } : { title: `All ${r.pushed} in sync with Polar`, tone: 'success' });
  };

  if (data === undefined) return <Page title="Products & prices"><Loading /></Page>;
  return (
    <Page
      title="Products & prices"
      subtitle={`What Taskeni sells and for how much. Prices under cost + ${Math.round(data.minMarkup * 100)}% are refused unless you override.`}
      actions={(
        <DS.Button
          variant="secondary"
          size="sm"
          iconLeft="repeat"
          loading={busy}
          disabled={!data.polarConnected}
          onClick={pushEverything}
        >
          Push all to Polar
        </DS.Button>
      )}
    >
      {!data.polarConnected ? <Note tone="warning">Polar isn’t connected on this server (no POLAR_ACCESS_TOKEN). Prices save, but nothing reaches Polar.</Note> : null}
      <Note>
        New prices apply to new checkouts right away (the pricing page updates within a few minutes). People already subscribed keep their price until you change their subscription in Polar; the Terms promise 30 days’ notice before a price change reaches an existing customer. Comparison pages, help articles and blog posts mention prices in their text, so update that copy too.
      </Note>
      <Grid min={340}>
        {data.plans.map((p) => <PlanEditor key={p.key} plan={p} min={data.minMarkup} />)}
      </Grid>
      <Packs packs={data.packs} min={data.minMarkup} creditUsd={data.creditUsd} />
    </Page>
  );
}

function PlanEditor({ plan, min }) {
  const save = useMutation(api.admin.catalog.savePlan);
  const run = useRun();
  const [ask, dialog] = useConfirm();
  const [monthly, setMonthly] = useState(String(plan.priceMonthly));
  const [yearly, setYearly] = useState(String(plan.priceYearly));
  const [trial, setTrial] = useState(String(plan.trialDays));
  const [override, setOverride] = useState(false);
  const def = PLANS[plan.key];
  const m = num(monthly);
  const y = num(yearly);
  const t = num(trial);
  const mMargin = Number.isFinite(m) ? markupAt(def, m, 1) : NaN;
  const yMargin = Number.isFinite(y) ? markupAt(def, y, 12) : NaN;
  const below = (Number.isFinite(mMargin) && mMargin < min) || (Number.isFinite(yMargin) && yMargin < min);
  const dirty = m !== plan.priceMonthly || y !== plan.priceYearly || t !== plan.trialDays;
  const valid = Number.isFinite(m) && m > 0 && Number.isFinite(y) && y > 0 && Number.isInteger(t) && t >= 0;
  const cost = useMemo(() => costPerPaidUser(def), [def]);

  const submit = () => ask({
    title: `Change ${plan.name} prices?`,
    description: `New checkouts: ${fmtUsd(m)} a month billed monthly, ${fmtUsd(y)} a month billed yearly (${fmtUsd(y * 12)} a year)${plan.key === 'pro' ? `, ${t}-day trial` : ''}. Existing subscribers keep their price.${below ? ' This is below your minimum margin.' : ''}`,
    confirmLabel: 'Save and push to Polar',
    danger: below,
    onConfirm: () => run(() => save({ key: plan.key, priceMonthly: m, priceYearly: y, trialDays: t, override }), { ok: `${plan.name} prices saved`, fail: 'Couldn’t save' }),
  });

  return (
    <Card
      title={plan.name}
      description={`Cost per member a month: ${fmtUsd(plan.costPerMember)} (Keni AI allowance ${fmtUsd(cost.ai)}, hosting and email ${fmtUsd(cost.convex + cost.vercel + cost.email)}, free users and fixed costs ${fmtUsd(cost.freeShare + cost.fixed)}${cost.extras ? `, support ${fmtUsd(cost.extras)}` : ''}).`}
      actions={<Synced at={plan.polarSyncedAt} error={plan.polarError} exists={!!(plan.polarMonth && plan.polarYear)} />}
    >
      <div style={{ display: 'grid', gridTemplateColumns: 'repeat(2, minmax(0, 1fr))', gap: 12 }}>
        <label style={{ display: 'flex', flexDirection: 'column', gap: 6, font: 'var(--type-meta)', color: 'var(--text-secondary)' }}>
          Monthly, per member
          <DS.Input value={monthly} onChange={(e) => setMonthly(e.target.value)} inputMode="decimal" />
          <span style={{ display: 'flex', gap: 6, flexWrap: 'wrap', alignItems: 'center' }}><Margin value={mMargin} min={min} /> floor {fmtUsd(plan.floorMonthly)}</span>
        </label>
        <label style={{ display: 'flex', flexDirection: 'column', gap: 6, font: 'var(--type-meta)', color: 'var(--text-secondary)' }}>
          Yearly, per member a month
          <DS.Input value={yearly} onChange={(e) => setYearly(e.target.value)} inputMode="decimal" />
          <span style={{ display: 'flex', gap: 6, flexWrap: 'wrap', alignItems: 'center' }}><Margin value={yMargin} min={min} /> floor {fmtUsd(plan.floorYearly)}</span>
        </label>
        {plan.key === 'pro' ? (
          <label style={{ display: 'flex', flexDirection: 'column', gap: 6, font: 'var(--type-meta)', color: 'var(--text-secondary)' }}>
            Free trial, days (0 = none)
            <DS.Input value={trial} onChange={(e) => setTrial(e.target.value)} inputMode="numeric" />
          </label>
        ) : null}
      </div>
      {Number.isFinite(y) && y > 0 ? (
        <p style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)', margin: '10px 0 0' }}>
          Yearly is {fmtUsd(y * 12)} per member a year
          {Number.isFinite(m) && m > 0 && y !== m ? `, ${Math.abs(Math.round((1 - y / m) * 100))}% ${y < m ? 'less' : 'more'} than monthly` : ''}.
          {Number.isFinite(m) && m > 0 && y > m ? ' Yearly usually costs less than monthly.' : ''}
        </p>
      ) : null}
      {below ? (
        <div style={{ marginTop: 12 }}>
          <DS.Switch label={`Save below cost + ${Math.round(min * 100)}% anyway`} checked={override} onChange={(e) => setOverride(e.target.checked)} />
        </div>
      ) : null}
      <div style={{ display: 'flex', gap: 8, alignItems: 'center', marginTop: 14, flexWrap: 'wrap' }}>
        <DS.Button variant="primary" size="sm" disabled={!dirty || !valid || (below && !override)} onClick={submit}>Save</DS.Button>
        {dirty ? <DS.Button variant="subtle" size="sm" onClick={() => { setMonthly(String(plan.priceMonthly)); setYearly(String(plan.priceYearly)); setTrial(String(plan.trialDays)); setOverride(false); }}>Reset</DS.Button> : null}
        {plan.updatedAt ? <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>Last changed {fmtAgo(plan.updatedAt)}{plan.updatedBy ? ` by ${plan.updatedBy}` : ''}</span> : <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>Using the defaults from the code</span>}
      </div>
      {plan.marginOverride ? <div style={{ marginTop: 10 }}><Pill tone="amber">Saved below the minimum margin on purpose</Pill></div> : null}
      <div style={{ marginTop: 14 }}>
        <Facts items={[['Polar monthly product', plan.polarMonth || 'not created'], ['Polar yearly product', plan.polarYear || 'not created']]} />
      </div>
      {dialog}
    </Card>
  );
}

function Packs({ packs, min, creditUsd }) {
  const save = useMutation(api.admin.catalog.savePack);
  const run = useRun();
  const [ask, dialog] = useConfirm();
  const [editing, setEditing] = useState(null); // { key?, credits, priceUsd, active, override }

  const margin = editing ? topupMarkup({ credits: num(editing.credits), priceUsd: num(editing.priceUsd) }) : NaN;
  const below = Number.isFinite(margin) && margin < min;

  const submit = () => {
    const body = { credits: num(editing.credits), priceUsd: num(editing.priceUsd), active: editing.active, override: !!editing.override, ...(editing.key ? { key: editing.key } : {}) };
    ask({
      title: editing.key ? 'Save this pack?' : 'Add this pack?',
      description: `${body.credits.toLocaleString()} credits for ${fmtUsd(body.priceUsd)}${body.active ? '' : ', withdrawn from sale'}. Gemini cost ${fmtUsd(body.credits * creditUsd)}.${below ? ' This is below your minimum margin.' : ''}`,
      confirmLabel: 'Save and push to Polar',
      danger: below,
      onConfirm: async () => { const r = await run(() => save(body), { ok: 'Pack saved', fail: 'Couldn’t save the pack' }); if (r !== undefined) setEditing(null); },
    });
  };

  return (
    <Card
      title="Keni AI credit packs"
      description={`Bought on any plan, used after the monthly allowance, never expire. One credit is ${fmtUsd(creditUsd, 4)} of Gemini cost.`}
      actions={<DS.Button variant="secondary" size="sm" iconLeft="plus" onClick={() => setEditing({ credits: '', priceUsd: '', active: true })}>Add pack</DS.Button>}
      padded={false}
    >
      <Table
        columns={[
          { key: 'credits', label: 'Credits', render: (p) => p.credits.toLocaleString() },
          { key: 'price', label: 'Price', render: (p) => fmtUsd(p.priceUsd) },
          { key: 'cost', label: 'Gemini cost', render: (p) => fmtUsd(p.geminiCost) },
          { key: 'margin', label: 'Margin', render: (p) => <Margin value={p.margin} min={min} /> },
          { key: 'state', label: 'On sale', render: (p) => (p.active ? <Pill tone="green">On sale</Pill> : <Pill>Withdrawn</Pill>) },
          { key: 'polar', label: 'Polar', render: (p) => <Synced at={p.polarSyncedAt} error={p.polarError} exists={!!p.polarProduct} /> },
          { key: 'edit', label: '', align: 'right', render: (p) => <DS.Button variant="subtle" size="sm" onClick={() => setEditing({ key: p.key, credits: String(p.credits), priceUsd: String(p.priceUsd), active: p.active })}>Edit</DS.Button> },
        ]}
        rows={packs.map((p) => ({ ...p, _key: p.key }))}
      />
      {editing ? (
        <div style={{ padding: 18, borderTop: '1px solid var(--border-subtle)', display: 'flex', flexDirection: 'column', gap: 12 }}>
          <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(160px, 1fr))', gap: 12 }}>
            <label style={{ display: 'flex', flexDirection: 'column', gap: 6, font: 'var(--type-meta)', color: 'var(--text-secondary)' }}>
              Credits{editing.key ? ' (fixed once on sale)' : ''}
              <DS.Input value={editing.credits} disabled={!!editing.key} onChange={(e) => setEditing({ ...editing, credits: e.target.value })} inputMode="numeric" />
            </label>
            <label style={{ display: 'flex', flexDirection: 'column', gap: 6, font: 'var(--type-meta)', color: 'var(--text-secondary)' }}>
              Price, USD
              <DS.Input value={editing.priceUsd} onChange={(e) => setEditing({ ...editing, priceUsd: e.target.value })} inputMode="decimal" />
            </label>
          </div>
          <div style={{ display: 'flex', gap: 10, alignItems: 'center', flexWrap: 'wrap' }}>
            <Margin value={margin} min={min} />
            {Number.isFinite(num(editing.credits)) ? <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>Gemini cost {fmtUsd(num(editing.credits) * creditUsd)}</span> : null}
          </div>
          <DS.Switch label="On sale" checked={editing.active} onChange={(e) => setEditing({ ...editing, active: e.target.checked })} />
          {below ? <DS.Switch label={`Save below cost + ${Math.round(min * 100)}% anyway`} checked={!!editing.override} onChange={(e) => setEditing({ ...editing, override: e.target.checked })} /> : null}
          <div style={{ display: 'flex', gap: 8 }}>
            <DS.Button variant="primary" size="sm" disabled={!(num(editing.credits) > 0 && num(editing.priceUsd) > 0) || (below && !editing.override)} onClick={submit}>{editing.key ? 'Save pack' : 'Add pack'}</DS.Button>
            <DS.Button variant="subtle" size="sm" onClick={() => setEditing(null)}>Cancel</DS.Button>
          </div>
        </div>
      ) : null}
      {dialog}
    </Card>
  );
}

