/* Settings → Notifications (appended): email cadence, desktop notifications, calendar feed. */
import { useState } from 'react';
import { DS } from '@/ds';
import { Section } from '../ui';
import { Meta, run, setPref } from './shared';
import { CalendarFeedSection } from './CalendarFeedSection';

const EMAIL_OPTIONS = [
  { value: 'daily', label: 'Daily digest at 8:00' },
  { value: 'instant', label: 'Every notification' },
  { value: 'off', label: 'Off' },
];

function EmailSection({ v }) {
  const prefs = v.ctrl.S.prefs || {};
  const value = EMAIL_OPTIONS.some((o) => o.value === prefs.email) ? prefs.email : 'daily';
  const set = (next) => setPref(v.ctrl, 'email', next);
  return (
    <Section title="Email" description="What reaches your inbox outside Taskeni. The digest arrives at 8:00 in your personal time zone.">
      <DS.Select label="Email me" value={value} options={EMAIL_OPTIONS} onChange={set} />
      <Meta style={{ marginTop: '8px' }}>Invitations and security emails are always sent.</Meta>
    </Section>
  );
}

const pushApi = () => (typeof window !== 'undefined' ? window.taskeniPush : undefined);

function BrowserPermission({ v }) {
  const [, rerender] = useState(0);
  const [busy, setBusy] = useState(false);
  const push = pushApi();
  if (!push || !push.supported()) return <Meta>Not available in this browser.</Meta>;
  const permission = push.permission();
  const act = async (fn, fail) => {
    setBusy(true);
    await run(v, fn, { fail });
    setBusy(false);
    rerender((n) => n + 1);
  };
  if (permission === 'denied') return <Meta>Blocked in this browser. Allow notifications for Taskeni in the browser’s site settings, then reload.</Meta>;
  if (permission === 'granted') {
    return (
      <div style={{ display: 'flex', gap: '10px', alignItems: 'center', flexWrap: 'wrap' }}>
        <Meta>On in this browser.</Meta>
        <DS.Button variant="subtle" size="sm" loading={busy} onClick={() => act(() => push.disable(), 'Couldn’t turn off notifications here')}>Turn off here</DS.Button>
      </div>
    );
  }
  const enable = () => act(async () => {
    const ok = await push.enable();
    if (!ok) v.ctrl.pushToast({ title: 'Notifications not allowed', description: 'The browser didn’t grant permission.' });
  }, 'Couldn’t turn on notifications');
  return (
    <div style={{ display: 'flex', gap: '10px', alignItems: 'center', flexWrap: 'wrap' }}>
      <DS.Button variant="secondary" size="sm" iconLeft="bell" loading={busy} onClick={enable}>Enable in this browser</DS.Button>
      <Meta>Your browser will ask for permission.</Meta>
    </div>
  );
}

function DesktopSection({ v }) {
  const on = (v.ctrl.S.prefs || {}).push !== false;
  const set = (e) => setPref(v.ctrl, 'push', e.target.checked);
  return (
    <Section title="Desktop notifications" description="A system notification when you’re mentioned, assigned, or something is due, even when Taskeni is in the background.">
      <div style={{ display: 'flex', flexDirection: 'column', gap: '12px' }}>
        <DS.Switch label="Send desktop notifications" description="Applies to every browser where you’ve enabled them." checked={on} onChange={set} />
        {on ? <BrowserPermission v={v} /> : null}
      </div>
    </Section>
  );
}

export function NotificationsExtras({ v }) {
  return (
    <>
      <EmailSection v={v} />
      <DesktopSection v={v} />
      <CalendarFeedSection v={v} />
    </>
  );
}
