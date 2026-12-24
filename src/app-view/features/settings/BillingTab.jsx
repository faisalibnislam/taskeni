/*
 * Settings → Plan & billing: the workspace's plan, Polar checkout for Pro and Business (monthly or
 * yearly, billed per member), plan changes, cancelling, invoices in Polar's portal, and Keni AI credit
 * packs. Owners and admins manage billing; everyone else sees the plan.
 *
 * In the iPhone/iPad/Mac apps (html[data-native-embed]) only the plan is shown: purchases happen
 * on the web, and the App Store doesn't allow pointing to them from inside the app.
 */
import { useEffect, useState } from 'react';
import { useAction, useQuery } from 'convex/react';
import { api } from '../../../../convex/_generated/api';
import { DS } from '@/ds';
import { PLANS } from '@/shared/plans';
import { Section, Note } from '../ui';
import { Actions, Loading, Meta, run, useConfirm, useWs } from './shared';

const money = (usd) => '$' + (Number.isInteger(usd) ? usd.toLocaleString('en-US') : usd.toFixed(2));
const day = (ms) => new Date(ms).toLocaleDateString(undefined, { month: 'long', day: 'numeric', year: 'numeric' });
// The App Store apps never sell plans (App Review 3.1.1): the iPhone/iPad app (window.TaskeniNative,
// platform "ios", with or without its native frame) and the native embeds show the plan only.
const isNative = () => typeof document !== 'undefined' && (document.documentElement.hasAttribute('data-native-embed')
  || (typeof window !== 'undefined' && !!window.TaskeniNative && window.TaskeniNative.platform === 'ios'));
/** Live price per member a month (the admin panel can change it), falling back to the code defaults. */
const perMember = (status, plan, interval) => {
  const p = (status.prices && status.prices[plan]) || PLANS[plan];
  return interval === 'year' ? p.priceYearly : p.priceMonthly;
};

/** After Polar's checkout: read the result once, then drop ?checkout= from the address. */
function useCheckoutReturn(v, wsId, refresh) {
  const [checkoutId] = useState(() => (typeof window === 'undefined' ? null : new URLSearchParams(window.location.search).get('checkout')));
  const [done, setDone] = useState(!checkoutId);
  useEffect(() => {
    if (!checkoutId || !wsId) return;
    let live = true;
    (async () => {
      const r = await run(v, () => refresh({ wsId, checkoutId }), { fail: 'Couldn’t read the checkout' });
      if (!live) return;
      if (r && r.credited) v.ctrl.pushToast({ tone: 'success', title: `${r.credited.toLocaleString()} Keni AI credits added` });
      const url = new URL(window.location.href);
      url.searchParams.delete('checkout');
      window.history.replaceState(window.history.state, '', url.pathname + url.search + url.hash);
      setDone(true);
    })();
    return () => { live = false; };
  }, [checkoutId, wsId, refresh, v]);
  return done;
}

export function BillingTab({ v }) {
  const { wsId } = useWs(v);
  const status = useQuery(api.billing.status, wsId ? { wsId } : 'skip');
  const refresh = useAction(api.billing.refresh);
  const settled = useCheckoutReturn(v, wsId, refresh);

  if (status === undefined || !settled) return <Section title="Your plan"><Loading label={settled ? 'Loading' : 'Confirming your checkout'} /></Section>;
  if (isNative()) return <CurrentPlan v={v} status={status} readOnly />;
  return (
    <>
      <CurrentPlan v={v} status={status} />
      {!status.configured ? <Note>Billing isn’t set up on this server yet.</Note> : null}
      {status.configured && !status.complimentary ? <Plans v={v} status={status} /> : null}
      {status.configured ? <Credits v={v} status={status} /> : null}
    </>
  );
}

function statusLine(s) {
  if (!s) return null;
  if (s.status === 'trialing' && s.trialEnd) return { tone: 'blue', tag: 'Trial', text: s.cancelAtPeriodEnd ? `Trial ends ${day(s.trialEnd)}; the plan stops then.` : `Free until ${day(s.trialEnd)}, then billed automatically.` };
  if (s.status === 'past_due') return { tone: 'amber', tag: 'Payment failed', text: 'The last payment didn’t go through. Update the card in Billing details; Polar retries automatically.' };
  if (s.cancelAtPeriodEnd && s.currentPeriodEnd) return { tone: 'amber', tag: 'Cancelled', text: `Ends ${day(s.currentPeriodEnd)}. The workspace moves to Free then.` };
  if (s.currentPeriodEnd) return { tone: 'green', tag: 'Active', text: `Renews ${day(s.currentPeriodEnd)}.` };
  return { tone: 'green', tag: 'Active', text: '' };
}

