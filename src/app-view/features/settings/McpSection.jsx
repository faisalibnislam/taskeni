/* Settings → API and agents → MCP connector: setup guides, connected agents, agent API keys. */
import { useState } from 'react';
import { useAction, useMutation, useQuery } from 'convex/react';
import { api } from '../../../../convex/_generated/api';
import { DS } from '@/ds';
import { BrandIcon } from './BrandIcon';
import { Section, Row, Note, SecretBox, Eyebrow, relDate } from '../ui';
import { CodeBlock, Loading, Meta, Steps, run, useConfirm } from './shared';

const SCOPE_CHOICES = [
  { value: 'read', label: 'Read only', scopes: ['tasks:read'] },
  { value: 'write', label: 'Read & write', scopes: ['tasks:read', 'tasks:write'] },
];
const scopeLabel = (s) => (s === 'tasks:read' ? 'read' : s === 'tasks:write' ? 'write' : s);

function Guide({ title, icon, children }) {
  return (
    <div style={{ padding: '12px 0', borderTop: '1px solid var(--border-subtle)', display: 'flex', flexDirection: 'column', gap: '8px', minWidth: 0 }}>
      <div style={{ display: 'flex', alignItems: 'center', gap: '8px', font: 'var(--weight-medium) var(--text-sm)/1.35 var(--font-core)', color: 'var(--text-primary)' }}>
        {icon ? <BrandIcon kind={icon} size={22} /> : null}
        {title}
      </div>
      {children}
    </div>
  );
}

export function McpSection({ v, site }) {
  const url = site + '/mcp';
  const [creating, setCreating] = useState(false);
  const cursor = JSON.stringify({ mcpServers: { taskeni: { url } } }, null, 2);
  return (
    <Section
      title="Agents (MCP)"
      icon={<BrandIcon kind="agents" />}
      description="Let Claude, ChatGPT, Cursor, or Claude Code read and update your tasks. Agents act as you, see only what you can see, and can’t delete anything."
      actions={<DS.Button variant="secondary" size="sm" iconLeft="plus" onClick={() => setCreating(true)}>Create agent API key</DS.Button>}
    >
      <div style={{ display: 'flex', flexDirection: 'column', gap: '4px' }}>
        <SecretBox label="MCP server URL" value={url} onCopied={() => v.ctrl.pushToast({ title: 'Copied' })} />
        <Meta style={{ marginTop: '6px' }}>When an agent connects, Taskeni asks you to approve it and choose read or read & write access.</Meta>
      </div>
      <div style={{ marginTop: '12px' }}>
        <Guide title="Claude" icon="claude">
          <Steps items={['Open Settings → Connectors → Add custom connector.', 'Name it Taskeni and paste the server URL.', 'Connect, then approve it in Taskeni.']} />
        </Guide>
        <Guide title="ChatGPT" icon="chatgpt">
          <Steps items={['Turn on developer mode in ChatGPT’s settings.', 'Create a connector and paste the server URL.', 'ChatGPT opens Taskeni so you can approve it.']} />
        </Guide>
        <Guide title="Claude Code" icon="claudeCode">
          <CodeBlock v={v} code={`claude mcp add --transport http taskeni ${url}`} />
          <Meta>Run /mcp in Claude Code to sign in through your browser, or use an agent API key with the header shown when you create one.</Meta>
        </Guide>
        <Guide title="Cursor" icon="cursor">
          <CodeBlock v={v} label="Add to .cursor/mcp.json" code={cursor} />
        </Guide>
      </div>
      <div style={{ marginTop: '8px' }}>
        <Eyebrow>Connected agents</Eyebrow>
        <Connections v={v} />
      </div>
      <CreateKeyDialog v={v} open={creating} onClose={() => setCreating(false)} />
    </Section>
  );
}

