/* Settings → API and agents → REST API: personal access tokens and an endpoint reference. */
import { useState } from 'react';
import { useMutation, useQuery } from 'convex/react';
import { api } from '../../../../convex/_generated/api';
import { DS } from '@/ds';
import { BrandIcon } from './BrandIcon';
import { Section, Row, SecretBox, Eyebrow, relDate } from '../ui';
import { CodeBlock, Loading, Meta, run, useConfirm, useWs } from './shared';

const SCOPES = [
  { value: 'read', label: 'Read' },
  { value: 'write', label: 'Read & write' },
];

const ENDPOINTS = [
  ['GET', '/me', 'You and the token’s workspace'],
  ['GET', '/boards', 'Boards you can see'],
  ['GET', '/boards/:board/summary', 'Lists and task counts'],
  ['GET', '/tasks?mine=1&due=today|week|overdue&board=…&q=…', 'Find tasks'],
  ['GET', '/tasks/:task', 'One task, by key (TSK-12) or id'],
  ['POST', '/tasks', '{ board, list?, title, description?, assignees?, due_date?, due_time?, priority?, labels? }'],
  ['PATCH', '/tasks/:task', '{ title?, description?, assignees?, due_date?, due_time?, priority?, labels?, done?, list?, board? }'],
  ['POST', '/tasks/:task/comments', '{ body }'],
];

export function RestSection({ v, site }) {
  const base = site + '/api/v1';
  const [creating, setCreating] = useState(false);
  return (
    <Section icon={<BrandIcon kind="rest" />}
      title="REST API"
      description="Personal tokens for scripts and other tools. A token works in one workspace, acts as you, and follows the same permissions as the app."
      actions={<DS.Button variant="secondary" size="sm" iconLeft="plus" onClick={() => setCreating(true)}>Create token</DS.Button>}
    >
      <Tokens v={v} />
      <div style={{ marginTop: '16px', display: 'flex', flexDirection: 'column', gap: '10px' }}>
        <Eyebrow>Endpoints</Eyebrow>
        <SecretBox label="Base URL" value={base} onCopied={() => v.ctrl.pushToast({ title: 'Copied' })} />
        <ul style={{ listStyle: 'none', margin: 0, padding: 0, display: 'flex', flexDirection: 'column', gap: '6px' }}>
          {ENDPOINTS.map(([method, path, what]) => (
            <li key={method + path} style={{ display: 'flex', gap: '8px', flexWrap: 'wrap', alignItems: 'baseline', minWidth: 0 }}>
              <code style={{ font: 'var(--type-mono)', fontWeight: 600, minWidth: '48px' }}>{method}</code>
              <code style={{ font: 'var(--type-mono)', overflowWrap: 'anywhere', minWidth: 0 }}>{path}</code>
              <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)', overflowWrap: 'anywhere' }}>{what}</span>
            </li>
          ))}
        </ul>
        <CodeBlock v={v} label="Example" code={`curl -H "Authorization: Bearer tk_…" "${base}/tasks?mine=1&due=today"`} />
        <Meta>Requests are rate-limited per token. Errors come back as JSON with a message.</Meta>
      </div>
      <CreateTokenDialog v={v} open={creating} onClose={() => setCreating(false)} />
    </Section>
  );
}

function Tokens({ v }) {
  const { S } = useWs(v);
  const rows = useQuery(api.rest.listTokens, {});
  const revoke = useMutation(api.rest.revokeToken);
  const [ask, confirmDialog] = useConfirm();
  if (rows === undefined) return <Loading />;
  if (!rows.length) return <Meta>No tokens yet.</Meta>;
  const confirmRevoke = (t) => ask({
    title: 'Revoke ' + t.name + '?',
    description: 'Anything using this token stops working right away. This can’t be undone.',
    confirmLabel: 'Revoke token',
    onConfirm: () => run(v, () => revoke({ id: t.id }), { ok: 'Token revoked', fail: 'Couldn’t revoke the token' }),
  });
  return (
    <div>
      {rows.map((t, i) => (
        <Row
          key={t.id}
          first={i === 0}
          ctx={v.ctrl.ctxKey('row:token:' + t.id, [
            { label: 'Copy token prefix', icon: 'copy', onSelect: () => { if (navigator.clipboard) navigator.clipboard.writeText(t.prefix).catch(() => {}); v.ctrl.pushToast({ title: 'Copied' }); } },
            { separator: true },
            { label: 'Revoke token', icon: 'x', tone: 'danger', onSelect: () => confirmRevoke(t) },
          ])}
          title={t.name}
          meta={[(S.workspaces[t.wsId] && S.workspaces[t.wsId].name) || 'Another workspace', t.prefix + '…', 'created ' + relDate(t.createdAt), 'last used ' + relDate(t.lastUsedAt)].join(' · ')}
        >
          <DS.Tag size="sm" tone={t.scope === 'write' ? 'peach' : 'blue'}>{t.scope === 'write' ? 'Read & write' : 'Read'}</DS.Tag>
          <DS.Button variant="destructive-subtle" size="sm" onClick={() => confirmRevoke(t)}>Revoke</DS.Button>
        </Row>
      ))}
      {confirmDialog}
    </div>
  );
}

function CreateTokenDialog({ v, open, onClose }) {
  const { S, wsId, meId } = useWs(v);
  const createToken = useMutation(api.rest.createToken);
  const workspaces = Object.entries(S.workspaces)
    .filter(([, w]) => !w.invitedOnly && (w.memberIds || []).indexOf(meId) >= 0)
    .map(([id, w]) => ({ value: id, label: w.name }));
  const [name, setName] = useState('');
  const [ws, setWs] = useState(wsId);
  const [scope, setScope] = useState('read');
  const [saving, setSaving] = useState(false);
  const [token, setToken] = useState(null);

  const close = () => { setName(''); setWs(wsId); setScope('read'); setToken(null); onClose(); };
  const submit = async () => {
    setSaving(true);
    const r = await run(v, () => createToken({ wsId: ws, name: name.trim(), scope }), { fail: 'Couldn’t create the token' });
    setSaving(false);
    if (r) setToken(r.token);
  };

  if (token) {
    return (
      <DS.Dialog open={open} width={540} title="Token created" description="Copy it now. It isn’t shown again." onClose={close} footer={<DS.Button variant="primary" onClick={close}>Done</DS.Button>}>
        <SecretBox label="API token" value={token} onCopied={() => v.ctrl.pushToast({ title: 'Copied' })} />
      </DS.Dialog>
    );
  }
  return (
    <DS.Dialog
      open={open}
      title="Create API token"
      onClose={close}
      footer={(
        <>
          <DS.Button variant="subtle" onClick={close}>Cancel</DS.Button>
          <DS.Button variant="primary" loading={saving} disabled={!name.trim() || !ws} onClick={submit}>Create token</DS.Button>
        </>
      )}
    >
      <div style={{ display: 'flex', flexDirection: 'column', gap: '14px' }}>
        <DS.Input label="Name" placeholder="Weekly report script" value={name} maxLength={80} onChange={(e) => setName(e.target.value)} />
        <DS.Select label="Workspace" value={ws} options={workspaces} onChange={setWs} />
        <DS.Select label="Access" value={scope} options={SCOPES} onChange={setScope} />
      </div>
    </DS.Dialog>
  );
}
