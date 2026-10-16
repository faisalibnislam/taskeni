/* Settings → Data (appended): imports from Trello and CSV, CSV export, and Trash. */
import { useMutation, useQuery } from 'convex/react';
import { api } from '../../../../convex/_generated/api';
import { DS } from '@/ds';
import { Section, Row } from '../ui';
import { Actions, Loading, Meta, Steps, run, useConfirm, useWs } from './shared';

const has = (v, name) => typeof v.ctrl[name] === 'function';

function ImportSection({ v }) {
  return (
    <>
      <Section title="Import from Trello" description="Bring a Trello board over with its lists, cards, checklists, labels, and due dates.">
        <Steps items={[
          'In Trello, open the board menu → Print, export and share → Export as JSON.',
          'Choose the downloaded file here.',
        ]} />
        <Meta style={{ marginTop: '8px' }}>Attachments, comments, and archived lists stay in Trello.</Meta>
        <Actions style={{ marginTop: '14px' }}>
          <DS.Button variant="secondary" size="sm" iconLeft="upload" disabled={!has(v, 'importTrello')} onClick={() => v.ctrl.importTrello()}>Import Trello JSON</DS.Button>
          {has(v, 'importTrello') ? null : <Meta>Not available yet.</Meta>}
        </Actions>
      </Section>
      <Section title="Spreadsheets" description="Import tasks from a CSV file, or export this workspace’s tasks to open in Excel, Numbers, or Google Sheets.">
        <Actions>
          <DS.Button variant="secondary" size="sm" iconLeft="upload" disabled={!has(v, 'importCsv')} onClick={() => v.ctrl.importCsv()}>Import CSV</DS.Button>
          <DS.Button variant="secondary" size="sm" iconLeft="download" disabled={!has(v, 'exportCsv')} onClick={() => v.ctrl.exportCsv()}>Export CSV</DS.Button>
        </Actions>
      </Section>
    </>
  );
}

const fmtDay = (at) => new Date(at).toLocaleDateString(undefined, { month: 'short', day: 'numeric', year: 'numeric' });

function TrashSection({ v }) {
  const { S, wsId, meId, canManage } = useWs(v);
  const rows = useQuery(api.platform.trash, wsId ? { wsId } : 'skip');
  const restore = useMutation(api.platform.restore);
  const purge = useMutation(api.platform.deleteForever);
  const [ask, confirmDialog] = useConfirm();
  const myName = (S.users[meId] || {}).name;

  const confirmPurge = (t) => ask({
    title: 'Delete ' + t.key + ' forever?',
    description: 'The task, its comments, activity' + (t.files ? ', and ' + t.files + (t.files === 1 ? ' file' : ' files') : '') + ' are removed for good. This can’t be undone.',
    confirmLabel: 'Delete forever',
    onConfirm: () => run(v, () => purge({ taskId: t.id }), { ok: t.key + ' deleted forever', fail: 'Couldn’t delete it' }),
  });

  let body;
  if (rows === undefined) body = <Loading />;
  else if (!rows.length) body = <DS.EmptyState icon="trash" title="Nothing in Trash" description="Deleted tasks stay here for 30 days." />;
  else {
    body = rows.map((t, i) => (
      <Row
        key={t.id}
        first={i === 0}
        ctx={v.ctrl.ctxKey('row:trash:' + t.id, [
          { label: 'Restore', icon: 'arrow-up-right', onSelect: () => run(v, () => restore({ taskId: t.id }), { ok: t.key + ' restored', fail: 'Couldn’t restore it' }) },
          { label: 'Copy ' + t.key, icon: 'copy', onSelect: () => { if (navigator.clipboard) navigator.clipboard.writeText(t.key).catch(() => {}); v.ctrl.pushToast({ title: t.key + ' copied' }); } },
          canManage || (myName && t.deletedBy === myName) ? { separator: true } : null,
          canManage || (myName && t.deletedBy === myName) ? { label: 'Delete forever', icon: 'trash', tone: 'danger', onSelect: () => confirmPurge(t) } : null,
        ].filter(Boolean))}
        title={t.key + ' ' + t.title}
        meta={[t.board, 'Deleted by ' + (t.deletedBy || 'someone') + ' on ' + fmtDay(t.deletedAt), 'Deleted forever on ' + fmtDay(t.purgeAt)].join(' · ')}
      >
        <DS.Button variant="secondary" size="sm" onClick={() => run(v, () => restore({ taskId: t.id }), { ok: t.key + ' restored', fail: 'Couldn’t restore it' })}>Restore</DS.Button>
        {canManage || (myName && t.deletedBy === myName)
          ? <DS.Button variant="destructive-subtle" size="sm" onClick={() => confirmPurge(t)}>Delete forever</DS.Button>
          : null}
      </Row>
    ));
  }

  return (
    <Section title="Trash" description="Deleted tasks from boards you can see. Each one is deleted for good 30 days after it was removed.">
      {body}
      {confirmDialog}
    </Section>
  );
}

export function DataExtras({ v }) {
  return (
    <>
      <ImportSection v={v} />
      <TrashSection v={v} />
    </>
  );
}
