/* Settings → Integrations → Slack: connect, choose events and boards, disconnect. */
import { useState } from 'react';
import { useMutation } from 'convex/react';
import { api } from '../../../../convex/_generated/api';
import { DS } from '@/ds';
import { BrandIcon } from './BrandIcon';
import { Section, Row, Note, Eyebrow, relDate } from '../ui';
import { Actions, Loading, Meta, run, useConfirm } from './shared';

export const SLACK_EVENT_LABELS = {
  'task.created': 'New tasks',
  'task.moved': 'Tasks moved',
  'task.completed': 'Completed',
  'comment.created': 'Comments',
};

function workspaceBoards(v, wsId) {
  const { S, T } = v.ctrl;
  return T.visibleBoards(S, S.session.userId).filter((b) => !b.archived && (!b.wsId || b.wsId === wsId));
}

export function SlackSection({ v, wsId, canManage, status }) {
  const startInstall = useMutation(api.slack.startInstall);
  const disconnect = useMutation(api.slack.disconnect);
  const [busy, setBusy] = useState(false);
  const [ask, confirmDialog] = useConfirm();

  const description = 'Post task updates to a Slack channel, unfurl task links, and turn a message into a task with the “Create task in Taskeni” shortcut.';
  if (status === undefined) return <Section icon={<BrandIcon kind="slack" />} title="Slack" description={description}><Loading /></Section>;
  if (!status.slackAvailable) {
    return (
      <Section icon={<BrandIcon kind="slack" />} title="Slack" description={description}>
        <Note>The Slack app isn’t configured on this server yet. See README → Slack app.</Note>
      </Section>
    );
  }

  const connect = async () => {
    setBusy(true);
    const r = await run(v, () => startInstall({ wsId }), { fail: 'Couldn’t start the Slack connection' });
    if (r && r.url) window.location.assign(r.url);
    else setBusy(false);
  };

  const slack = status.slack;
  if (!slack) {
    return (
      <Section icon={<BrandIcon kind="slack" />}
        title="Slack"
        description={description}
        actions={canManage ? <DS.Button variant="primary" size="sm" loading={busy} onClick={connect}>Connect Slack</DS.Button> : null}
      >
        {canManage ? null : <Note>Slack isn’t connected. Ask an owner or admin to connect it.</Note>}
      </Section>
    );
  }

  const confirmDisconnect = () => ask({
    title: 'Disconnect Slack?',
    description: 'Taskeni stops posting to #' + (slack.channelName || 'the channel').replace(/^#/, '') + ', link previews stop, and the message shortcut stops working.',
    confirmLabel: 'Disconnect',
    onConfirm: () => run(v, () => disconnect({ wsId }), { ok: 'Slack disconnected', fail: 'Couldn’t disconnect Slack' }),
  });

  return (
    <Section icon={<BrandIcon kind="slack" />}
      title="Slack"
      description={description}
      actions={canManage ? <DS.Button variant="destructive-subtle" size="sm" onClick={confirmDisconnect}>Disconnect</DS.Button> : null}
    >
      <Row first title={'Connected to ' + (slack.teamName || 'Slack')} meta={'Posts to #' + String(slack.channelName || '').replace(/^#/, '') + ' · connected ' + relDate(slack.connectedAt)}>
        <DS.Tag tone="green" size="sm" dot>Connected</DS.Tag>
      </Row>
      {canManage
        ? <SlackConfigForm key={slack.connectedAt} v={v} wsId={wsId} slack={slack} events={status.slackEvents} />
        : <SlackReadOnly v={v} wsId={wsId} slack={slack} />}
      {confirmDialog}
    </Section>
  );
}

function SlackReadOnly({ v, wsId, slack }) {
  const boards = workspaceBoards(v, wsId);
  const names = (slack.boardIds || []).map((id) => boards.find((b) => b.id === id)?.name).filter(Boolean);
  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: '10px', paddingTop: '8px' }}>
      <Eyebrow>Posts about</Eyebrow>
      <Actions>
        {(slack.events || []).length
          ? slack.events.map((e) => <DS.Tag key={e} size="sm">{SLACK_EVENT_LABELS[e] || e}</DS.Tag>)
          : <Meta>Nothing yet</Meta>}
      </Actions>
      <Meta>{names.length ? 'Boards: ' + names.join(', ') : 'All boards everyone in the workspace can see.'}</Meta>
      <Note>Ask an owner or admin to change what gets posted.</Note>
    </div>
  );
}

