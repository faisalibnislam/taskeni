/*
 * Smart quick add. The title is parsed as you type ("Review launch email tomorrow @lena #email
 * !high"): recognised words become chips you can click to keep as plain text, and only those are
 * applied — anything the parser isn't sure about stays in the title. "every monday" opens the
 * recurring schedule after the task is created.
 * Pasting several lines offers to create one task per line, or (with Keni AI on) to pull action items
 * out of meeting notes — always shown for review before anything is created.
 */
import { useState } from 'react';
import { useQuery } from 'convex/react';
import { api } from '../../../convex/_generated/api';
import { DS } from '@/ds';
import { parseQuickAdd } from '@/shared/quickAdd';
import { errorText } from './ui';
import { keniRun, thinkingWhile } from './assistant/motion';

const KIND_ICON = { assignee: 'user', label: 'tag', priority: 'flag', date: 'calendar', time: 'clock', repeat: 'repeat' };

function boardPeople(S, b) {
  const ws = S.workspaces[b.wsId] || S.workspaces[S.currentWorkspaceId];
  const ids = b.visibility === 'private' ? b.memberIds : ws ? ws.memberIds : [];
  return ids.map((id) => S.users[id]).filter((u) => u && !u.deleted);
}

/** Title and fields from the tokens the person kept. */
function applyTokens(input, parsed, ignored) {
  const keep = parsed.tokens.filter((t) => !ignored.has(t.start + ':' + t.kind));
  let title = '';
  let at = 0;
  for (const t of keep.slice().sort((a, b) => a.start - b.start)) { title += input.slice(at, t.start); at = t.end; }
  title += input.slice(at);
  title = title.replace(/\s+/g, ' ').replace(/\s+([,.;:!?])/g, '$1').trim() || input.trim();
  const has = (k) => keep.some((t) => t.kind === k);
  return {
    title,
    assigneeIds: keep.filter((t) => t.kind === 'assignee').map((t) => t.value),
    labelIds: keep.filter((t) => t.kind === 'label').map((t) => t.value),
    priority: has('priority') ? parsed.priority : 'none',
    dueDate: has('date') || has('repeat') || has('time') ? parsed.dueDate : null,
    dueTime: has('time') ? parsed.dueTime : null,
    repeat: has('repeat') ? parsed.repeat : null,
  };
}

function ruleFrom(repeat, startDate, time) {
  if (!repeat) return null;
  const d = new Date(startDate + 'T12:00:00');
  return {
    freq: repeat.freq, interval: 1, unit: repeat.freq === 'monthly' ? 'month' : repeat.freq === 'daily' ? 'day' : 'week',
    weekdays: repeat.weekdays && repeat.weekdays.length ? repeat.weekdays : [d.getDay()],
    monthDay: repeat.monthDay || d.getDate(), startDate, time: time || '09:00', end: { type: 'never' },
  };
}