function Connections({ v }) {
  const rows = useQuery(api.mcp.listConnections, {});
  const revoke = useMutation(api.mcp.revokeConnection);
  const [ask, confirmDialog] = useConfirm();
  if (rows === undefined) return <Loading />;
  if (!rows.length) return <Meta>No agents connected yet.</Meta>;
  const disconnect = (c) => ask({
    title: 'Disconnect ' + (c.name || 'this agent') + '?',
    description: 'It loses access to Taskeni right away. You can connect it again later.',
    confirmLabel: 'Disconnect',
    onConfirm: () => run(v, () => revoke({ id: c.id }), { ok: 'Agent disconnected', fail: 'Couldn’t disconnect the agent' }),
  });
  return (
    <div>
      {rows.map((c, i) => (
        <Row
          key={c.id}
          first={i === 0}
          ctx={v.ctrl.ctxKey('row:mcp:' + c.id, [{ label: 'Disconnect', icon: 'x', tone: 'danger', onSelect: () => disconnect(c) }])}
          title={c.name || (c.kind === 'apiKey' ? 'API key' : 'Agent')}
          meta={(c.kind === 'apiKey' ? 'API key' : 'Signed in with OAuth') + ' · added ' + relDate(c.createdAt) + ' · last used ' + relDate(c.lastUsedAt)}
        >
          {c.scopes.map((s) => <DS.Tag key={s} size="sm" tone={s === 'tasks:write' ? 'peach' : 'blue'}>{scopeLabel(s)}</DS.Tag>)}
          <DS.Button variant="destructive-subtle" size="sm" onClick={() => disconnect(c)}>Disconnect</DS.Button>
        </Row>
      ))}
      {confirmDialog}
    </div>
  );
}

function CreateKeyDialog({ v, open, onClose }) {
  const createApiKey = useAction(api.mcp.createApiKey);
  const [name, setName] = useState('');
  const [scope, setScope] = useState('read');
  const [saving, setSaving] = useState(false);
  const [made, setMade] = useState(null);

  const close = () => { setName(''); setScope('read'); setMade(null); onClose(); };
  const submit = async () => {
    setSaving(true);
    const scopes = SCOPE_CHOICES.find((c) => c.value === scope).scopes;
    const r = await run(v, () => createApiKey({ name: name.trim() || 'Agent key', scopes }), { fail: 'Couldn’t create the key' });
    setSaving(false);
    if (r) setMade(r);
  };

  if (made) {
    return (
      <DS.Dialog open={open} width={560} title="Agent API key created" description="Copy the key now. It isn’t shown again." onClose={close} footer={<DS.Button variant="primary" onClick={close}>Done</DS.Button>}>
        <div style={{ display: 'flex', flexDirection: 'column', gap: '14px' }}>
          <SecretBox label="API key" value={made.apiKey} onCopied={() => v.ctrl.pushToast({ title: 'Copied' })} />
          <CodeBlock v={v} label="Claude Code" code={`claude mcp add --transport http taskeni ${made.url} --header "Authorization: Bearer ${made.apiKey}"`} />
          <Note>Anyone with this key can act as you within its access. Disconnect it below if it leaks.</Note>
        </div>
      </DS.Dialog>
    );
  }
  return (
    <DS.Dialog
      open={open}
      title="Create agent API key"
      description="For agents that can’t sign in through a browser."
      onClose={close}
      footer={(
        <>
          <DS.Button variant="subtle" onClick={close}>Cancel</DS.Button>
          <DS.Button variant="primary" loading={saving} onClick={submit}>Create key</DS.Button>
        </>
      )}
    >
      <div style={{ display: 'flex', flexDirection: 'column', gap: '14px' }}>
        <DS.Input label="Name" placeholder="Claude Code on my laptop" value={name} maxLength={80} onChange={(e) => setName(e.target.value)} />
        <DS.Select label="Access" value={scope} options={SCOPE_CHOICES} onChange={setScope} />
      </div>
    </DS.Dialog>
  );
}
