/* Settings → API & agents → Webhooks: signed outgoing event deliveries (owners and admins). */
import { useState } from 'react';
import { useMutation, useQuery } from 'convex/react';
import { api } from '../../../../convex/_generated/api';
import { DS } from '@/ds';
import { BrandIcon } from './BrandIcon';
import { Section, Note, SecretBox, Eyebrow, relDate } from '../ui';
import { Actions, CodeBlock, Loading, Meta, run, useConfirm } from './shared';

const DESCRIPTION = 'Send task, comment and time events to your own service as signed JSON. Failed deliveries retry for about 15 hours.';
const STATUS_TONE = { ok: 'green', pending: 'yellow', failed: 'red' };
const SIGNATURE_DOC = 'Taskeni-Signature: t=<unix>,v1=<hex HMAC-SHA256 of "<t>.<body>">';

export function WebhooksSection({ v, wsId, canManage }) {
  const data = useQuery(api.webhooks.list, canManage ? { wsId } : 'skip');
  const [adding, setAdding] = useState(false);

  if (!canManage) {
    return <Section icon={<BrandIcon kind="webhooks" />} title="Webhooks" description={DESCRIPTION}><Note>Ask an owner or admin to set up webhooks.</Note></Section>;
  }
  return (
    <Section icon={<BrandIcon kind="webhooks" />}
      title="Webhooks"
      description={DESCRIPTION}
      actions={<DS.Button variant="secondary" size="sm" iconLeft="plus" disabled={!data || data.hooks.length >= 10} onClick={() => setAdding(true)}>Add webhook</DS.Button>}
    >
      {data === undefined ? <Loading /> : data.hooks.length === 0 ? (
        <DS.EmptyState icon="link" title="No webhooks yet" description="Add one to get a POST request when tasks, comments or logged time change." />
      ) : (
        <div style={{ display: 'flex', flexDirection: 'column', gap: '12px' }}>
          {data.hooks.map((h) => <WebhookCard key={h.id} v={v} hook={h} />)}
        </div>
      )}
      <AddWebhookDialog v={v} wsId={wsId} open={adding} events={data?.events || []} onClose={() => setAdding(false)} />
    </Section>
  );
}

function WebhookCard({ v, hook }) {
  const update = useMutation(api.webhooks.update);
  const remove = useMutation(api.webhooks.remove);
  const test = useMutation(api.webhooks.test);
  const [showAll, setShowAll] = useState(false);
  const [testing, setTesting] = useState(false);
  const [ask, confirmDialog] = useConfirm();
  const deliveries = showAll ? hook.deliveries : hook.deliveries.slice(0, 5);

  const sendTest = async () => {
    setTesting(true);
    await run(v, () => test({ id: hook.id }), { ok: 'Test event sent', fail: 'Couldn’t send a test event' });
    setTesting(false);
  };
  const confirmDelete = () => ask({
    title: 'Delete this webhook?',
    description: 'Deliveries to ' + hook.url + ' stop, and its delivery log is removed.',
    confirmLabel: 'Delete webhook',
    onConfirm: () => run(v, () => remove({ id: hook.id }), { ok: 'Webhook deleted', fail: 'Couldn’t delete the webhook' }),
  });

  return (
    <div
      data-ctx={v.ctrl.ctxKey('row:hook:' + hook.id, [
        { label: 'Send a test event', icon: 'arrow-up-right', disabled: testing, onSelect: sendTest },
        { label: hook.active ? 'Pause' : 'Turn on', icon: hook.active ? 'x' : 'check', onSelect: () => run(v, () => update({ id: hook.id, active: !hook.active }), { fail: 'Couldn’t update the webhook' }) },
        { label: 'Copy URL', icon: 'link', onSelect: () => { if (navigator.clipboard) navigator.clipboard.writeText(hook.url).catch(() => {}); v.ctrl.pushToast({ title: 'URL copied' }); } },
        { separator: true },
        { label: 'Delete webhook', icon: 'trash', tone: 'danger', onSelect: confirmDelete },
      ])}
      style={{ padding: '16px', borderRadius: 'var(--radius-xl)', border: '1px solid var(--border-subtle)', background: 'var(--surface-subtle)', minWidth: 0 }}
    >
      <div style={{ display: 'flex', gap: '12px', flexWrap: 'wrap', alignItems: 'flex-start' }}>
        <div style={{ flex: '1 1 220px', minWidth: 0 }}>
          <div style={{ font: 'var(--weight-medium) var(--text-sm)/1.35 var(--font-core)', overflowWrap: 'anywhere' }}>{hook.url}</div>
          <Meta style={{ marginTop: '2px' }}>Secret {hook.secretHint} · added {relDate(hook.createdAt)}{hook.token ? ' by the API token ' + hook.token : hook.app ? ' by ' + hook.app : ''}</Meta>
        </div>
        <DS.Switch
          size="sm"
          label="Active"
          checked={hook.active}
          onChange={(e) => run(v, () => update({ id: hook.id, active: e.target.checked }), { fail: 'Couldn’t update the webhook' })}
        />
      </div>
      <Actions style={{ marginTop: '12px', gap: '8px' }}>
        {hook.events.map((e) => <DS.Tag key={e} size="sm">{e}</DS.Tag>)}
      </Actions>
      <div style={{ marginTop: '12px' }}>
        <Eyebrow>Recent deliveries</Eyebrow>
        {deliveries.length === 0 ? <Meta>None yet. Send a test to check your endpoint.</Meta> : (
          <ul style={{ listStyle: 'none', margin: 0, padding: 0, display: 'flex', flexDirection: 'column', gap: '8px' }}>
            {deliveries.map((d) => (
              <li key={d.id} style={{ display: 'flex', gap: '8px', alignItems: 'center', flexWrap: 'wrap', font: 'var(--type-meta)', color: 'var(--text-secondary)' }}>
                <DS.Tag size="sm" tone={STATUS_TONE[d.status] || 'gray'}>{d.status}</DS.Tag>
                <span>{d.event}</span>
                <span style={{ color: 'var(--text-tertiary)' }}>
                  {[d.responseCode ? 'HTTP ' + d.responseCode : null, d.attempts + (d.attempts === 1 ? ' attempt' : ' attempts'), relDate(d.at)].filter(Boolean).join(' · ')}
                </span>
                {d.lastError && d.status !== 'ok' ? <span style={{ color: 'var(--text-tertiary)', overflowWrap: 'anywhere' }}>{d.lastError}</span> : null}
              </li>
            ))}
          </ul>
        )}
        {hook.deliveries.length > 5 ? (
          <DS.Button variant="subtle" size="sm" style={{ marginTop: '8px' }} onClick={() => setShowAll(!showAll)}>
            {showAll ? 'Show fewer' : 'Show all ' + hook.deliveries.length}
          </DS.Button>
        ) : null}
      </div>
      <Actions style={{ marginTop: '12px' }}>
        <DS.Button variant="secondary" size="sm" loading={testing} disabled={!hook.active} onClick={sendTest}>Send test</DS.Button>
        <DS.Button variant="destructive-subtle" size="sm" iconLeft="trash" onClick={confirmDelete}>Delete</DS.Button>
      </Actions>
      {confirmDialog}
    </div>
  );
}

