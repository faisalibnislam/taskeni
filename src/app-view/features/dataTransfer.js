/*
 * Export, import and restore of Taskeni's own JSON format (src/shared/exportFormat.ts), for the
 * controller's Settings → Data and board menu actions.
 *
 * - Exports are built on the server (convex/dataExport.ts) so they hold every board the person
 *   can see, older finished tasks included. The demo has no server and builds the same file from
 *   its local store.
 * - Imports and backup restores both go through importers/taskeni.js and only ever add new
 *   boards, like the Trello importer.
 */
import { api } from '../../../convex/_generated/api';
import { exportFromStore, isTaskeniFile, mapTaskeniExport } from '../importers/taskeni';
import { exportFileName } from '@/shared/exportFormat';
import { planOf } from '@/shared/plans';
import { errorText } from './ui';

/** Downloads text (or a link) as a file, the way CSV export does. */
export function saveFile(name, text, type) {
  const a = document.createElement('a');
  a.href = typeof text === 'string' ? URL.createObjectURL(new Blob([text], { type: type || 'application/json' })) : text.url;
  a.download = name;
  document.body.appendChild(a); a.click(); a.remove();
  if (typeof text === 'string') setTimeout(() => URL.revokeObjectURL(a.href), 2000);
}

async function runExport(app, kind, args, label) {
  const S = app.S;
  if (app.props.demo) {
    const wsId = S.currentWorkspaceId;
    const doc = exportFromStore(S, { wsId, boardIds: args.boardId ? [args.boardId] : undefined });
    saveFile(exportFileName(label, S.demoDate), JSON.stringify(doc, null, 2));
    app.pushToast({ tone: 'success', title: 'Export downloaded', description: doc.counts.boards + (doc.counts.boards === 1 ? ' board, ' : ' boards, ') + doc.counts.tasks + ' tasks.' });
    return;
  }
  app.pushToast({ title: 'Preparing the export…' });
  try {
    const r = await app.props.api.convex.action(kind === 'board' ? api.dataExport.exportBoard : api.dataExport.exportWorkspace, args);
    if (r.json) saveFile(r.name, r.json);
    else if (r.url) saveFile(r.name, { url: r.url });
    app.pushToast({ tone: 'success', title: 'Export downloaded', description: r.url ? 'It was large, so it came as a link that works for an hour.' : undefined });
  } catch (err) {
    app.pushToast({ tone: 'error', title: 'Couldn’t export', description: errorText(err) });
  }
}

export const exportWorkspace = (app) => {
  const ws = app.S.workspaces[app.S.currentWorkspaceId] || {};
  return runExport(app, 'workspace', { wsId: ws.id }, ws.name || 'Workspace');
};
export const exportBoard = (app, b) => runExport(app, 'board', { boardId: b.id }, b.name);

/** Settings → Data "Import a Taskeni export", and Taskeni files picked in the Trello importer. */
export function importTaskeni(app, json, fileName, extra) {
  const S = app.S; const T = app.T; const meId = S.session.userId;
  const ws = S.workspaces[S.currentWorkspaceId];
  const members = ws.memberIds.map((id) => S.users[id]).filter(Boolean).map((u) => ({ id: u.id, email: u.email, name: u.name }));
  const sameWs = !!(json && json.workspace && json.workspace.id === ws.id);
  let res;
  try {
    res = mapTaskeniExport(json, {
      wsId: ws.id, meId, uid: T.uid, members, nextKey: () => app.nextKey(), today: S.demoDate,
      // Files stay in Taskeni's storage, so only a copy from this workspace can point at them.
      keepFiles: sameWs, allowFormulas: planOf(ws.plan).features.reports, allowPlacements: planOf(ws.plan).features.reports,
      ...(extra || {}),
    });
  } catch (err) {
    app.pushToast({ tone: 'error', title: 'Couldn’t import ' + fileName, description: err && err.message ? err.message : String(err) });
    return;
  }
  const { boards, lists, tasks, series, placements, summary } = res;
  boards.forEach((b) => { const auto = app.autoBoardLook(ws.id); if (!b.icon) b.icon = auto.icon; if (!T.isBoardColor(b.color)) b.color = auto.color; });
  const one = boards.length === 1;
  app.openDialog({
    kind: 'confirm', title: (extra && extra.title) || (one ? 'Import “' + boards[0].name + '”?' : 'Import ' + boards.length + ' boards?'),
    description: summary,
    confirmLabel: one ? 'Add board' : 'Add ' + boards.length + ' boards',
    onConfirm: () => {
      boards.forEach((b) => { S.boards[b.id] = b; });
      lists.forEach((l) => { S.lists[l.id] = l; });
      tasks.forEach((t) => { S.tasks[t.id] = t; });
      series.forEach((s) => { if (S.series) S.series[s.id] = s; });
      if (!S.placements) S.placements = {};
      (placements || []).forEach((p) => { S.placements[p.id] = p; });
      app.closeDialog();
      app._undoLabel = one ? 'Import ' + boards[0].name : 'Import ' + boards.length + ' boards';
      app.touch();
      app.pushToast({
        tone: 'success', title: one ? 'Added ' + boards[0].name : 'Added ' + boards.length + ' boards',
        actionLabel: one ? 'Open board' : 'See boards', onAction: () => app.go(one ? '/b/' + boards[0].id : '/boards'),
      });
    },
  });
}

