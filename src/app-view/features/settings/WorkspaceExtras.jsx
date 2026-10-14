/* Settings → This workspace (appended): AI helpers and email-to-task. */
import { useState } from 'react';
import { useMutation, useQuery } from 'convex/react';
import { api } from '../../../../convex/_generated/api';
import { DS } from '@/ds';
import { Section, Note } from '../ui';
import { Loading, Meta, run, useWs } from './shared';

const CAPS = [500_000, 2_000_000, 5_000_000, 10_000_000];
const short = (n) => (n >= 1e6 ? n / 1e6 + 'M' : n / 1e3 + 'k');
const startOfMinute = () => Math.floor(Date.now() / 60e3) * 60e3;

function AiSection({ v }) {
  const { wsId } = useWs(v);
  const [now] = useState(startOfMinute);
  const status = useQuery(api.ai.status, wsId ? { wsId, now } : 'skip');
  const setEnabled = useMutation(api.ai.setEnabled);
  const description = 'Summaries, catch-ups, and suggestions you review before anything changes. Uses Google Gemini. When off, no workspace data is sent to the AI provider.';

  if (status === undefined) return <Section title="AI helpers" description={description}><Loading /></Section>;
  if (!status.configured) return <Section title="AI helpers" description={description}><Note>Add GEMINI_API_KEY to enable AI on this server.</Note></Section>;

  const save = (patch, ok) => run(v, () => setEnabled({ wsId, enabled: status.enabled, ...patch }), { ok, fail: 'Couldn’t save AI settings' });
  const capOptions = (CAPS.includes(status.cap) ? CAPS : CAPS.concat([status.cap]).sort((a, b) => a - b))
    .map((n) => ({ value: String(n), label: short(n) + ' tokens a month' }));

  return (
    <Section title="AI helpers" description={description}>
      <div style={{ display: 'flex', flexDirection: 'column', gap: '14px' }}>
        <DS.Switch
          label="Turn on AI helpers for this workspace"
          checked={status.enabled}
          disabled={!status.canManage}
          onChange={(e) => save({ enabled: e.target.checked }, e.target.checked ? 'AI helpers on' : 'AI helpers off')}
        />
        {status.used !== null && status.used !== undefined ? (
          <div style={{ maxWidth: '420px' }}>
            <DS.ProgressBar value={status.used} max={status.cap} tone={status.used >= status.cap ? 'warning' : 'accent'} size="sm" />
            <Meta style={{ marginTop: '6px' }}>{status.used.toLocaleString()} of {status.cap.toLocaleString()} tokens this month</Meta>
          </div>
        ) : null}
        {status.canManage ? (
          <DS.Select label="Monthly limit" value={String(status.cap)} options={capOptions} onChange={(val) => save({ monthlyTokenCap: Number(val) }, 'Monthly limit saved')} />
        ) : (
          <Note>Ask an owner or admin to change AI settings.</Note>
        )}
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