function AddWebhookDialog({ v, wsId, open, events, onClose }) {
  const create = useMutation(api.webhooks.create);
  const [url, setUrl] = useState('');
  const [chosen, setChosen] = useState(null);
  const [saving, setSaving] = useState(false);
  const [secret, setSecret] = useState(null);
  const picked = chosen || events;

  const close = () => { setUrl(''); setChosen(null); setSecret(null); onClose(); };
  const toggle = (e, on) => setChosen(on ? picked.concat([e]) : picked.filter((x) => x !== e));
  const submit = async () => {
    setSaving(true);
    const r = await run(v, () => create({ wsId, url: url.trim(), events: picked }), { fail: 'Couldn’t add the webhook' });
    setSaving(false);
    if (r) setSecret(r.secret);
  };

  if (secret) {
    return (
      <DS.Dialog
        open={open}
        width={540}
        title="Webhook added"
        description="Copy the signing secret now. It isn’t shown again."
        onClose={close}
        footer={<DS.Button variant="primary" onClick={close}>Done</DS.Button>}
      >
        <div style={{ display: 'flex', flexDirection: 'column', gap: '16px' }}>
          <SecretBox label="Signing secret" value={secret} onCopied={() => v.ctrl.pushToast({ title: 'Copied' })} />
          <div>
            <Eyebrow>Verifying deliveries</Eyebrow>
            <p style={{ font: 'var(--type-body-sm)', color: 'var(--text-secondary)', margin: '0 0 8px', textWrap: 'pretty' }}>
              Each request carries this header. Compute the HMAC with your secret over the timestamp, a dot, and the raw body, compare it with v1, and reject old timestamps.
            </p>
            <CodeBlock v={v} code={SIGNATURE_DOC} />
          </div>
        </div>
      </DS.Dialog>
    );
  }

  return (
    <DS.Dialog
      open={open}
      width={520}
      title="Add webhook"
      description="Gets a POST for each event you pick."
      onClose={close}
      footer={(
        <>
          <DS.Button variant="subtle" onClick={close}>Cancel</DS.Button>
          <DS.Button variant="primary" loading={saving} disabled={!url.trim() || !picked.length} onClick={submit}>Add webhook</DS.Button>
        </>
      )}
    >
      <div style={{ display: 'flex', flexDirection: 'column', gap: '16px' }}>
        <DS.Input label="Endpoint URL" type="url" placeholder="https://example.com/taskeni" value={url} onChange={(e) => setUrl(e.target.value)} hint="Must use https://." />
        <fieldset style={{ border: 'none', margin: 0, padding: 0, minWidth: 0 }}>
          <legend style={{ padding: 0, marginBottom: '8px', font: 'var(--type-label)', color: 'var(--text-secondary)' }}>Events</legend>
          <div style={{ display: 'grid', gap: '8px', gridTemplateColumns: 'repeat(auto-fit, minmax(160px, 1fr))' }}>
            {events.map((e) => <DS.Checkbox key={e} label={e} checked={picked.includes(e)} onChange={(ev) => toggle(e, ev.target.checked)} />)}
          </div>
        </fieldset>
      </div>
    </DS.Dialog>
  );
}
