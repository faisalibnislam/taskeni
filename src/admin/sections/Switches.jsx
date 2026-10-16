/*
 * Admin → Switches & banner: the app-wide switches (convex/lib/settings.ts FLAG_INFO, enforced in
 * auth, AI, smart search, inbound mail and billing) and the announcement banner shown at the top
 * of the app (src/app-view/features/AnnouncementBanner.jsx). Saved in appSettings; audited.
 */
import { useState } from 'react';
import { useMutation, useQuery } from 'convex/react';
import { api } from '../../../convex/_generated/api';
import { DS } from '@/ds';
import { AnnouncementBar } from '@/app-view/features/AnnouncementBanner';
import { Card, Loading, Note, Page, Pill, fmtDateTime, useConfirm, useMinute, useRun } from '../ui';

const MAX = 200;

// What turning a switch off does, for the confirm dialog.
const OFF_EFFECT = {
  signups: 'Nobody can create a new account until you turn this back on. People who already have one can still sign in.',
  ai: 'Keni AI stops at once in every workspace: the panel, helpers and Keni AI search.',
  emailToTask: 'Mail sent to board addresses is dropped instead of becoming tasks.',
  checkout: 'Nobody can start a paid plan or buy Keni AI credits. Existing subscriptions keep working.',
};

export default function Switches() {
  const now = useMinute();
  const data = useQuery(api.admin.ops.settings, { now });
  return (
    <Page title="Switches & banner" subtitle="Turn parts of Taskeni off for everyone, and show a short message at the top of the app.">
      {data === undefined ? <Loading /> : (
        <>
          <Flags data={data} />
          <Banner key={data.announcement ? `${data.announcement.updatedAt}` : 'none'} current={data.announcement} now={now} />
        </>
      )}
    </Page>
  );
}

/* ───────── switches ───────── */

