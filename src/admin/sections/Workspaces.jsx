/*
 * Admin → Workspaces: every workspace with its plan and billing, and one workspace's people,
 * AI usage and counts. Metadata only: board names, never task contents. Actions are confirmed
 * and land in the audit log (convex/admin/workspaces.ts).
 */
import { useEffect, useState } from 'react';
import { useMutation, usePaginatedQuery, useQuery } from 'convex/react';
import { api } from '../../../convex/_generated/api';
import { DS } from '@/ds';
import {
  AdminLink, Card, Empty, Facts, Grid, Loading, Note, Page, Pill, SearchBox, Stat, Table,
  fmtDate, fmtDateTime, fmtNum, useConfirm, useMinute, useNav, useRun,
} from '../ui';

export default function Workspaces({ rest = [] }) {
  return rest[0] ? <WorkspaceDetail cid={rest[0]} /> : <WorkspaceList />;
}

/* ───────── shared bits ───────── */

const PLAN_TONE = { free: 'gray', pro: 'blue', business: 'lavender' };
const PLAN_NAME = { free: 'Free', pro: 'Pro', business: 'Business' };
function PlanPill({ plan }) {
  return <Pill tone={PLAN_TONE[plan] || 'gray'}>{PLAN_NAME[plan] || plan}</Pill>;
}

const BILLING = {
  active: ['green', 'Active'],
  trialing: ['blue', 'Trial'],
  past_due: ['amber', 'Past due'],
  canceled: ['gray', 'Cancelled'],
  incomplete: ['amber', 'Incomplete'],
  incomplete_expired: ['gray', 'Expired'],
  unpaid: ['red', 'Unpaid'],
  revoked: ['gray', 'Revoked'],
};
function BillingPill({ status }) {
  if (!status) return <span style={{ color: 'var(--text-tertiary)' }}>No subscription</span>;
  const [tone, label] = BILLING[status] || ['gray', status];
  return <Pill tone={tone}>{label}</Pill>;
}

const ROLE_NAME = { owner: 'Owner', admin: 'Admin', member: 'Member', guest: 'Guest' };
const wsHref = (cid) => `/admin/workspaces/${encodeURIComponent(cid)}`;

function useDebounced(value, ms = 250) {
  const [v, setV] = useState(value);
  useEffect(() => {
    const t = setTimeout(() => setV(value), ms);
    return () => clearTimeout(t);
  }, [value, ms]);
  return v;
}

/* ───────── list ───────── */

const PLAN_FILTERS = [
  { value: 'all', label: 'All plans' },
  { value: 'free', label: 'Free' },
  { value: 'pro', label: 'Pro' },
  { value: 'business', label: 'Business' },
];

function WorkspaceList() {
  const { go } = useNav();
  const [text, setText] = useState('');
  const [plan, setPlan] = useState('all');
  const [paying, setPaying] = useState(false);
  const q = useDebounced(text.trim());
  const searching = q.length > 0;
  const found = useQuery(api.admin.workspaces.search, searching ? { text: q } : 'skip');
  const args = { ...(plan === 'all' ? {} : { plan }), ...(paying ? { paying: true } : {}) };
  const { results, status, loadMore } = usePaginatedQuery(api.admin.workspaces.list, searching ? 'skip' : args, { initialNumItems: 25 });

  const columns = [
    { key: 'name', label: 'Workspace', render: (w) => <span style={{ fontWeight: 500 }}>{w.name}</span> },
    { key: 'ownerEmail', label: 'Owner', render: (w) => w.ownerEmail || '—' },
    { key: 'people', label: 'Members', align: 'right', render: (w) => `${fmtNum(w.members)}${w.more ? '+' : ''}${w.guests ? ` + ${fmtNum(w.guests)} ${w.guests === 1 ? 'guest' : 'guests'}` : ''}` },
    { key: 'plan', label: 'Plan', render: (w) => <PlanPill plan={w.plan} /> },
    { key: 'billingStatus', label: 'Billing', render: (w) => <BillingPill status={w.billingStatus} /> },
    { key: 'createdAt', label: 'Created', render: (w) => fmtDate(w.createdAt) },
  ];
  const rows = searching ? found : results;
  const loading = searching ? found === undefined : status === 'LoadingFirstPage';

  return (
    <Page title="Workspaces" subtitle="Every workspace, newest first.">
      <div style={{ display: 'flex', gap: 12, flexWrap: 'wrap', alignItems: 'center' }}>
        <SearchBox value={text} onChange={setText} placeholder="Search by name or id" />
        {!searching ? (
          <>
            <div style={{ overflowX: 'auto', maxWidth: '100%' }}>
              <DS.SegmentedControl size="sm" options={PLAN_FILTERS} value={plan} onChange={setPlan} />
            </div>
            <DS.Switch size="sm" label="Paying only" checked={paying} onChange={(e) => setPaying(e.target.checked)} />
          </>
        ) : null}
      </div>
      <Card padded={false}>
        <Table
          columns={columns}
          rows={rows?.map((w) => ({ ...w, _key: w.cid }))}
          loading={loading}
          onRow={(w) => go(wsHref(w.cid))}
          empty={searching ? 'No workspace matches that search.' : 'No workspaces match these filters.'}
        />
        {!searching && (status === 'CanLoadMore' || status === 'LoadingMore') ? (
          <div style={{ padding: 12, display: 'flex', justifyContent: 'center' }}>
            <DS.Button variant="secondary" size="sm" loading={status === 'LoadingMore'} onClick={() => loadMore(25)}>Load more</DS.Button>
          </div>
        ) : null}
      </Card>
    </Page>
  );
}

