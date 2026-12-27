/*
 * Admin → Dashboard: users, workspaces, subscriptions, trials and AI use at a glance
 * (convex/admin/metrics.ts `overview`), plus revenue per month straight from Polar (`revenue`).
 * Money from `overview` is an estimate: plan × seats × today's list price. Charts are small
 * inline SVGs on the Pastel tokens, so they follow light and dark mode.
 */
import { useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react';
import { useAction, useQuery } from 'convex/react';
import { api } from '../../../convex/_generated/api';
import { DS } from '@/ds';
import { AdminLink, Card, Grid, Loading, Note, Page, Pill, Stat, Table, errorText, fmtNum, fmtPct, fmtUsd, useMinute } from '../ui';

const MARK = 'var(--tint-blue-fg)';
const MARK_SOFT = 'var(--tint-blue-dot)';
const TIER_LABEL = { free: 'Free', trial: 'In trial', comped: 'Paid plan, no subscription', pro: 'Pro', business: 'Business' };
const TIER_TONE = { free: 'gray', trial: 'blue', comped: 'lavender', pro: 'green', business: 'amber' };
const PLAN_LABEL = { pro: 'Pro', business: 'Business' };
const INTERVAL_LABEL = { month: 'monthly', year: 'yearly' };

const tab = (s) => <span style={{ fontVariantNumeric: 'tabular-nums' }}>{s}</span>;
/** Gemini cost: fractions of a cent stay visible. */
const fmtCost = (n) => (n > 0 && n < 1 ? fmtUsd(n, 4) : fmtUsd(n, 2));
const atLeast = (capped, s) => (capped ? `≥ ${s}` : s);
const usdShort = (n) => (Math.abs(n) >= 10_000 ? `$${(n / 1000).toLocaleString(undefined, { maximumFractionDigits: 1 })}k` : fmtUsd(n, n % 1 ? 2 : 0));
const fmtCredits = (n) => (n === null || n === undefined ? '—' : Number(n).toLocaleString(undefined, { maximumFractionDigits: n < 10 ? 2 : 0 }));

/* ───────── charts ───────── */

function useWidth() {
  const ref = useRef(null);
  const [width, setWidth] = useState(0);
  useLayoutEffect(() => {
    const el = ref.current;
    if (!el) return undefined;
    setWidth(el.clientWidth);
    const ro = new ResizeObserver(([e]) => setWidth(Math.round(e.contentRect.width)));
    ro.observe(el);
    return () => ro.disconnect();
  }, []);
  return [ref, width];
}

/** Round axis steps (1, 2, 5 × 10ⁿ; whole numbers when `integer`) up to at least `max`. */
function ticksFor(max, integer, count = 4) {
  if (!(max > 0)) return [0, 1];
  const raw = max / count;
  const pow = 10 ** Math.floor(Math.log10(raw));
  let step = [1, 2, 5, 10].map((m) => m * pow).find((s) => s >= raw) ?? 10 * pow;
  if (integer) step = Math.max(1, step);
  const ticks = [];
  for (let v = 0; v < max + step * 0.999; v += step) ticks.push(Math.round(v * 1e6) / 1e6);
  return ticks;
}

/**
 * One-series column chart. data: [{ key, label, value, tip: [[k, v], …] }]. Hover or focus a
 * column for its tooltip; `labelEvery` thins the x labels.
 */
function Columns({ data, height = 160, format = fmtNum, labelEvery = 1, integer = false, title }) {
  const [ref, width] = useWidth();
  const [hover, setHover] = useState(null);
  const left = 40;
  const bottom = 22;
  const top = 8;
  const plotH = height - bottom - top;
  const plotW = Math.max(0, width - left - 4);
  const ticks = ticksFor(Math.max(...data.map((d) => d.value), 0), integer);
  const max = ticks[ticks.length - 1] || 1;
  const slot = data.length ? plotW / data.length : 0;
  const barW = Math.max(2, Math.min(24, slot * 0.66));
  const y = (v) => top + plotH - (v / max) * plotH;
  const h = hover === null ? null : data[hover];

  return (
    <div ref={ref} style={{ position: 'relative', width: '100%' }}>
      {width > 0 ? (
        <svg width={width} height={height} role="img" aria-label={title} style={{ display: 'block', overflow: 'visible' }} onMouseLeave={() => setHover(null)}>
          {ticks.map((t) => (
            <g key={t}>
              <line x1={left} x2={width} y1={y(t)} y2={y(t)} stroke="var(--border-subtle)" strokeWidth="1" />
              <text x={left - 6} y={y(t)} dy="0.32em" textAnchor="end" style={{ font: 'var(--type-meta)', fontSize: 11, fill: 'var(--text-tertiary)', fontVariantNumeric: 'tabular-nums' }}>{format(t, true)}</text>
            </g>
          ))}
          {data.map((d, i) => {
            const x = left + i * slot + (slot - barW) / 2;
            const yy = y(d.value);
            const bh = top + plotH - yy;
            const r = Math.min(4, barW / 2, bh);
            const path = bh <= 0 ? null : `M${x},${top + plotH} V${yy + r} Q${x},${yy} ${x + r},${yy} H${x + barW - r} Q${x + barW},${yy} ${x + barW},${yy + r} V${top + plotH} Z`;
            // Labels count back from the newest column, so the last one is always labelled.
            const showLabel = (data.length - 1 - i) % labelEvery === 0;
            const isLast = i === data.length - 1;
            return (
              <g key={d.key}>
                {path ? <path d={path} fill={hover === null || hover === i ? MARK : MARK_SOFT} /> : null}
                {showLabel ? (
                  <text x={isLast ? Math.min(width, x + barW / 2 + 6) : left + i * slot + slot / 2} y={height - 6} textAnchor={isLast ? 'end' : 'middle'} style={{ font: 'var(--type-meta)', fontSize: 11, fill: 'var(--text-tertiary)' }}>{d.label}</text>
                ) : null}
                <rect
                  x={left + i * slot}
                  y={top}
                  width={slot}
                  height={plotH}
                  fill="transparent"
                  tabIndex={0}
                  role="img"
                  aria-label={`${d.tipTitle ?? d.label}: ${format(d.value)}`}
                  onMouseEnter={() => setHover(i)}
                  onFocus={() => setHover(i)}
                  onBlur={() => setHover(null)}
                  style={{ outline: 'none' }}
                />
              </g>
            );
          })}
          <line x1={left} x2={width} y1={top + plotH} y2={top + plotH} stroke="var(--border-default)" strokeWidth="1" />
        </svg>
      ) : <div style={{ height }} />}
      {h ? (
        <div
          role="tooltip"
          style={{
            position: 'absolute',
            top: 0,
            left: Math.min(Math.max(0, left + hover * slot + slot / 2 - 80), Math.max(0, width - 160)),
            width: 160,
            pointerEvents: 'none',
            padding: '8px 10px',
            borderRadius: 'var(--radius-lg)',
            background: 'var(--surface-raised)',
            border: '1px solid var(--border-default)',
            boxShadow: 'var(--shadow-md, var(--shadow-xs))',
            font: 'var(--type-meta)',
            color: 'var(--text-secondary)',
          }}
        >
          <div style={{ color: 'var(--text-primary)', fontWeight: 600, marginBottom: 2 }}>{h.tipTitle ?? h.label}</div>
          {(h.tip ?? [['Value', format(h.value)]]).map(([k, val]) => (
            <div key={k} style={{ display: 'flex', justifyContent: 'space-between', gap: 8 }}>
              <span>{k}</span>
              <span style={{ color: 'var(--text-primary)', fontVariantNumeric: 'tabular-nums' }}>{val}</span>
            </div>
          ))}
        </div>
      ) : null}
    </div>
  );
}

/** Horizontal bars with the label above and the value at the tip. rows: [{ key, label, value, detail }]. */
function Bars({ rows, format = fmtNum }) {
  const max = Math.max(1, ...rows.map((r) => r.value));
  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
      {rows.map((r) => (
        <div key={r.key} title={r.detail ? `${r.label}: ${r.detail}` : undefined}>
          <div style={{ display: 'flex', justifyContent: 'space-between', gap: 8, font: 'var(--type-body-sm)', color: 'var(--text-primary)', marginBottom: 4 }}>
            <span>{r.label}</span>
            <span style={{ color: 'var(--text-tertiary)', font: 'var(--type-meta)', fontVariantNumeric: 'tabular-nums', textAlign: 'right' }}>{r.detail}</span>
          </div>
          <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
            <div style={{ flex: 1, minWidth: 0, height: 12, borderLeft: '1px solid var(--border-default)' }}>
              <div style={{ width: `${(r.value / max) * 100}%`, minWidth: r.value > 0 ? 2 : 0, height: '100%', background: MARK, borderRadius: '0 4px 4px 0' }} />
            </div>
            <span style={{ width: 36, textAlign: 'right', font: 'var(--type-body-sm)', color: 'var(--text-primary)', fontVariantNumeric: 'tabular-nums' }}>{format(r.value)}</span>
          </div>
        </div>
      ))}
    </div>
  );
}

