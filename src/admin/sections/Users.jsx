/*
 * Admin → Users: everyone who has an account, and one person's profile, workspaces, devices and
 * sessions. Metadata only. Actions are confirmed and land in the audit log (convex/admin/users.ts).
 */
import { useEffect, useState } from 'react';
import { useMutation, usePaginatedQuery, useQuery } from 'convex/react';
import { api } from '../../../convex/_generated/api';
import { DS } from '@/ds';
import {
  AdminLink, Card, Empty, Facts, Grid, Loading, Note, Page, Pill, SearchBox, Stat, Table,
  fmtAgo, fmtDate, fmtDateTime, useConfirm, useNav, useRun,
} from '../ui';

export default function Users({ rest = [] }) {
  return rest[0] ? <UserDetail id={rest[0]} /> : <UserList />;
}

/* ───────── shared bits ───────── */

const STATUS = { active: ['green', 'Active'], suspended: ['red', 'Suspended'], deleted: ['gray', 'Deleted'] };
function StatusPill({ status }) {
  const [tone, label] = STATUS[status] || STATUS.active;
  return <Pill tone={tone}>{label}</Pill>;
}

const PLAN_TONE = { free: 'gray', pro: 'blue', business: 'lavender' };
const PLAN_NAME = { free: 'Free', pro: 'Pro', business: 'Business' };
function PlanPill({ plan }) {
  return <Pill tone={PLAN_TONE[plan] || 'gray'}>{PLAN_NAME[plan] || plan}</Pill>;
}

const ROLE_NAME = { owner: 'Owner', admin: 'Admin', member: 'Member', guest: 'Guest' };

function useDebounced(value, ms = 250) {
  const [v, setV] = useState(value);
  useEffect(() => {
    const t = setTimeout(() => setV(value), ms);
    return () => clearTimeout(t);
  }, [value, ms]);
  return v;
}

const yesNo = (b) => (b ? 'Yes' : 'No');

/* ───────── list ───────── */

const FILTERS = [
  { value: 'all', label: 'All' },
  { value: 'suspended', label: 'Suspended' },
  { value: 'unverified', label: 'Unverified email' },
  { value: 'twoFactor', label: '2FA on' },
];