function Flags({ data }) {
  const setFlag = useMutation(api.admin.ops.setFlag);
  const run = useRun();
  const [ask, dialog] = useConfirm();
  const [busy, setBusy] = useState('');

  const flip = async (f, on) => {
    setBusy(f.key);
    await run(() => setFlag({ key: f.key, on }), { ok: `${f.label} ${on ? 'on' : 'off'}` });
    setBusy('');
  };
  const onChange = (f, on) => {
    if (on) { flip(f, true); return; }
    ask({
      title: `Turn off ${f.label.toLowerCase()}?`,
      description: OFF_EFFECT[f.key] || f.description,
      confirmLabel: 'Turn off',
      danger: true,
      onConfirm: () => flip(f, false),
    });
  };

  return (
    <Card
      title="Switches"
      description={data.flagsUpdatedAt ? `Last changed ${fmtDateTime(data.flagsUpdatedAt)}${data.flagsUpdatedBy ? ` by ${data.flagsUpdatedBy}` : ''}.` : 'All on, as Taskeni ships.'}
    >
      <div style={{ display: 'flex', flexDirection: 'column' }}>
        {data.flags.map((f, i) => (
          <div key={f.key} style={{ display: 'flex', alignItems: 'flex-start', gap: 12, padding: '12px 0', borderTop: i ? '1px solid var(--border-subtle)' : 'none' }}>
            <div style={{ flex: '1 1 auto', minWidth: 0 }}>
              <div style={{ display: 'flex', alignItems: 'center', gap: 8, flexWrap: 'wrap' }}>
                <span style={{ font: 'var(--type-body-sm)', fontWeight: 600, color: 'var(--text-primary)' }}>{f.label}</span>
                {!f.on ? <Pill tone="red">Off</Pill> : null}
              </div>
              <div style={{ marginTop: 2, font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{f.description}</div>
            </div>
            <DS.Switch checked={f.on} disabled={busy === f.key} onChange={(e) => onChange(f, e.target.checked)} label={<span className="tk-sr">{f.label}</span>} />
          </div>
        ))}
      </div>
      <style>{'.tk-sr { position: absolute; width: 1px; height: 1px; overflow: hidden; clip: rect(0 0 0 0); white-space: nowrap; }'}</style>
      {dialog}
    </Card>
  );
}

/* ───────── announcement ───────── */

const pad = (n) => String(n).padStart(2, '0');
/** ms → value for <input type="datetime-local"> in local time. */
function toLocalInput(ms) {
  if (!ms) return '';
  const d = new Date(ms);
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(d.getHours())}:${pad(d.getMinutes())}`;
}

function Banner({ current, now }) {
  const publish = useMutation(api.admin.ops.setAnnouncement);
  const clear = useMutation(api.admin.ops.clearAnnouncement);
  const run = useRun();
  const [ask, dialog] = useConfirm();
  const [text, setText] = useState(current?.text || '');
  const [tone, setTone] = useState(current?.tone || 'info');
  const [link, setLink] = useState(current?.link || '');
  const [until, setUntil] = useState(toLocalInput(current?.until));
  const [busy, setBusy] = useState(false);

  const clean = text.replace(/\s+/g, ' ').trim();
  const linkError = link.trim() && !/^https:\/\/[^\s/]+\.[^\s]+$/i.test(link.trim()) ? 'Use a full https:// link.' : '';
  const untilMs = until ? new Date(until).getTime() : null;
  const untilError = untilMs !== null && !(untilMs > now) ? 'Pick a time in the future.' : '';
  const tooLong = clean.length > MAX;
  const canPublish = clean && !tooLong && !linkError && !untilError;
  const unchanged = current && clean === current.text && tone === current.tone && (link.trim() || null) === (current.link ? current.link : null) && (untilMs || null) === (current.until || null);

  const onPublish = () => ask({
    title: current ? 'Update the banner?' : 'Publish the banner?',
    description: 'Everyone using the app sees it at the top of the screen within a minute.',
    confirmLabel: current ? 'Update' : 'Publish',
    onConfirm: async () => {
      setBusy(true);
      await run(() => publish({ text: clean, tone, link: link.trim() || undefined, until: untilMs || undefined }), { ok: 'Banner published' });
      setBusy(false);
    },
  });
  const onClear = () => ask({
    title: 'Take the banner down?',
    description: 'It disappears from the app for everyone.',
    confirmLabel: 'Take down',
    danger: true,
    onConfirm: () => run(() => clear({}), { ok: 'Banner removed' }),
  });

  let state = <Pill tone="gray">Not showing</Pill>;
  if (current) state = current.expired ? <Pill tone="amber">Expired</Pill> : <Pill tone="green">Showing</Pill>;

  return (
    <Card
      title="Announcement banner"
      description={current ? `Published ${fmtDateTime(current.updatedAt)}${current.updatedBy ? ` by ${current.updatedBy}` : ''}${current.until ? `, ${current.expired ? 'ended' : 'shows until'} ${fmtDateTime(current.until)}` : ''}.` : 'A short line at the top of the app, for maintenance or news. People can dismiss it.'}
      actions={state}
    >
      <div style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
        <DS.Textarea
          label="Message"
          value={text}
          onChange={(e) => setText(e.target.value)}
          rows={2}
          maxLength={MAX}
          placeholder="Taskeni will be read-only for 10 minutes tonight at 22:00 UTC."
          error={tooLong ? `Keep it to ${MAX} characters.` : undefined}
        />
        <div>
          <div style={{ marginBottom: 6, font: 'var(--type-label)', color: 'var(--text-secondary)' }}>Tone</div>
          <DS.SegmentedControl size="sm" value={tone} onChange={setTone} options={[{ value: 'info', label: 'Info' }, { value: 'warning', label: 'Warning' }]} />
        </div>
        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(min(100%, 240px), 1fr))', gap: 12 }}>
          <DS.Input label="Link (optional)" value={link} onChange={(e) => setLink(e.target.value)} placeholder="https://taskeni.app/status" error={linkError || undefined} type="url" inputMode="url" />
          <DS.Input label="Show until (optional)" value={until} onChange={(e) => setUntil(e.target.value)} type="datetime-local" error={untilError || undefined} hint="Your local time. Empty means until you take it down." />
        </div>
        <div>
          <div style={{ marginBottom: 6, font: 'var(--type-label)', color: 'var(--text-secondary)' }}>Preview</div>
          {clean ? (
            <div style={{ display: 'flex', justifyContent: 'center', padding: 16, borderRadius: 'var(--radius-xl)', background: 'var(--surface-sunken, var(--surface-subtle))' }}>
              <AnnouncementBar preview text={clean.slice(0, MAX)} tone={tone} link={link.trim() && !linkError ? link.trim() : null} onDismiss={() => {}} />
            </div>
          ) : <Note>Write a message to see the preview.</Note>}
        </div>
        <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
          <DS.Button variant="primary" loading={busy} disabled={!canPublish || unchanged} onClick={onPublish}>{current ? 'Update banner' : 'Publish banner'}</DS.Button>
          {current ? <DS.Button variant="secondary" onClick={onClear}>Take down</DS.Button> : null}
        </div>
      </div>
      {dialog}
    </Card>
  );
}
