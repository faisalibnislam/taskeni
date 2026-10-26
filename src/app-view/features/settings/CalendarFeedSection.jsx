/* Settings → Notifications → Calendar feed: a private iCal link of tasks assigned to me. */
import { useState } from 'react';
import { useMutation, useQuery } from 'convex/react';
import { api } from '../../../../convex/_generated/api';
import { DS } from '@/ds';
import { BrandIcon } from './BrandIcon';
import { Section, Row, Note, SecretBox } from '../ui';
import { Actions, Loading, Steps, run, useConfirm } from './shared';

const DESCRIPTION = 'Subscribe to the tasks assigned to you, by due date, in Apple Calendar, Google Calendar, or Outlook. Calendars refresh on their own schedule, often every few hours.';

function FeedLink({ v, url, onDone }) {
  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: '14px' }}>
      <Note tone="warning">Copy the link now. It isn’t shown again. Anyone with it can see your assigned tasks, so keep it private.</Note>
      <SecretBox label="Calendar link" value={url} onCopied={() => v.ctrl.pushToast({ title: 'Copied' })} />
      <Steps items={[
        <><strong>Apple Calendar:</strong> File → New Calendar Subscription, then paste the link.</>,
        <><strong>Google Calendar:</strong> Other calendars → + → From URL, then paste the link.</>,
        <><strong>Outlook:</strong> Add calendar → Subscribe from web, then paste the link.</>,
      ]} />
      <Actions><DS.Button variant="primary" size="sm" onClick={onDone}>Done</DS.Button></Actions>
    </div>
  );
}

export function CalendarFeedSection({ v }) {
  const status = useQuery(api.platform.icalStatus, {});
  const create = useMutation(api.platform.createIcalFeed);
  const revoke = useMutation(api.platform.revokeIcalFeed);
  const [url, setUrl] = useState(null);
  const [busy, setBusy] = useState(false);
  const [ask, confirmDialog] = useConfirm();

  const makeLink = async () => {
    setBusy(true);
    const r = await run(v, () => create({}), { fail: 'Couldn’t create the calendar link' });
    setBusy(false);
    if (r) setUrl(r.url);
  };
  const regenerate = () => ask({
    title: 'Get a new calendar link?',
    description: 'The old link stops working. Calendars subscribed to it stop updating until you subscribe with the new one.',
    confirmLabel: 'New link',
    onConfirm: makeLink,
  });
  const confirmRevoke = () => ask({
    title: 'Turn off the calendar link?',
    description: 'The link stops working and subscribed calendars stop updating.',
    confirmLabel: 'Turn off',
    onConfirm: () => run(v, () => revoke({}), { ok: 'Calendar link turned off', fail: 'Couldn’t turn off the link' }),
  });

  let body;
  if (url) body = <FeedLink v={v} url={url} onDone={() => setUrl(null)} />;
  else if (status === undefined) body = <Loading />;
  else if (status.enabled) {
    body = (
      <Row first title="Calendar link is on" meta="The link is shown only when it’s created. Get a new one if you’ve lost it.">
        <DS.Button variant="secondary" size="sm" loading={busy} onClick={regenerate}>New link</DS.Button>
        <DS.Button variant="destructive-subtle" size="sm" onClick={confirmRevoke}>Turn off</DS.Button>
      </Row>
    );
  } else {
    body = <DS.Button variant="secondary" size="sm" iconLeft="calendar" loading={busy} onClick={makeLink}>Create calendar link</DS.Button>;
  }

  return (
    <Section icon={<BrandIcon kind="calendar" />} title="Calendar feed" description={DESCRIPTION}>
      {body}
      {confirmDialog}
    </Section>
  );
}