function CurrentPlan({ v, status, readOnly }) {
  const { wsId } = useWs(v);
  const portal = useAction(api.billing.portal);
  const setCancel = useAction(api.billing.setCancel);
  const [busy, setBusy] = useState(null);
  const [ask, confirmDialog] = useConfirm();
  const s = status.subscription;
  const line = statusLine(s);
  const seats = s?.seats ?? status.members;
  const price = s?.plan && s?.interval ? perMember(status, s.plan, s.interval) : null;

  const openPortal = async () => {
    setBusy('portal');
    const r = await run(v, () => portal({ wsId }), { fail: 'Couldn’t open billing details' });
    setBusy(null);
    if (r && r.url) window.location.assign(r.url);
  };
  const cancel = (on) => {
    const go = async () => {
      setBusy('cancel');
      await run(v, () => setCancel({ wsId, cancel: on }), { ok: on ? 'Plan cancelled' : 'Plan continues', fail: 'Couldn’t change the plan' });
      setBusy(null);
    };
    if (!on) return go();
    ask({
      title: `Cancel ${status.planName}?`,
      description: s?.status === 'trialing'
        ? 'The trial ends without a charge and the workspace moves to Free. Your boards and tasks stay.'
        : `It stays on ${status.planName} until ${s?.currentPeriodEnd ? day(s.currentPeriodEnd) : 'the end of the period'}, then moves to Free. Your boards and tasks stay; Pro features pause and new members are limited to 10.`,
      confirmLabel: 'Cancel plan',
      onConfirm: go,
    });
  };

  return (
    <Section
      title="Your plan"
      description={readOnly ? undefined : 'Per member. Guests are free.'}
      actions={!readOnly && status.canManage && status.hasCustomer ? <DS.Button variant="secondary" size="sm" iconLeft="arrow-up-right" loading={busy === 'portal'} onClick={openPortal}>Billing details</DS.Button> : null}
    >
      <div style={{ display: 'flex', alignItems: 'center', gap: '12px', flexWrap: 'wrap' }}>
        <span style={{ font: 'var(--type-title, var(--weight-semibold) var(--text-xl)/1.2 var(--font-core))', color: 'var(--text-primary)' }}>{status.planName}</span>
        {line ? <DS.Tag tone={line.tone}>{line.tag}</DS.Tag> : null}
        {status.complimentary ? <DS.Tag tone="lavender">Complimentary</DS.Tag> : null}
      </div>
      <Meta style={{ marginTop: '8px' }}>
        {status.members} member{status.members === 1 ? '' : 's'}
        {s && price !== null ? ` · ${money(price)} per member a month, billed ${s.interval === 'year' ? 'yearly' : 'monthly'} for ${seats}` : ''}
        {!s && status.plan === 'free' ? ' · up to 10 members on Free' : ''}
      </Meta>
      {line && line.text ? <Meta style={{ marginTop: '4px' }}>{line.text}</Meta> : null}
      {s && s.pendingPlan ? <Meta style={{ marginTop: '4px' }}>Switches to {PLANS[s.pendingPlan].name}{s.pendingInterval ? ` (${s.pendingInterval === 'year' ? 'yearly' : 'monthly'})` : ''} on {s.currentPeriodEnd ? day(s.currentPeriodEnd) : 'the next renewal'}.</Meta> : null}
      {status.complimentary && !readOnly ? <Meta style={{ marginTop: '4px' }}>Set up by Taskeni; nothing to pay.</Meta> : null}
      {!readOnly && s && status.canManage ? (
        <Actions style={{ marginTop: '16px' }}>
          {s.cancelAtPeriodEnd
            ? <DS.Button variant="secondary" size="sm" loading={busy === 'cancel'} onClick={() => cancel(false)}>Keep {status.planName}</DS.Button>
            : <DS.Button variant="subtle" size="sm" flush="start" loading={busy === 'cancel'} onClick={() => cancel(true)}>{s.status === 'trialing' ? 'Cancel trial' : 'Cancel plan'}</DS.Button>}
        </Actions>
      ) : null}
      {!readOnly && !status.canManage ? <Note>Only the workspace owner or an admin can change the plan.</Note> : null}
      {confirmDialog}
    </Section>
  );
}