/** A card holding a chart with a table twin (same rows), switched in the card's corner. */
function ChartCard({ title, description, chart, columns, rows, footer }) {
  const [view, setView] = useState('chart');
  return (
    <Card
      title={title}
      description={description}
      actions={columns ? <DS.SegmentedControl size="sm" value={view} onChange={setView} options={[{ value: 'chart', label: 'Chart' }, { value: 'table', label: 'Table' }]} /> : null}
    >
      {view === 'chart' || !columns ? chart : <Table columns={columns} rows={rows} />}
      {footer ? <div style={{ marginTop: 12 }}>{footer}</div> : null}
    </Card>
  );
}

/* ───────── revenue from Polar ───────── */

function Revenue() {
  const revenue = useAction(api.admin.metrics.revenue);
  const [state, setState] = useState(null);
  useEffect(() => {
    let live = true;
    revenue({}).then((r) => live && setState(r), (err) => live && setState({ ok: false, reason: errorText(err) }));
    return () => { live = false; };
  }, [revenue]);

  const months = useMemo(() => (state?.ok ? state.months.map((m) => {
    const d = new Date(`${m.month}-01T00:00:00Z`);
    const label = d.toLocaleDateString(undefined, { month: 'short', timeZone: 'UTC' });
    const full = d.toLocaleDateString(undefined, { month: 'long', year: 'numeric', timeZone: 'UTC' });
    return {
      ...m,
      key: m.month,
      label,
      tipTitle: full,
      value: m.revenue,
      tip: [['Revenue', fmtUsd(m.revenue, 2)], ['After fees', fmtUsd(m.netRevenue, 2)], ['Orders', fmtNum(m.orders)], ['MRR', fmtUsd(m.mrr, 2)]],
      _key: m.month,
      monthName: full,
    };
  }) : []), [state]);

  if (state === null) return <Card title="Revenue per month" description="From Polar"><Loading label="Asking Polar" /></Card>;
  if (!state.ok) return <Card title="Revenue per month" description="From Polar"><Note>Revenue history isn’t available right now: {state.reason}</Note></Card>;
  const last = months[months.length - 1];
  const total = months.reduce((s, m) => s + m.revenue, 0);
  return (
    <ChartCard
      title="Revenue per month"
      description={`From Polar, last 12 months: ${fmtUsd(total, 2)} in all.${last ? ` Polar’s MRR now: ${fmtUsd(last.mrr, 2)}, ${fmtNum(last.activeSubscriptions)} active subscriptions.` : ''}`}
      chart={total > 0 ? <Columns title="Revenue per month" data={months} format={(v) => usdShort(v)} labelEvery={months.length > 8 ? 2 : 1} /> : <Note>No revenue in Polar yet.</Note>}
      columns={[
        { key: 'monthName', label: 'Month' },
        { key: 'revenue', label: 'Revenue', align: 'right', render: (r) => tab(fmtUsd(r.revenue, 2)) },
        { key: 'netRevenue', label: 'After fees', align: 'right', render: (r) => tab(fmtUsd(r.netRevenue, 2)) },
        { key: 'orders', label: 'Orders', align: 'right', render: (r) => tab(fmtNum(r.orders)) },
        { key: 'mrr', label: 'MRR', align: 'right', render: (r) => tab(fmtUsd(r.mrr, 2)) },
      ]}
      rows={[...months].reverse()}
    />
  );
}