function SlackConfigForm({ v, wsId, slack, events }) {
  const configure = useMutation(api.slack.configure);
  const boards = workspaceBoards(v, wsId);
  const shared = boards.filter((b) => b.visibility !== 'private');
  const [chosen, setChosen] = useState(slack.events || []);
  const [allBoards, setAllBoards] = useState(!(slack.boardIds || []).length);
  const [boardIds, setBoardIds] = useState(slack.boardIds || []);
  const [defaultBoard, setDefaultBoard] = useState(slack.defaultBoardId || '');
  const [saving, setSaving] = useState(false);

  const toggleEvent = (e, on) => setChosen((cur) => (on ? cur.concat([e]) : cur.filter((x) => x !== e)));
  const toggleAll = (on) => {
    setAllBoards(on);
    if (!on && !boardIds.length) setBoardIds(shared.map((b) => b.id));
  };
  const noBoards = !allBoards && !boardIds.length;

  const save = async () => {
    setSaving(true);
    await run(v, () => configure({ wsId, events: chosen, boardIds: allBoards ? [] : boardIds, defaultBoardId: defaultBoard || null }), { ok: 'Slack settings saved', fail: 'Couldn’t save Slack settings' });
    setSaving(false);
  };

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: '16px', paddingTop: '12px', borderTop: '1px solid var(--border-subtle)' }}>
      <fieldset style={{ border: 'none', margin: 0, padding: 0, minWidth: 0 }}>
        <legend style={{ padding: 0 }}><Eyebrow>Post these events</Eyebrow></legend>
        <div style={{ display: 'flex', flexWrap: 'wrap', gap: '10px 20px' }}>
          {(events || Object.keys(SLACK_EVENT_LABELS)).map((e) => (
            <DS.Checkbox key={e} label={SLACK_EVENT_LABELS[e] || e} checked={chosen.includes(e)} onChange={(ev) => toggleEvent(e, ev.target.checked)} />
          ))}
        </div>
      </fieldset>
      <div style={{ display: 'flex', flexDirection: 'column', gap: '10px' }}>
        <Eyebrow>From these boards</Eyebrow>
        <DS.Checkbox
          label="All boards everyone can see"
          description="Private boards are never posted unless you pick them."
          checked={allBoards}
          onChange={(ev) => toggleAll(ev.target.checked)}
        />
        {allBoards ? null : (
          <DS.MultiSelect
            label="Boards"
            placeholder="Pick boards"
            options={boards.map((b) => ({ value: b.id, label: b.name + (b.visibility === 'private' ? ' (private)' : ''), board: b }))}
            value={boardIds}
            onChange={setBoardIds}
          />
        )}
        {noBoards ? <Meta style={{ color: 'var(--text-danger)' }}>Pick at least one board, or post from all boards.</Meta> : null}
      </div>
      <div>
        <DS.Select
          label="“Create task from Slack” adds to"
          value={defaultBoard}
          options={[{ value: '', label: 'Starred or first board' }].concat(boards.map((b) => ({ value: b.id, label: b.name, board: b })))}
          onChange={setDefaultBoard}
        />
        <Meta style={{ marginTop: '6px' }}>The task is created as the Taskeni member with the same email as the Slack user.</Meta>
      </div>
      <Actions>
        <DS.Button variant="primary" size="sm" loading={saving} disabled={noBoards} onClick={save}>Save</DS.Button>
      </Actions>
    </div>
  );
}
