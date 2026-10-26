/* Settings → Integrations → GitHub: pull request linking through a repository webhook. */
import { useState } from 'react';
import { useMutation } from 'convex/react';
import { api } from '../../../../convex/_generated/api';
import { DS } from '@/ds';
import { BrandIcon } from './BrandIcon';
import { Section, Row, Note, SecretBox, relDate } from '../ui';
import { Actions, Loading, Steps, run, useConfirm } from './shared';

const DESCRIPTION = 'Mention a task key like TSK-12 in a pull request’s title, branch, or description. The pull request then shows on that task with its state.';

/** The webhook URL and secret, shown once right after connecting. */
function WebhookSetup({ v, setup, onDone }) {
  const copied = () => v.ctrl.pushToast({ title: 'Copied' });
  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: '14px' }}>
      <Note tone="warning">Copy the secret now. It isn’t shown again; reconnect to get a new one.</Note>
      <Steps items={[
        'In GitHub, open the repository (or organization) → Settings → Webhooks → Add webhook.',
        <>Payload URL: paste the URL below.</>,
        <>Content type: <strong>application/json</strong>.</>,
        <>Secret: paste the secret below.</>,
        <>Under “Which events”, choose “Let me select individual events” and tick <strong>Pull requests</strong>.</>,
        'Save. GitHub sends a ping, and new pull requests that mention a task key link to it.',
      ]} />
      <SecretBox label="Payload URL" value={setup.webhookUrl} onCopied={copied} />
      <SecretBox label="Secret" value={setup.secret} onCopied={copied} />
      <Actions><DS.Button variant="primary" size="sm" onClick={onDone}>Done</DS.Button></Actions>
    </div>
  );
}

export function GitHubSection({ v, wsId, canManage, status }) {
  const connect = useMutation(api.github.connect);
  const configure = useMutation(api.github.configure);
  const disconnect = useMutation(api.github.disconnect);
  const [setup, setSetup] = useState(null);
  const [busy, setBusy] = useState(false);
  const [ask, confirmDialog] = useConfirm();

  if (status === undefined) return <Section icon={<BrandIcon kind="github" />} title="GitHub" description={DESCRIPTION}><Loading /></Section>;

  const doConnect = async () => {
    setBusy(true);
    const r = await run(v, () => connect({ wsId }), { fail: 'Couldn’t connect GitHub' });
    setBusy(false);
    if (r) setSetup(r);
  };

  const gh = status.github;
  if (setup) {
    return <Section icon={<BrandIcon kind="github" />} title="GitHub" description={DESCRIPTION}><WebhookSetup v={v} setup={setup} onDone={() => setSetup(null)} /></Section>;
  }
  if (!gh) {
    return (
      <Section icon={<BrandIcon kind="github" />}
        title="GitHub"
        description={DESCRIPTION}
        actions={canManage ? <DS.Button variant="primary" size="sm" loading={busy} onClick={doConnect}>Connect GitHub</DS.Button> : null}
      >
        {canManage ? null : <Note>GitHub isn’t connected. Ask an owner or admin to connect it.</Note>}
      </Section>
    );
  }

  const reconnect = () => ask({
    title: 'Create a new webhook secret?',
    description: 'The current secret stops working right away. Paste the new one into GitHub’s webhook settings.',
    confirmLabel: 'New secret',
    onConfirm: doConnect,
  });
  const confirmDisconnect = () => ask({
    title: 'Disconnect GitHub?',
    description: 'New pull requests stop linking to tasks. Links already on tasks stay. Remove the webhook in GitHub too.',
    confirmLabel: 'Disconnect',
    onConfirm: () => run(v, () => disconnect({ wsId }), { ok: 'GitHub disconnected', fail: 'Couldn’t disconnect GitHub' }),
  });

  return (
    <Section icon={<BrandIcon kind="github" />}
      title="GitHub"
      description={DESCRIPTION}
      actions={canManage ? (
        <>
          <DS.Button variant="secondary" size="sm" loading={busy} onClick={reconnect}>Reconnect</DS.Button>
          <DS.Button variant="destructive-subtle" size="sm" onClick={confirmDisconnect}>Disconnect</DS.Button>
        </>
      ) : null}
    >
      <Row first title="Webhook connected" meta={'Since ' + relDate(gh.connectedAt)}>
        <DS.Tag tone="green" size="sm" dot>Connected</DS.Tag>
      </Row>
      <div style={{ padding: '12px 0', borderTop: '1px solid var(--border-subtle)' }}>
        <DS.Switch
          label="Mark tasks done when a linked PR merges"
          description="Moves the task to the board’s completion list, acting as the person who connected GitHub."
          checked={gh.autoComplete}
          disabled={!canManage}
          onChange={(e) => run(v, () => configure({ wsId, autoComplete: e.target.checked }), { fail: 'Couldn’t save' })}
        />
      </div>
      <div style={{ paddingTop: '12px', borderTop: '1px solid var(--border-subtle)' }}>
        <SecretBox label="Payload URL" value={gh.webhookUrl} onCopied={() => v.ctrl.pushToast({ title: 'Copied' })} />
      </div>
      {canManage ? null : <div style={{ marginTop: '12px' }}><Note>Ask an owner or admin to change GitHub settings.</Note></div>}
      {confirmDialog}
    </Section>
  );
}