function Plans({ v, status }) {
  const { wsId } = useWs(v);
  const checkout = useAction(api.billing.checkout);
  const changePlan = useAction(api.billing.changePlan);
  const s = status.subscription;
  const [interval, setInterval] = useState(s?.interval || 'year');
  const [busy, setBusy] = useState(null);
  const [ask, confirmDialog] = useConfirm();
  const members = Math.max(1, status.members);
  const saving = Math.round((1 - perMember(status, 'pro', 'year') / perMember(status, 'pro', 'month')) * 100);

  const start = async (plan) => {
    setBusy(plan);
    const r = await run(v, () => checkout({ wsId, plan, interval }), { fail: 'Couldn’t start checkout' });
    if (r && r.url) window.location.assign(r.url);
    else setBusy(null);
  };
  const change = (plan) => {
    const up = plan === 'business' && s.plan === 'pro' || (plan === s.plan && interval === 'year' && s.interval === 'month');
    ask({
      title: `Switch to ${PLANS[plan].name} (${interval === 'year' ? 'yearly' : 'monthly'})?`,
      description: up
        ? 'The change starts now. You’re charged the difference for the rest of this period, and the new price from the next renewal.'
        : `The change starts at the next renewal${s.currentPeriodEnd ? `, ${day(s.currentPeriodEnd)}` : ''}. Until then nothing changes.`,
      confirmLabel: 'Switch plan',
      onConfirm: async () => {
        setBusy(plan);
        await run(v, () => changePlan({ wsId, plan, interval }), { ok: up ? `You’re on ${PLANS[plan].name}` : 'Plan change scheduled', fail: 'Couldn’t change the plan' });
        setBusy(null);
      },
    });
  };

  return (
    <Section
      title={s ? 'Change plan' : 'Upgrade'}
      description={`Prices are per member a month. ${members} member${members === 1 ? '' : 's'} today; seats follow your team as people join or leave.`}
      actions={<DS.SegmentedControl size="sm" value={interval} onChange={setInterval} options={[{ value: 'year', label: saving > 0 ? `Yearly · save ${saving}%` : 'Yearly' }, { value: 'month', label: 'Monthly' }]} />}
    >
      <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(240px, 1fr))', gap: '12px' }}>
        {['pro', 'business'].map((id) => {
          const plan = PLANS[id];
          const each = perMember(status, id, interval);
          const total = interval === 'year' ? each * 12 * members : each * members;
          const current = s && s.plan === id && s.interval === interval;
          const trial = id === 'pro' && !s && status.trialAvailable;
          return (
            <div key={id} style={{ display: 'flex', flexDirection: 'column', gap: '12px', padding: '16px', borderRadius: 'var(--radius-3xl)', border: '1px solid ' + (current ? 'var(--border-strong, var(--border-default))' : 'var(--border-subtle)'), background: 'var(--surface-subtle)', minWidth: 0 }}>
              <div style={{ display: 'flex', alignItems: 'center', gap: '8px', flexWrap: 'wrap' }}>
                <span style={{ font: 'var(--weight-semibold) var(--text-lg)/1.2 var(--font-core)', color: 'var(--text-primary)' }}>{plan.name}</span>
                {current ? <DS.Tag size="sm" tone="green">Current</DS.Tag> : null}
              </div>
              <div>
                <span style={{ font: 'var(--weight-semibold) var(--text-2xl)/1 var(--font-core)', color: 'var(--text-primary)' }}>{money(each)}</span>
                <span style={{ font: 'var(--type-body-sm)', color: 'var(--text-secondary)' }}> per member / month</span>
              </div>
              <Meta>{money(total)} {interval === 'year' ? 'a year' : 'a month'} for {members} member{members === 1 ? '' : 's'}{trial ? `, after a ${status.trialDays}-day free trial` : ''}</Meta>
              <ul style={{ margin: 0, paddingLeft: '20px', font: 'var(--type-body-sm)', color: 'var(--text-secondary)', display: 'flex', flexDirection: 'column', gap: '3px' }}>
                {plan.highlights.slice(1).map((h) => <li key={h}>{h}</li>)}
              </ul>
              <div style={{ marginTop: 'auto' }}>
                {!status.canManage ? null : current ? (
                  <DS.Button variant="secondary" size="sm" disabled fullWidth>Your plan</DS.Button>
                ) : s ? (
                  <DS.Button variant={id === 'business' && s.plan === 'pro' ? 'primary' : 'secondary'} size="sm" fullWidth loading={busy === id} onClick={() => change(id)}>
                    Switch to {plan.name}{s.plan === id ? (interval === 'year' ? ' yearly' : ' monthly') : ''}
                  </DS.Button>
                ) : (
                  <DS.Button variant={id === 'pro' ? 'primary' : 'secondary'} size="sm" fullWidth loading={busy === id} onClick={() => start(id)}>
                    {trial ? `Start ${status.trialDays}-day free trial` : `Choose ${plan.name}`}
                  </DS.Button>
                )}
              </div>
            </div>
          );
        })}
      </div>
      <Meta style={{ marginTop: '12px' }}>
        Payments are handled by Polar, our merchant of record, who also handles sales tax and VAT.{status.trialAvailable && !s ? ' The trial needs a card; cancel any time before it ends and you won’t be charged.' : ''}
      </Meta>
      {confirmDialog}
    </Section>
  );
}

function Credits({ v, status }) {
  const { wsId } = useWs(v);
  const buy = useAction(api.billing.buyCredits);
  const [busy, setBusy] = useState(null);
  const purchase = async (pack) => {
    setBusy(pack);
    const r = await run(v, () => buy({ wsId, pack }), { fail: 'Couldn’t start checkout' });
    if (r && r.url) window.location.assign(r.url);
    else setBusy(null);
  };
  return (
    <Section title="Keni AI credits" description="Used after the monthly allowance. They don’t expire.">
      <Meta>{status.topupCredits > 0 ? `${Math.round(status.topupCredits).toLocaleString()} top-up credits left.` : 'No top-up credits right now.'}</Meta>
      {status.canManage ? (
        <Actions style={{ marginTop: '12px' }}>
          {status.packs.map((p) => (
            <DS.Button key={p.key} variant="secondary" size="sm" loading={busy === p.key} onClick={() => purchase(p.key)}>
              {p.credits.toLocaleString()} credits · {money(p.priceUsd)}
            </DS.Button>
          ))}
        </Actions>
      ) : null}
    </Section>
  );
}