/** Picks a JSON file and imports it, if it's a Taskeni export. */
export async function importFile(app) {
  const file = await app.pickFile('.json,application/json');
  if (!file) return;
  let json = null;
  try { json = JSON.parse(await file.text()); } catch { json = null; }
  if (!isTaskeniFile(json)) {
    app.pushToast({ tone: 'error', title: 'Couldn’t import ' + file.name, description: 'It isn’t a Taskeni export. Use a file made with Export workspace (JSON) or Export board (JSON). Trello files go under Import from Trello.' });
    return;
  }
  importTaskeni(app, json, file.name);
}

/**
 * Settings → Data → a backup → "Restore a board…": pick one board from the backup and add it back
 * as a new board ("Roadmap (restored)"). The backup and the board it came from are left as they are.
 */
// The demo has one pretend backup: the sample workspace as it is now.
const demoBackup = (app) => exportFromStore(app.S, { wsId: app.S.currentWorkspaceId, scope: 'backup' });

/**
 * The backup's file, cut down on the server to the boards this person can see (dataExport.backupFile),
 * as a link that works for an hour. Backups hold every board, so the stored file itself is never handed out.
 */
async function backupLink(app, row) {
  return await app.props.api.convex.action(api.dataExport.backupFile, { backupId: row.id });
}

/** Settings → Data → a backup → Download. */
export async function downloadBackup(app, row) {
  if (app.props.demo) {
    saveFile('Taskeni backup ' + new Date(row.createdAt).toISOString().slice(0, 10) + '.json', JSON.stringify(demoBackup(app), null, 2));
    return;
  }
  try {
    const r = await backupLink(app, row);
    saveFile(r.name, { url: r.url });
  } catch (err) {
    app.pushToast({ tone: 'error', title: 'Couldn’t download the backup', description: errorText(err) });
  }
}

export async function restoreFromBackup(app, row) {
  let json;
  try {
    if (app.props.demo) json = demoBackup(app);
    else {
      const r = await backupLink(app, row);
      const res = await fetch(r.url);
      if (!res.ok) throw new Error('HTTP ' + res.status);
      json = await res.json();
    }
  } catch (err) {
    app.pushToast({ tone: 'error', title: 'Couldn’t open the backup', description: errorText(err) });
    return;
  }
  const boards = (json.boards || []).filter((b) => b && b.id);
  if (!boards.length) { app.pushToast({ title: 'This backup has no boards' }); return; }
  const when = new Date(row.createdAt).toLocaleDateString(undefined, { month: 'short', day: 'numeric', year: 'numeric' });
  app.setUI({ rsBoard: boards[0].id });
  const build = () => ({
    kind: 'restore', title: 'Restore a board from ' + when, width: 440,
    description: 'The board comes back as a new board next to the current one. Nothing that exists now changes.',
    fields: [{
      type: 'select', label: 'Board', value: app.state.ui.rsBoard || boards[0].id,
      options: boards.map((b) => ({ value: b.id, label: (b.name || 'Untitled board') + (b.archived ? ' (archived)' : '') })),
      onChange: (v) => { app.setUI({ rsBoard: v }); app.openDialog(build); },
    }],
    confirmLabel: 'Next',
    onConfirm: () => {
      const id = app.state.ui.rsBoard || boards[0].id;
      importTaskeni(app, json, 'the backup', { boardIds: [id], nameSuffix: ' (restored)', title: 'Restore “' + ((boards.find((b) => b.id === id) || {}).name || 'board') + '”?' });
    },
  });
  app.openDialog(build);
}