function UserList() {
  const { go } = useNav();
  const [text, setText] = useState('');
  const [filter, setFilter] = useState('all');
  const q = useDebounced(text.trim());
  const searching = q.length > 0;
  const found = useQuery(api.admin.users.search, searching ? { text: q } : 'skip');
  const { results, status, loadMore } = usePaginatedQuery(api.admin.users.list, searching ? 'skip' : { filter }, { initialNumItems: 25 });

  const columns = [
    {
      key: 'who',
      label: 'Person',
      render: (u) => (
        <div style={{ minWidth: 0 }}>
          <div style={{ fontWeight: 500 }}>{u.name || 'No name'}</div>
          <div style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{u.email || 'No email'}</div>
        </div>
      ),
    },
    { key: 'createdAt', label: 'Joined', render: (u) => fmtDate(u.createdAt) },
    { key: 'workspaces', label: 'Workspaces', align: 'right', render: (u) => (u.workspaces > 100 ? '100+' : u.workspaces) },
    { key: 'verified', label: 'Verified', render: (u) => yesNo(u.verified) },
    { key: 'twoFactor', label: '2FA', render: (u) => (u.twoFactor ? 'On' : 'Off') },
    { key: 'status', label: 'Status', render: (u) => <StatusPill status={u.status} /> },
  ];
  const rows = searching ? found : results;
  const loading = searching ? found === undefined : status === 'LoadingFirstPage';

  return (
    <Page title="Users" subtitle="Everyone with a Taskeni account, newest first.">
      <div style={{ display: 'flex', gap: 12, flexWrap: 'wrap', alignItems: 'center' }}>
        <SearchBox value={text} onChange={setText} placeholder="Search by email or name" />
        {!searching ? (
          <div style={{ overflowX: 'auto', maxWidth: '100%' }}>
            <DS.SegmentedControl size="sm" options={FILTERS} value={filter} onChange={setFilter} />
          </div>
        ) : null}
      </div>
      <Card padded={false}>
        <Table
          columns={columns}
          rows={rows?.map((u) => ({ ...u, _key: u.id }))}
          loading={loading}
          onRow={(u) => go(`/admin/users/${u.id}`)}
          empty={searching ? 'No one matches that search. Email search matches the start of the address.' : 'No one matches this filter.'}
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

const PLATFORM = { ios: 'iPhone/iPad app', macos: 'Mac app' };

function UserDetail({ id }) {
  const u = useQuery(api.admin.users.get, { userId: id });
  const back = { to: '/admin/users', label: 'Users' };
  if (u === undefined) return <Page title="User" back={back}><Loading /></Page>;
  if (u === null) return <Page title="Not found" back={back}><Empty>There’s no account with that id.</Empty></Page>;

  const live = u.tokens.filter((t) => !t.revokedAt).length;
  return (
    <Page
      title={u.name || u.email || 'No name'}
      subtitle={u.name && u.email ? u.email : undefined}
      back={back}
      actions={<StatusPill status={u.status} />}
    >
      {u.status === 'suspended' ? (
        <Note tone="warning">Suspended {fmtDateTime(u.suspendedAt)}. Reason: {u.suspendedReason || 'none given'}.</Note>
      ) : null}
      {u.isMe ? <Note>This is your account. You can’t suspend, sign out or delete yourself here.</Note> : null}

      <Grid min={160}>
        <Stat label="Workspaces" value={u.workspaces.length} />
        <Stat label="Sessions" value={u.sessionsMore ? '200+' : u.sessions} hint={u.lastSessionAt ? `Last signed in ${fmtAgo(u.lastSessionAt)}` : 'No sessions'} />
        <Stat label="Live tokens" value={live} hint={`${u.tokens.length} in total`} />
        <Stat label="Push" value={u.apnsDevices + u.webPush} hint={`${u.apnsDevices} Apple, ${u.webPush} browser`} />
      </Grid>

      <Card title="Profile">
        <div style={{ display: 'flex', gap: 16, alignItems: 'flex-start', flexWrap: 'wrap' }}>
          <DS.Avatar name={u.name || u.email || '?'} src={u.avatar || undefined} color={u.color || 'gray'} size="xl" />
          <div style={{ flex: '1 1 260px', minWidth: 0 }}>
            <Facts
              items={[
                ['Name', u.name],
                ['Email', u.email],
                ['Email verified', u.verifiedAt ? fmtDateTime(u.verifiedAt) : 'Not verified'],
                ['Joined', fmtDateTime(u.createdAt)],
                ['Time zone', u.timezone],
                ['Two-step verification', u.twoFactorSince ? `On since ${fmtDate(u.twoFactorSince)}` : 'Off'],
                ['Signs in with', u.signInMethods.length ? u.signInMethods.join(', ') : 'No sign-in method'],
                ['Last session', u.lastSessionAt ? fmtDateTime(u.lastSessionAt) : 'None'],
                ['User id', <code key="id" style={{ font: 'var(--type-meta)' }}>{u.id}</code>],
              ]}
            />
          </div>
        </div>
      </Card>

      <Card title="Workspaces" padded={false}>
        <Table
          columns={[
            { key: 'name', label: 'Workspace', render: (w) => (w.exists ? <AdminLink to={`/admin/workspaces/${encodeURIComponent(w.cid)}`}>{w.name}</AdminLink> : <span style={{ color: 'var(--text-tertiary)' }}>Missing ({w.cid})</span>) },
            { key: 'role', label: 'Role', render: (w) => ROLE_NAME[w.role] || w.role },
            { key: 'plan', label: 'Plan', render: (w) => <PlanPill plan={w.plan} /> },
            { key: 'joinedAt', label: 'Joined', render: (w) => fmtDate(w.joinedAt) },
          ]}
          rows={u.workspaces.map((w) => ({ ...w, _key: w.cid }))}
          empty="Not in any workspace."
        />
      </Card>

      <Card title="Devices and tokens" description="API tokens and the iPhone, iPad and Mac apps linked to this account." padded={false}>
        <Table
          columns={[
            { key: 'name', label: 'Name' },
            { key: 'kind', label: 'Kind', render: (t) => (t.platform ? PLATFORM[t.platform] || t.platform : 'API token') },
            { key: 'workspace', label: 'Workspace', render: (t) => t.workspace || t.wsId },
            { key: 'scope', label: 'Access', render: (t) => (t.scope === 'write' ? 'Read and write' : 'Read only') },
            { key: 'createdAt', label: 'Created', render: (t) => fmtDate(t.createdAt) },
            { key: 'lastUsedAt', label: 'Last used', render: (t) => fmtAgo(t.lastUsedAt) },
            { key: 'state', label: 'Status', render: (t) => (t.revokedAt ? <Pill tone="gray">Revoked {fmtDate(t.revokedAt)}</Pill> : <Pill tone="green">Live</Pill>) },
          ]}
          rows={u.tokens.map((t) => ({ ...t, _key: t.id }))}
          empty="No API tokens or linked apps."
        />
        <div style={{ padding: '12px 18px 16px', font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>
          {u.apnsDevices} Apple push {u.apnsDevices === 1 ? 'device' : 'devices'} · {u.webPush} browser push {u.webPush === 1 ? 'subscription' : 'subscriptions'}
        </div>
      </Card>

      {u.status !== 'deleted' ? <UserActions u={u} liveTokens={live} /> : null}
    </Page>
  );
}

function UserActions({ u, liveTokens }) {
  const run = useRun();
  const [ask, dialog] = useConfirm();
  const [suspending, setSuspending] = useState(false);
  const unsuspend = useMutation(api.admin.users.unsuspend);
  const signOut = useMutation(api.admin.users.signOutEverywhere);
  const verify = useMutation(api.admin.users.markEmailVerified);
  const revoke = useMutation(api.admin.users.revokeTokens);
  const del = useMutation(api.admin.users.deleteUser);
  const { go } = useNav();
  const label = u.email || u.name || 'this person';
  const confirmWord = u.email || u.id;
  const blocked = u.blockingWorkspaces.length > 0;
  const linkedDevices = u.tokens.filter((t) => t.deviceId && !t.revokedAt).length;

  return (
    <Card title="Actions" description="Each action asks first and is recorded in the audit log.">
      <div style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
        <ActionRow title="Email" text={u.verifiedAt ? 'The email address is verified.' : 'Mark the email as verified if they’ve shown you they own it.'}>
          <DS.Button
            size="sm"
            disabled={!!u.verifiedAt}
            onClick={() => ask({
              title: 'Mark email as verified?',
              description: `${label} won’t be asked to verify their email again.`,
              confirmLabel: 'Mark verified',
              onConfirm: () => run(() => verify({ userId: u.id }), { ok: 'Email marked verified' }),
            })}
          >
            Mark email verified
          </DS.Button>
        </ActionRow>

        <ActionRow title="Sessions" text="End every session and disconnect linked apps. API tokens keep working.">
          <DS.Button
            size="sm"
            disabled={u.isMe || (u.sessions === 0 && !linkedDevices)}
            onClick={() => ask({
              title: 'Sign out everywhere?',
              description: `Ends all ${u.sessionsMore ? '200+' : u.sessions} sessions for ${label}${linkedDevices ? ` and disconnects ${linkedDevices} linked ${linkedDevices === 1 ? 'app' : 'apps'}` : ''}. They sign in again on each device.`,
              confirmLabel: 'Sign out everywhere',
              onConfirm: () => run(() => signOut({ userId: u.id }), { ok: 'Signed out everywhere' }),
            })}
          >
            Sign out everywhere
          </DS.Button>
        </ActionRow>

        <ActionRow title="Tokens" text="Revoke every API token and linked app. Apple push for those apps stops too.">
          <DS.Button
            size="sm"
            variant="destructive-subtle"
            disabled={liveTokens === 0}
            onClick={() => ask({
              title: 'Revoke all tokens?',
              description: `${liveTokens} live ${liveTokens === 1 ? 'token' : 'tokens'} stop working right away. Apps need linking again.`,
              confirmLabel: 'Revoke tokens',
              danger: true,
              onConfirm: () => run(() => revoke({ userId: u.id }), { ok: 'Tokens revoked' }),
            })}
          >
            Revoke all tokens
          </DS.Button>
        </ActionRow>

        <ActionRow
          title="Suspension"
          text={u.status === 'suspended' ? 'They can’t sign in until the suspension is lifted.' : 'Signs them out everywhere, revokes their tokens and refuses sign-in until lifted.'}
        >
          {u.status === 'suspended' ? (
            <DS.Button
              size="sm"
              onClick={() => ask({
                title: 'Lift the suspension?',
                description: `${label} can sign in again. Revoked tokens stay revoked.`,
                confirmLabel: 'Unsuspend',
                onConfirm: () => run(() => unsuspend({ userId: u.id }), { ok: 'Suspension lifted' }),
              })}
            >
              Unsuspend
            </DS.Button>
          ) : (
            <DS.Button size="sm" variant="destructive-subtle" disabled={u.isMe} onClick={() => setSuspending(true)}>Suspend</DS.Button>
          )}
        </ActionRow>

        <ActionRow title="Delete account" text="Removes the account, its sign-in details and devices. Workspaces where they’re the only person are deleted too, and their subscriptions end.">
          <DS.Button
            size="sm"
            variant="destructive"
            disabled={u.isMe || blocked}
            onClick={() => ask({
              title: 'Delete this account?',
              description: `This can’t be undone. ${label} is removed from ${u.workspaces.length} ${u.workspaces.length === 1 ? 'workspace' : 'workspaces'}; old comments show “Deleted user”.`,
              confirmLabel: 'Delete account',
              danger: true,
              typeToConfirm: confirmWord,
              onConfirm: async () => {
                const r = await run(() => del({ userId: u.id, confirm: confirmWord }), { ok: 'Account deleted' });
                if (r !== undefined) go('/admin/users');
              },
            })}
          >
            Delete account
          </DS.Button>
        </ActionRow>
        {blocked ? (
          <Note tone="warning">
            They own {u.blockingWorkspaces.length === 1 ? 'a workspace' : 'workspaces'} with other people in {u.blockingWorkspaces.length === 1 ? 'it' : 'them'}:{' '}
            {u.blockingWorkspaces.map((w, i) => (
              <span key={w.cid}>{i ? ', ' : ''}<AdminLink to={`/admin/workspaces/${encodeURIComponent(w.cid)}`}>{w.name}</AdminLink></span>
            ))}
            . Someone else has to become the owner before the account can be deleted.
          </Note>
        ) : null}
      </div>
      {dialog}
      <SuspendDialog open={suspending} onClose={() => setSuspending(false)} user={u} label={label} />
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

function SuspendDialog({ open, onClose, user, label }) {
  const run = useRun();
  const suspend = useMutation(api.admin.users.suspend);
  const [reason, setReason] = useState('');
  const [busy, setBusy] = useState(false);
  const close = () => { if (!busy) { setReason(''); onClose(); } };
  const submit = async () => {
    setBusy(true);
    const r = await run(() => suspend({ userId: user.id, reason }), { ok: 'Account suspended' });
    setBusy(false);
    if (r !== undefined) { setReason(''); onClose(); }
  };
  return (
    <DS.Dialog
      open={open}
      tone="danger"
      title="Suspend this account?"
      description={`${label} is signed out everywhere, their API tokens and linked apps are revoked, and sign-in is refused until you lift the suspension.`}
      onClose={close}
      footer={(
        <>
          <DS.Button variant="subtle" disabled={busy} onClick={close}>Cancel</DS.Button>
          <DS.Button variant="destructive" loading={busy} disabled={!reason.trim()} onClick={submit}>Suspend</DS.Button>
        </>
      )}
    >
      <DS.Textarea label="Reason" hint="Kept in the audit log. They don’t see it." value={reason} onChange={(e) => setReason(e.target.value)} rows={3} maxLength={500} />
    </DS.Dialog>
  );
}