/* ───────── detail ───────── */

const more = (n, isMore) => `${fmtNum(n)}${isMore ? '+' : ''}`;

function WorkspaceDetail({ cid }) {
  const now = useMinute();
  const w = useQuery(api.admin.workspaces.get, { cid, now });
  const back = { to: '/admin/workspaces', label: 'Workspaces' };
  if (w === undefined) return <Page title="Workspace" back={back}><Loading /></Page>;
  if (w === null) return <Page title="Not found" back={back}><Empty>There’s no workspace with that id.</Empty></Page>;
  const b = w.billing;

  return (
    <Page title={w.name} subtitle={w.cid} back={back} actions={<PlanPill plan={w.plan} />}>
      <Grid min={150}>
        <Stat label="Members" value={more(w.counts.members, w.counts.peopleMore)} hint="Not counting guests" />
        <Stat label="Guests" value={fmtNum(w.counts.guests)} />
        <Stat label="Boards" value={more(w.counts.boards, w.counts.boardsMore)} />
        <Stat label="Tasks" value={more(w.counts.tasks, w.counts.tasksMore)} hint="Including archived and in Trash" />
      </Grid>

      <Card title="Details">
        <Facts
          items={[
            ['Workspace id', <code key="cid" style={{ font: 'var(--type-meta)' }}>{w.cid}</code>],
            ['Owner', w.owner ? <AdminLink key="o" to={`/admin/users/${w.owner.id}`}>{w.owner.email || w.owner.name || w.owner.id}{w.owner.deleted ? ' (deleted)' : ''}</AdminLink> : 'Unknown'],
            ['Created', fmtDateTime(w.createdAt)],
            ['Time zone', w.timezone],
          ]}
        />
      </Card>

      <Card title="Plan and billing" description={w.live ? 'Paid through Polar. The plan follows the subscription.' : w.plan !== 'free' ? 'Complimentary plan, set by an admin.' : 'No paid plan.'}>
        <Facts
          items={[
            ['Plan', w.planName],
            ['Subscription', <BillingPill key="s" status={b.status} />],
            b.interval ? ['Billed', b.interval === 'year' ? 'Yearly' : 'Monthly'] : null,
            b.seats !== null ? ['Seats', fmtNum(b.seats)] : null,
            b.currentPeriodEnd ? ['Current period ends', fmtDate(b.currentPeriodEnd)] : null,
            b.trialEnd ? ['Trial ends', fmtDate(b.trialEnd)] : null,
            ['Trial used', b.trialUsed ? 'Yes' : 'No'],
            b.subscriptionId ? ['Cancels at period end', b.cancelAtPeriodEnd ? 'Yes' : 'No'] : null,
            ['Polar customer', b.customerId ? <code key="c" style={{ font: 'var(--type-meta)' }}>{b.customerId}</code> : null],
            ['Polar subscription', b.subscriptionId ? <code key="sub" style={{ font: 'var(--type-meta)' }}>{b.subscriptionId}</code> : null],
          ]}
        />
      </Card>

      <Card title="Keni AI this month" description={w.ai.enabled ? 'Keni AI is on.' : 'Keni AI is off for this workspace.'}>
        <Grid min={140}>
          <Stat label="Allowance" value={fmtNum(w.ai.allowance)} hint="Credits from the plan" />
          <Stat label="Used" value={fmtNum(w.ai.used)} tone={w.ai.used > w.ai.allowance ? 'danger' : undefined} />
          <Stat label="Top-up credits" value={fmtNum(w.ai.topup)} hint="Used after the allowance" />
          <Stat label="Left" value={fmtNum(w.ai.left)} />
        </Grid>
      </Card>

      <Card title="People" padded={false}>
        <Table
          columns={[
            { key: 'name', label: 'Person', render: (m) => <AdminLink to={`/admin/users/${m.userId}`}>{m.name || 'No name'}{m.deleted ? ' (deleted)' : ''}</AdminLink> },
            { key: 'email', label: 'Email', render: (m) => m.email || '—' },
            { key: 'role', label: 'Role', render: (m) => ROLE_NAME[m.role] || m.role },
            { key: 'status', label: 'Status', render: (m) => (m.suspended ? <Pill tone="red">Suspended</Pill> : null) },
            { key: 'joinedAt', label: 'Joined', render: (m) => fmtDate(m.joinedAt) },
          ]}
          rows={w.members.map((m) => ({ ...m, _key: m.userId }))}
          empty="No one is in this workspace."
        />
        {w.counts.peopleMore ? <div style={{ padding: '10px 18px', font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>Showing the first 500 people.</div> : null}
      </Card>

      <Card title="Boards" description="Names only. Board contents stay private." padded={false}>
        <Table
          columns={[
            { key: 'name', label: 'Board' },
            { key: 'visibility', label: 'Visible to', render: (bd) => (bd.visibility === 'private' ? 'Board members' : 'Whole workspace') },
            { key: 'people', label: 'Board members', align: 'right' },
            { key: 'archived', label: 'Status', render: (bd) => (bd.archived ? <Pill tone="gray">Archived</Pill> : null) },
          ]}
          rows={w.boards.map((bd) => ({ ...bd, _key: bd.cid }))}
          empty="No boards yet."
        />
      </Card>

      <WorkspaceActions w={w} />
    </Page>
  );
}

function WorkspaceActions({ w }) {
  const run = useRun();
  const { go } = useNav();
  const [ask, dialog] = useConfirm();
  const [planOpen, setPlanOpen] = useState(false);
  const [creditsOpen, setCreditsOpen] = useState(false);
  const cancel = useMutation(api.admin.workspaces.cancelSubscription);
  const remove = useMutation(api.admin.workspaces.remove);

  return (
    <Card title="Actions" description="Each action asks first and is recorded in the audit log.">
      <div style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
        <ActionRow title="Complimentary plan" text={w.live ? 'This workspace pays through Polar, so its plan follows the subscription. Change it in Billing instead.' : 'Give this workspace a plan at no charge, or return it to Free.'}>
          <DS.Button size="sm" disabled={w.live} onClick={() => setPlanOpen(true)}>Set plan</DS.Button>
        </ActionRow>

        <ActionRow title="Keni AI top-up credits" text={`${fmtNum(w.ai.topup)} top-up credits now. Grant goodwill credits or take back ones given by mistake.`}>
          <DS.Button size="sm" onClick={() => setCreditsOpen(true)}>Adjust credits</DS.Button>
        </ActionRow>

        <ActionRow title="Subscription" text={w.live ? 'End the subscription now, without another charge. The workspace moves to Free when Polar confirms.' : 'No live subscription.'}>
          <DS.Button
            size="sm"
            variant="destructive-subtle"
            disabled={!w.live}
            onClick={() => ask({
              title: 'Cancel the subscription now?',
              description: `${w.name}’s ${w.planName} subscription ends right away instead of at the end of the period. Refunds are separate, in Orders & refunds.`,
              confirmLabel: 'Cancel subscription',
              danger: true,
              onConfirm: () => run(() => cancel({ cid: w.cid }), { ok: 'Cancellation sent to Polar' }),
            })}
          >
            Cancel subscription
          </DS.Button>
        </ActionRow>

        <ActionRow title="Delete workspace" text="Deletes the workspace and everything in it: boards, tasks, comments, files and integrations. Any subscription ends first.">
          <DS.Button
            size="sm"
            variant="destructive"
            onClick={() => ask({
              title: 'Delete this workspace?',
              description: `This can’t be undone. ${fmtNum(w.counts.members + w.counts.guests)} people lose access to ${more(w.counts.boards, w.counts.boardsMore)} boards and ${more(w.counts.tasks, w.counts.tasksMore)} tasks.`,
              confirmLabel: 'Delete workspace',
              danger: true,
              typeToConfirm: w.name.trim(),
              onConfirm: async () => {
                const r = await run(() => remove({ cid: w.cid, confirmName: w.name.trim() }), { ok: 'Workspace deleted' });
                if (r !== undefined) go('/admin/workspaces');
              },
            })}
          >
            Delete workspace
          </DS.Button>
        </ActionRow>
      </div>
      {dialog}
      {planOpen ? <PlanDialog open onClose={() => setPlanOpen(false)} w={w} /> : null}
      {creditsOpen ? <CreditsDialog open onClose={() => setCreditsOpen(false)} w={w} /> : null}
    </Card>
  );
}

function ActionRow({ title, text, children }) {
  return (
    <div style={{ display: 'flex', gap: 12, alignItems: 'center', flexWrap: 'wrap', paddingBottom: 14, borderBottom: '1px solid var(--border-subtle)' }}>
      <div style={{ flex: '1 1 260px', minWidth: 0 }}>
        <div style={{ font: 'var(--type-body-sm)', fontWeight: 500, color: 'var(--text-primary)' }}>{title}</div>
        <div style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)', marginTop: 2 }}>{text}</div>
      </div>
      <div>{children}</div>
    </div>
  );
}

function PlanDialog({ open, onClose, w }) {
  const run = useRun();
  const setPlan = useMutation(api.admin.workspaces.setPlan);
  const [plan, setChoice] = useState(w.plan);
  const [busy, setBusy] = useState(false);
  const close = () => { if (!busy) onClose(); };
  const submit = async () => {
    setBusy(true);
    const r = await run(() => setPlan({ cid: w.cid, plan }), { ok: plan === 'free' ? 'Moved to Free' : `Now on ${PLAN_NAME[plan]}, free of charge` });
    setBusy(false);
    if (r !== undefined) onClose();
  };
  return (
    <DS.Dialog
      open={open}
      title="Set a complimentary plan"
      description={`${w.name} gets the plan’s features without paying. It stays until you change it or they subscribe.`}
      onClose={close}
      footer={(
        <>
          <DS.Button variant="subtle" disabled={busy} onClick={close}>Cancel</DS.Button>
          <DS.Button variant="primary" loading={busy} disabled={plan === w.plan} onClick={submit}>Set plan</DS.Button>
        </>
      )}
    >
      <DS.SegmentedControl options={[{ value: 'free', label: 'Free' }, { value: 'pro', label: 'Pro' }, { value: 'business', label: 'Business' }]} value={plan} onChange={setChoice} fullWidth />
    </DS.Dialog>
  );
}

function CreditsDialog({ open, onClose, w }) {
  const run = useRun();
  const adjust = useMutation(api.admin.workspaces.adjustCredits);
  const [mode, setMode] = useState('grant');
  const [amount, setAmount] = useState('');
  const [reason, setReason] = useState('');
  const [busy, setBusy] = useState(false);
  const n = Number(amount);
  const valid = Number.isInteger(n) && n > 0 && n <= 1_000_000 && reason.trim().length > 0;
  const reset = () => { setMode('grant'); setAmount(''); setReason(''); };
  const close = () => { if (!busy) { reset(); onClose(); } };
  const submit = async () => {
    setBusy(true);
    const signed = mode === 'grant' ? n : -n;
    const r = await run(() => adjust({ cid: w.cid, amount: signed, reason }), { ok: mode === 'grant' ? `Granted ${fmtNum(n)} credits` : `Removed ${fmtNum(n)} credits` });
    setBusy(false);
    if (r !== undefined) { reset(); onClose(); }
  };
  const after = Math.max(0, w.ai.topup + (mode === 'grant' ? n || 0 : -(n || 0)));
  return (
    <DS.Dialog
      open={open}
      tone={mode === 'remove' ? 'danger' : undefined}
      title="Adjust Keni AI top-up credits"
      description={`${w.name} has ${fmtNum(w.ai.topup)} top-up credits. They’re used after the plan’s monthly allowance and don’t expire.`}
      onClose={close}
      footer={(
        <>
          <DS.Button variant="subtle" disabled={busy} onClick={close}>Cancel</DS.Button>
          <DS.Button variant={mode === 'remove' ? 'destructive' : 'primary'} loading={busy} disabled={!valid} onClick={submit}>{mode === 'grant' ? 'Grant credits' : 'Remove credits'}</DS.Button>
        </>
      )}
    >
      <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
        <DS.SegmentedControl options={[{ value: 'grant', label: 'Grant' }, { value: 'remove', label: 'Remove' }]} value={mode} onChange={setMode} fullWidth />
        <DS.Input label="Credits" value={amount} onChange={(e) => setAmount(e.target.value.replace(/[^\d]/g, ''))} placeholder="1000" inputMode="numeric" />
        <DS.Input label="Reason" value={reason} onChange={(e) => setReason(e.target.value)} placeholder="Goodwill after an outage" hint="Kept in the audit log." />
        {amount ? <Note>Balance after: {fmtNum(after)} credits.</Note> : null}
      </div>
    </DS.Dialog>
  );
}