/* ───────── page ───────── */

export default function Dashboard() {
  const now = useMinute();
  const [tzOffset] = useState(() => new Date().getTimezoneOffset());
  const o = useQuery(api.admin.metrics.overview, { now, tzOffset });

  const signups = useMemo(() => (o ? o.signups.map((d) => {
    const date = new Date(d.start);
    return {
      key: d.start,
      _key: d.start,
      label: date.toLocaleDateString(undefined, { month: 'short', day: 'numeric' }),
      tipTitle: date.toLocaleDateString(undefined, { weekday: 'short', month: 'short', day: 'numeric' }),
      value: d.count,
      tip: [['Signups', fmtNum(d.count)]],
    };
  }) : []), [o]);

  if (o === undefined) return <Page title="Dashboard"><Loading /></Page>;
  const { users, workspaces: w, trials, ai, capped } = o;
  const anyCapped = Object.values(capped).some(Boolean);
  const projectedCost = ai.cost / ai.monthElapsed;
  const monthName = new Date(`${ai.month}-01T00:00:00Z`).toLocaleDateString(undefined, { month: 'long', year: 'numeric', timeZone: 'UTC' });
  const tiers = ai.tiers.filter((t) => t.tier !== 'comped' || t.workspaces > 0 || w.comped > 0);
  const paidTiers = ai.tiers.filter((t) => t.tier === 'pro' || t.tier === 'business');
  const paidRevenue = paidTiers.reduce((s, t) => s + t.revenue, 0);
  const paidCost = paidTiers.reduce((s, t) => s + t.cost, 0);

  return (
    <Page title="Dashboard" subtitle="Live from the database. Money here is estimated from each subscription’s plan, seats and today’s prices; Polar’s own figures are under Revenue per month.">
      {anyCapped ? (
        <Note tone="warning">
          Some counts stopped early to stay inside one query’s read limit, so they’re shown as “≥”
          ({Object.entries(capped).filter(([, c]) => c).map(([k]) => k).join(', ')}).
        </Note>
      ) : null}

      <Grid min={190}>
        <Stat label="Users" value={atLeast(capped.users, fmtNum(users.total))} hint={users.suspended ? `${fmtNum(users.suspended)} suspended` : 'Not counting deleted accounts'} />
        <Stat label="Signups, last 7 days" value={atLeast(!o.signupsComplete, fmtNum(users.new7d))} hint={`${atLeast(!o.signupsComplete, fmtNum(users.new30d))} in 30 days`} />
        <Stat label="Active users, last 7 days" value={atLeast(capped.sessions, fmtNum(users.active7d))} hint="Signed in or renewed a session (approx.)" />
        <Stat label="Workspaces" value={atLeast(capped.workspaces, fmtNum(w.total))} hint={w.comped ? `${fmtNum(w.comped)} on a paid plan without a subscription` : undefined} />
        <Stat label="Paying workspaces" value={fmtNum(w.paying)} hint={`${fmtNum(w.active + w.pastDue)} paid · ${fmtNum(w.trialing)} in trial`} />
        <Stat label="MRR (estimate)" value={fmtUsd(w.mrr, 0)} hint={`ARR ${fmtUsd(w.arr, 0)} · trials not included`} />
        <Stat label="In trial" value={fmtUsd(w.trialMrr, 0)} hint={`A month, if ${fmtNum(w.trialing)} ${w.trialing === 1 ? 'trial converts' : 'trials convert'}`} />
        <Stat
          label="Past due"
          value={fmtNum(w.pastDue)}
          hint={w.pastDue ? <Pill tone="amber">{fmtUsd(w.pastDueMrr, 0)} a month at risk</Pill> : 'No failed payments'}
        />
      </Grid>
      {w.cancelling ? (
        <Note>{fmtNum(w.cancelling)} paid {w.cancelling === 1 ? 'workspace is' : 'workspaces are'} set to cancel at the end of the period ({fmtUsd(w.cancellingMrr, 0)} of the MRR).</Note>
      ) : null}

      <Grid min={320} gap={16}>
        <ChartCard
          title="Signups per day"
          description={`Last 30 days, by your local day${o.signupsComplete ? '' : ' (at least: the count stopped early)'}. ${fmtNum(users.new30d)} in all.`}
          chart={<Columns title="Signups per day, last 30 days" data={signups} labelEvery={7} integer />}
          columns={[{ key: 'tipTitle', label: 'Day' }, { key: 'value', label: 'Signups', align: 'right', render: (r) => tab(fmtNum(r.value)) }]}
          rows={[...signups].reverse()}
        />
        <Card title="Paying workspaces by plan" description="Bars count paid workspaces; trials, seats and MRR (at today’s price per member) alongside.">
          <Bars
            rows={o.byPlan.map((p) => ({
              key: p.key,
              label: `${PLAN_LABEL[p.plan]} · ${INTERVAL_LABEL[p.interval]}`,
              value: p.paid,
              detail: `${p.trialing ? `${fmtNum(p.trialing)} in trial · ` : ''}${fmtNum(p.seats)} seats · ${fmtUsd(p.mrr, 0)}/mo at ${fmtUsd(p.price)}`,
            }))}
          />
        </Card>
      </Grid>

      <Revenue />

      <Card title="Trials" description={`The ${trials.days}-day Pro trial. Polar doesn’t report when a trial started, so “started” counts trials whose end date minus ${trials.days} days is in the last 30 days.`}>
        <Grid min={180}>
          <Stat label="Running now" value={fmtNum(trials.active)} />
          <Stat label="Started, last 30 days (estimate)" value={fmtNum(trials.started30d)} />
          <Stat
            label="Converted (estimate)"
            value={trials.conversion === null ? '—' : fmtPct(trials.conversion)}
            hint={trials.ended ? `${fmtNum(trials.converted)} of ${fmtNum(trials.ended)} finished trials are paying now` : 'No finished trials yet'}
          />
        </Grid>
      </Card>

      <Card title={`Keni AI this month · ${monthName}`} description={`Credits used and what they cost in Gemini at ${fmtUsd(ai.creditUsd, 4)} a credit. ${fmtPct(ai.monthElapsed)} of the month has passed.`}>
        <div style={{ display: 'flex', flexDirection: 'column', gap: 16 }}>
          <Grid min={180}>
            <Stat label="Credits used" value={atLeast(capped.aiUsage, fmtCredits(ai.credits))} hint={`${fmtNum(ai.calls)} Keni AI calls${ai.declined ? `, ${fmtNum(ai.declined)} turned down` : ''}`} />
            <Stat label="Gemini cost so far" value={fmtCost(ai.cost)} />
            <Stat label="Month at this pace (estimate)" value={fmtCost(projectedCost)} />
            <Stat
              label="Keni AI cost vs paid revenue"
              value={paidRevenue > 0 ? fmtPct(paidCost / paidRevenue) : '—'}
              hint={`${fmtCost(paidCost)} of ${fmtUsd(paidRevenue, 0)} MRR on Pro and Business`}
            />
          </Grid>

          <Table
            columns={[
              { key: 'tier', label: 'Plan', render: (r) => <Pill tone={TIER_TONE[r.tier]}>{TIER_LABEL[r.tier]}</Pill> },
              { key: 'workspaces', label: 'Using Keni AI', align: 'right', render: (r) => tab(fmtNum(r.workspaces)) },
              { key: 'credits', label: 'Credits', align: 'right', render: (r) => tab(fmtCredits(r.credits)) },
              { key: 'cost', label: 'Gemini cost', align: 'right', render: (r) => tab(fmtCost(r.cost)) },
              { key: 'revenue', label: 'Subscription MRR', align: 'right', render: (r) => (r.tier === 'pro' || r.tier === 'business' ? tab(fmtUsd(r.revenue, 0)) : '—') },
              { key: 'costShare', label: 'Keni AI share of MRR', align: 'right', render: (r) => (r.costShare === null ? (r.cost > 0 ? 'Subsidy' : '—') : tab(fmtPct(r.costShare))) },
            ]}
            rows={tiers.map((t) => ({ ...t, _key: t.tier }))}
          />

          <Note>
            Free, trial and no-subscription workspaces pay nothing, so their Keni AI cost is a subsidy. Paid plans
            assume each member uses the whole monthly allowance: {fmtUsd(ai.perSeat.assumedPro, 2)} of Keni AI per Pro
            member and {fmtUsd(ai.perSeat.assumedBusiness, 2)} per Business member, inside a price that must stay
            at least {fmtPct(ai.minMarkup)} over cost.
            {ai.perSeat.actual !== null ? ` So far this month, ${fmtNum(ai.perSeat.seats)} paid seats used ${fmtUsd(ai.perSeat.actual, 2)} each.` : ''}
            {' '}Top-up credit sales aren’t counted in MRR.
          </Note>

          <div>
            <h3 style={{ margin: '0 0 8px', font: 'var(--weight-semibold) var(--text-sm)/1.3 var(--font-core)', color: 'var(--text-primary)' }}>Top workspaces by credits</h3>
            <Table
              empty="No Keni AI use this month yet."
              columns={[
                { key: 'name', label: 'Workspace', render: (r) => <AdminLink to={`/admin/workspaces/${r.cid}`}>{r.name ?? r.cid}</AdminLink> },
                { key: 'tier', label: 'Plan', render: (r) => <Pill tone={TIER_TONE[r.tier]}>{TIER_LABEL[r.tier]}</Pill> },
                { key: 'credits', label: 'Credits', align: 'right', render: (r) => tab(fmtCredits(r.credits)) },
                { key: 'cost', label: 'Gemini cost', align: 'right', render: (r) => tab(fmtCost(r.cost)) },
                { key: 'declined', label: 'Turned down', align: 'right', render: (r) => tab(fmtNum(r.declined ?? 0)) },
              ]}
              rows={ai.top.map((r) => ({ ...r, _key: r.cid }))}
            />
          </div>
        </div>
      </Card>
    </Page>
  );
}
