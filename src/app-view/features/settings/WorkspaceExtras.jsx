/* Settings → This workspace (appended): Keni AI and email-to-task. */
import { useState } from 'react';
import { useMutation, useQuery } from 'convex/react';
import { api } from '../../../../convex/_generated/api';
import { DS } from '@/ds';
import { Section, Note } from '../ui';
import { Loading, Meta, run, useWs } from './shared';

const fmt = (n) => Math.round(n).toLocaleString();
const startOfMinute = () => Math.floor(Date.now() / 60e3) * 60e3;

function AiSection({ v }) {
  const { wsId } = useWs(v);
  const [now] = useState(startOfMinute);
  const status = useQuery(api.ai.status, wsId ? { wsId, now } : 'skip');
  const setEnabled = useMutation(api.ai.setEnabled);
  const description = 'Catch-ups, summaries, suggested steps, Keni AI search and the Keni AI panel (⌘J). You review every suggestion before anything changes. While it’s off, nothing from this workspace is sent anywhere.';

  if (status === undefined) return <Section id="keni-ai-settings" title="Keni AI" description={description}><Loading /></Section>;
  if (!status.configured) return <Section id="keni-ai-settings" title="Keni AI" description={description}><Note>Keni AI isn’t set up on this server yet.</Note></Section>;

  const save = (patch, ok) => run(v, () => setEnabled({ wsId, enabled: status.enabled, ...patch }), { ok, fail: 'Couldn’t save Keni AI settings' });

  return (
    <Section id="keni-ai-settings" title="Keni AI" description={description}>
      <div style={{ display: 'flex', flexDirection: 'column', gap: '14px' }}>
        <DS.Switch
          label="Turn on Keni AI for this workspace"
          checked={status.enabled}
          disabled={!status.canManage}
          onChange={(e) => save({ enabled: e.target.checked }, e.target.checked ? 'Keni AI on' : 'Keni AI off')}
        />
        {status.canManage && status.allowance !== null ? (
          <div style={{ maxWidth: '420px' }}>
            <DS.ProgressBar value={Math.min(status.used, status.allowance)} max={Math.max(1, status.allowance)} tone={status.used >= status.allowance ? 'warning' : 'accent'} size="sm" />
            <Meta style={{ marginTop: '6px' }}>
              {fmt(status.used)} of {fmt(status.allowance)} Keni AI credits used this month on the {status.planName} plan
              {status.topup > 0 ? ` · ${fmt(status.topup)} top-up credits left` : ''}
            </Meta>
            <Meta style={{ marginTop: '4px' }}>
              Credits follow what each request costs; a quick helper uses a fraction of one, a long recap several. The allowance renews on the 1st.{' '}
              <button type="button" onClick={() => v.ctrl.go('/settings/billing')} style={{ padding: 0, border: 0, background: 'none', font: 'inherit', color: 'var(--text-link, inherit)', textDecoration: 'underline', cursor: 'pointer' }}>Plans and top-ups</button>
            </Meta>
          </div>
        ) : null}
        {!status.canManage ? <Note>Ask an owner or admin to change Keni AI settings.</Note> : null}
        {status.exhausted ? <Note>This month’s Keni AI credits are used up. Keni AI comes back on the 1st, or when an owner adds a top-up.</Note> : null}
      </div>
    </Section>
  );
}

function EmailToTaskSection() {
  return (
    <Section title="Email to task" description="Forward an email to a board and it becomes a task: the subject is the title, the message the description, and attachments come along.">
      <Note>Each board can have its own private address. Set it from the board’s menu. Only members who can see the board can send to it.</Note>
    </Section>
  );
}

export function WorkspaceExtras({ v }) {
  return (
    <>
      <AiSection v={v} />
      <EmailToTaskSection />
    </>
  );
}
