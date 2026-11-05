/* Settings → Data & Trash: nightly backups (Business), imports from Trello and CSV, CSV export, and Trash (used by SettingsPage.jsx). */
import { useMutation, useQuery } from 'convex/react';
import { api } from '../../../../convex/_generated/api';
import { DS } from '@/ds';
import { Section, Row } from '../ui';
import { Actions, Loading, Meta, Steps, run, useConfirm, useWs } from './shared';

const has = (v, name) => typeof v.ctrl[name] === 'function';

export function ImportSection({ v }) {
  return (
    <>
      <Section title="Import from Trello">
        <Steps items={[
          'In Trello, open the board menu → Print, export and share → Export as JSON.',
          'Choose the downloaded file here.',
        ]} />
        <Meta style={{ marginTop: '8px' }}>Attachments, comments, and archived lists stay in Trello.</Meta>
        <Actions style={{ marginTop: '16px' }}>
          <DS.Button variant="secondary" size="sm" iconLeft="upload" disabled={!has(v, 'importTrello')} onClick={() => v.ctrl.importTrello()}>Import Trello JSON</DS.Button>
          {has(v, 'importTrello') ? null : <Meta>Not available yet.</Meta>}
        </Actions>
      </Section>
      <Section title="Spreadsheets" description="CSV import and export.">
        <Actions>
          <DS.Button variant="secondary" size="sm" iconLeft="upload" disabled={!has(v, 'importCsv')} onClick={() => v.ctrl.importCsv()}>Import CSV</DS.Button>
          <DS.Button variant="secondary" size="sm" iconLeft="download" disabled={!has(v, 'exportCsv')} onClick={() => v.ctrl.exportCsv()}>Export CSV</DS.Button>
        </Actions>
      </Section>
    </>
  );
}

const fmtSize = (n) => (n >= 1024 * 1024 ? (n / 1024 / 1024).toFixed(1) + ' MB' : Math.max(1, Math.round(n / 1024)) + ' KB');
const fmtWhen = (at) => new Date(at).toLocaleString(undefined, { weekday: 'short', month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit' });

/* Nightly backups (Business): the last 30 nights, each a Taskeni export (convex/dataExport.ts). */
export function BackupsSection({ v }) {
  const { wsId } = useWs(v);
  const data = useQuery(api.dataExport.backups, wsId ? { wsId } : 'skip');
  const description = 'Every night Taskeni saves a copy of the whole workspace and keeps it for 30 days.';
  let body;
  if (data === undefined) body = <Loading />;
  else if (!data || !data.business) {
    body = (
      <Actions>
        <Meta>Nightly backups are part of the Business plan.</Meta>
        <DS.Button variant="subtle" size="sm" onClick={() => v.ctrl.go('/settings/billing')}>See plans</DS.Button>
      </Actions>
    );
  } else if (!data.canManage) body = <Meta>Owners and admins can download backups and restore boards from them.</Meta>;
  else if (!data.rows.length) body = <DS.EmptyState icon="clock" title="No backups yet" description="The first one is made tonight." />;
  else {
    // Counts cover only the boards this person can see; the size shows only when that's all of it.
    body = data.rows.map((r, i) => (
      <Row
        key={r.id}
        first={i === 0}
        title={fmtWhen(r.createdAt)}
        meta={[r.counts.boards + (r.counts.boards === 1 ? ' board' : ' boards'), r.counts.tasks + (r.counts.tasks === 1 ? ' task' : ' tasks'), r.counts.comments + (r.counts.comments === 1 ? ' comment' : ' comments'), r.size != null ? fmtSize(r.size) : null].filter(Boolean).join(' · ')}
      >
        <DS.Button variant="secondary" size="sm" iconLeft="download" disabled={!r.counts.boards} onClick={() => v.ctrl.downloadBackup(r)}>Download</DS.Button>
        <DS.Button variant="secondary" size="sm" iconLeft="archive-restore" disabled={!r.counts.boards} onClick={() => v.ctrl.restoreFromBackup(r)}>Restore a board…</DS.Button>
      </Row>
    ));
  }
  return <Section title="Backups" description={description}>{body}</Section>;
}

// A subtask goes by its title and parent ("in Launch plan"); its key stays internal (features/subtasks).
const nameOf = (t) => (t.parentId ? '“' + t.title + '”' : t.key);
const fmtDay = (at) => new Date(at).toLocaleDateString(undefined, { month: 'short', day: 'numeric', year: 'numeric' });

export function TrashSection({ v }) {
  const { S, wsId, meId, canManage } = useWs(v);
  const rows = useQuery(api.platform.trash, wsId ? { wsId } : 'skip');
  const restore = useMutation(api.platform.restore);
  const purge = useMutation(api.platform.deleteForever);
  const [ask, confirmDialog] = useConfirm();
  const myName = (S.users[meId] || {}).name;

  const confirmPurge = (t) => ask({
    title: 'Delete ' + nameOf(t) + ' forever?',
    description: 'Deleted for good, with its comments and files.',
    confirmLabel: 'Delete forever',
    onConfirm: () => run(v, () => purge({ taskId: t.id }), { ok: nameOf(t) + ' deleted forever', fail: 'Couldn’t delete it' }),
  });

  let body;
  if (rows === undefined) body = <Loading />;
  else if (!rows || !rows.length) body = <DS.EmptyState icon="trash" title="Nothing in Trash" description="Deleted tasks stay here for 30 days." />;
  else {
    body = rows.map((t, i) => (
      <Row
        key={t.id}
        first={i === 0}
        ctx={v.ctrl.ctxKey('row:trash:' + t.id, [
          { label: 'Restore', icon: 'arrow-up-right', onSelect: () => run(v, () => restore({ taskId: t.id }), { ok: nameOf(t) + ' restored', fail: 'Couldn’t restore it' }) },
          t.parentId ? null : { label: 'Copy ' + t.key, icon: 'copy', onSelect: () => { if (navigator.clipboard) navigator.clipboard.writeText(t.key).catch(() => {}); v.ctrl.pushToast({ title: t.key + ' copied' }); } },
          canManage || (myName && t.deletedBy === myName) ? { separator: true } : null,
          canManage || (myName && t.deletedBy === myName) ? { label: 'Delete forever', icon: 'trash', tone: 'danger', onSelect: () => confirmPurge(t) } : null,
        ].filter(Boolean))}
        title={t.parentId ? t.title : t.key + ' ' + t.title}
        meta={[t.board, t.parentId ? 'in ' + (t.parentTitle || 'Untitled task') : null, 'Deleted by ' + (t.deletedBy || 'someone') + ' on ' + fmtDay(t.deletedAt), 'Deleted forever on ' + fmtDay(t.purgeAt)].filter(Boolean).join(' · ')}
      >
        <DS.Button variant="secondary" size="sm" onClick={() => run(v, () => restore({ taskId: t.id }), { ok: nameOf(t) + ' restored', fail: 'Couldn’t restore it' })}>Restore</DS.Button>
        {canManage || (myName && t.deletedBy === myName)
          ? <DS.Button variant="destructive-subtle" size="sm" onClick={() => confirmPurge(t)}>Delete forever</DS.Button>
          : null}
      </Row>
    ));
  }

  return (
    <Section title="Trash" description="Deleted for good after 30 days.">
      {body}
      {confirmDialog}
    </Section>
  );
}