export function QuickAdd({ app, opts, onClose }) {
  const S = app.S;
  const me = S.session.userId;
  const boards = app.T.visibleBoards(S, me).filter((b) => !b.archived && b.wsId === S.currentWorkspaceId);
  const route = app.state.route || {};
  const start = S.boards[opts.boardId] || S.boards[route.boardId] || boards[0];
  const [boardId, setBoardId] = useState(start ? start.id : '');
  const board = S.boards[boardId] || start;
  const lists = board ? board.listOrder.map((id) => S.lists[id]).filter((l) => l && !l.archived) : [];
  const [listId, setListId] = useState(opts.listId && S.lists[opts.listId] ? opts.listId : lists[0] ? lists[0].id : '');
  const list = S.lists[listId] && S.lists[listId].boardId === board.id ? S.lists[listId] : lists[0];
  const [text, setText] = useState(opts.text || '');
  const [ignored, setIgnored] = useState(() => new Set());
  const [busy, setBusy] = useState(false);
  const [drafts, setDrafts] = useState(null); // review list for several tasks
  const wsId = S.currentWorkspaceId;
  const [hour] = useState(() => Math.floor(Date.now() / 3600e3) * 3600e3);
  const ai = useQuery(api.ai.status, wsId ? { wsId, now: hour } : 'skip');

  const people = board ? boardPeople(S, board) : [];
  const ctx = {
    today: S.demoDate,
    members: people.map((u) => ({ id: u.id, name: u.name, email: u.email })),
    labels: board ? board.labels.map((l) => ({ id: l.id, name: l.name })) : [],
  };

  const lines = text.split(/\r?\n/).map((l) => l.replace(/^\s*(?:[-*•]|\d+[.)]|\[[ x]\])\s*/i, '').trim()).filter(Boolean);
  const multi = lines.length > 1;
  const parsed = multi ? null : parseQuickAdd(text, ctx);
  const result = parsed ? applyTokens(text, parsed, ignored) : null;

  if (!board) {
    return <DS.Dialog open title="New task" onClose={onClose}><p style={{ margin: 0, font: 'var(--type-body-sm)' }}>Create a board first — tasks live on a board.</p></DS.Dialog>;
  }

  const create = () => {
    if (!result || !result.title || !list) return;
    const id = app.addTask(board.id, list.id, result.title, true, {
      assigneeIds: result.assigneeIds, labelIds: result.labelIds, priority: result.priority,
      dueDate: result.dueDate, dueTime: result.dueTime,
      followers: Array.from(new Set([me].concat(result.assigneeIds))),
    });
    for (const uid of result.assigneeIds) if (uid !== me) app.notify(uid, 'assigned', S.tasks[id], 'assigned you to');
    app.touch();
    onClose();
    app.pushToast({ tone: 'success', title: 'Task created', description: S.tasks[id].key + ' in ' + list.name, actionLabel: 'Open', onAction: () => app.openTask(S.tasks[id]) });
    const rule = ruleFrom(result.repeat, result.dueDate || S.demoDate, result.dueTime);
    if (rule) setTimeout(() => app.setUI({ recOpen: true, recTaskId: id, recRule: rule }), 60);
  };

  const splitLines = () => setDrafts(lines.slice(0, 50).map((line) => {
    const p = parseQuickAdd(line, ctx);
    return { on: true, title: p.title, assigneeIds: p.assigneeIds, labelIds: p.labelIds, priority: p.priority, dueDate: p.dueDate, dueTime: p.dueTime };
  }));

  const extractWithAI = async () => {
    setBusy(true);
    try {
      const res = await keniRun(() => app.props.api.convex.action(api.ai.parseNotes, { wsId, boardId: board.id, text }));
      if (!res.tasks.length) { app.pushToast({ title: 'No action items found', description: 'Try one task per line instead.' }); return; }
      setDrafts(res.tasks.map((t) => ({ on: true, title: t.title, assigneeIds: t.assigneeId ? [t.assigneeId] : [], labelIds: t.labelIds, priority: t.priority, dueDate: t.dueDate, dueTime: null })));
    } catch (err) {
      app.pushToast({ tone: 'error', title: "Couldn't read the notes", description: errorText(err) });
    } finally {
      setBusy(false);
    }
  };

  const createDrafts = () => {
    const chosen = (drafts || []).filter((d) => d.on && d.title.trim());
    if (!chosen.length || !list) return;
    for (const d of chosen) {
      const id = app.addTask(board.id, list.id, d.title.trim(), true, { assigneeIds: d.assigneeIds, labelIds: d.labelIds, priority: d.priority, dueDate: d.dueDate, dueTime: d.dueTime, followers: Array.from(new Set([me].concat(d.assigneeIds))) });
      for (const uid of d.assigneeIds) if (uid !== me) app.notify(uid, 'assigned', S.tasks[id], 'assigned you to');
    }
    app.markUndo('Created ' + chosen.length + ' tasks');
    app.touch();
    onClose();
    app.pushToast({ tone: 'success', title: chosen.length + ' tasks created', description: 'In ' + board.name + ' → ' + list.name, actionLabel: 'Undo', onAction: () => app.undoLast() });
  };

  const who = (ids) => ids.map((id) => S.users[id] && S.users[id].name.split(' ')[0]).filter(Boolean).join(', ');
  const labelName = (id) => (board.labels.find((l) => l.id === id) || {}).name;

  const footer = drafts ? (
    <>
      <DS.Button variant="subtle" onClick={() => setDrafts(null)}>Back</DS.Button>
      <DS.Button variant="primary" disabled={!drafts.some((d) => d.on)} onClick={createDrafts}>Create {drafts.filter((d) => d.on).length} tasks</DS.Button>
    </>
  ) : multi ? (
    <>
      <DS.Button variant="subtle" onClick={onClose}>Cancel</DS.Button>
      {ai && ai.enabled ? <DS.Button variant="secondary" iconLeft="keni-ai" disabled={busy} {...thinkingWhile(busy)} onClick={extractWithAI}>{busy ? 'Keni AI is reading…' : 'Find action items'}</DS.Button> : null}
      <DS.Button variant="primary" onClick={splitLines}>One task per line ({lines.length})</DS.Button>
    </>
  ) : (
    <>
      <DS.Button variant="subtle" onClick={onClose}>Cancel</DS.Button>
      <DS.Button variant="primary" disabled={!result || !result.title.trim()} onClick={create}>Create task</DS.Button>
    </>
  );

  return (
    <DS.Dialog open title={drafts ? 'Review ' + drafts.length + ' tasks' : 'New task'} width={560} onClose={onClose} footer={footer}>
      {drafts ? (
        <div data-cut-lines="" style={{ display: 'flex', flexDirection: 'column', gap: 2, maxHeight: '52vh', overflowY: 'auto' }}>
          <p style={{ margin: '0 0 8px', font: 'var(--type-body-sm)', color: 'var(--text-secondary)' }}>Nothing is created until you confirm. Untick anything you don’t want.</p>
          {drafts.map((d, i) => (
            <div key={i} style={{ display: 'flex', gap: 10, alignItems: 'flex-start', padding: '8px 0', borderTop: '1px solid var(--border-subtle)' }}>
              <DS.Checkbox checked={d.on} label="" size="sm" onChange={() => setDrafts(drafts.map((x, j) => (j === i ? { ...x, on: !x.on } : x)))} />
              <div style={{ flex: 1, minWidth: 0 }}>
                <input aria-label={'Task ' + (i + 1) + ' title'} value={d.title} onChange={(e) => setDrafts(drafts.map((x, j) => (j === i ? { ...x, title: e.target.value } : x)))} style={{ width: '100%', border: 'none', background: 'transparent', font: 'var(--weight-medium) var(--text-sm)/1.4 var(--font-core)', color: 'var(--text-primary)', padding: 0 }} />
                <div style={{ display: 'flex', gap: 6, flexWrap: 'wrap', marginTop: 4 }}>
                  {d.assigneeIds.length ? <DS.Tag size="sm" tone="blue">{who(d.assigneeIds)}</DS.Tag> : null}
                  {d.dueDate ? <DS.Tag size="sm" tone="amber">{app.T.fmtShort(d.dueDate)}</DS.Tag> : null}
                  {d.priority && d.priority !== 'none' ? <DS.Tag size="sm" tone="orange">{d.priority}</DS.Tag> : null}
                  {d.labelIds.map((l) => <DS.Tag key={l} size="sm">{labelName(l)}</DS.Tag>)}
                </div>
              </div>
            </div>
          ))}
        </div>
      ) : (
        <div style={{ display: 'flex', flexDirection: 'column', gap: 14 }} onKeyDown={(e) => { if ((e.metaKey || e.ctrlKey) && e.key === 'Enter') { e.preventDefault(); e.stopPropagation(); if (multi) splitLines(); else create(); } }}>
          <div>
            <DS.Textarea
              label="Task"
              rows={multi ? 6 : 2}
              value={text}
              placeholder="Review launch email tomorrow 3pm @lena #email !high"
              onChange={(e) => { setText(e.target.value); setIgnored(new Set()); }}
              hint={multi ? lines.length + ' lines — create them as separate tasks below.' : 'Use @person, #label, !priority, dates like “tomorrow 3pm” or “next fri”, and “every monday”. ⌘↩ to create.'}
            />
          </div>
          {!multi && parsed && parsed.tokens.length ? (
            <div aria-label="Recognised in the title" style={{ display: 'flex', gap: 6, flexWrap: 'wrap', marginTop: -6 }}>
              {parsed.tokens.map((t) => {
                const key = t.start + ':' + t.kind;
                const off = ignored.has(key);
                return (
                  <button key={key} type="button" aria-pressed={!off} title={off ? 'Use this as ' + t.kind : 'Keep “' + text.slice(t.start, t.end) + '” as text'} onClick={() => { const n = new Set(ignored); if (off) n.delete(key); else n.add(key); setIgnored(n); }} style={{ display: 'inline-flex', alignItems: 'center', gap: 5, height: 26, padding: '0 9px', borderRadius: 999, border: '1px solid ' + (off ? 'var(--border-default)' : 'var(--border-accent)'), background: off ? 'transparent' : 'var(--surface-accent-subtle)', color: off ? 'var(--text-tertiary)' : 'var(--text-primary)', font: 'var(--type-label-sm)', textDecoration: off ? 'line-through' : 'none', cursor: 'pointer' }}>
                    <DS.Icon name={KIND_ICON[t.kind] || 'tag'} size={12} />{t.display}{off ? null : <span aria-hidden="true" style={{ opacity: 0.6 }}>×</span>}
                  </button>
                );
              })}
            </div>
          ) : null}
          {!multi && result && result.title && parsed.tokens.length ? (
            <div style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>Title: <span style={{ color: 'var(--text-primary)' }}>{result.title}</span>{result.repeat ? ' · the schedule opens next' : ''}</div>
          ) : null}
          <div style={{ display: 'flex', gap: 12, flexWrap: 'wrap' }}>
            <div style={{ flex: '1 1 200px' }}>
              <DS.Select label="Board" value={board.id} options={boards.map((b) => ({ value: b.id, label: b.name, board: b }))} onChange={(v) => { setBoardId(v); const nb = S.boards[v]; setListId(nb && nb.listOrder[0]); setIgnored(new Set()); }} />
            </div>
            <div style={{ flex: '1 1 160px' }}>
              <DS.Select label="List" value={list ? list.id : ''} options={lists.map((l) => ({ value: l.id, label: l.name }))} onChange={(v) => setListId(v)} />
            </div>
          </div>
        </div>
      )}
    </DS.Dialog>
  );
}
