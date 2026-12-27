/*
 * Small pickers used by shortcuts (D, L, M) and the bulk action bar: due date, labels, list
 * (on this board or another), people, and priority. Each applies to one or many tasks at once.
 */
import { useMemo, useState } from 'react';
import { DS } from '@/ds';
import * as ops from './ops';
import { parseSnoozeDate, snoozePicks } from '@/shared/snooze';
import { MAX_APPROVAL_MESSAGE } from '@/shared/approval';
import { planOf } from '@/shared/plans';
import { MAX_PLACEMENTS } from '@/shared/placements';
import { isSubtask } from './subtasks';

const PRIORITIES = [
  { value: 'urgent', label: 'Urgent' }, { value: 'high', label: 'High' }, { value: 'medium', label: 'Medium' },
  { value: 'low', label: 'Low' }, { value: 'none', label: 'No priority' },
];

function Choice({ label, meta, selected, onClick, icon }) {
  return (
    <button type="button" onClick={onClick} aria-pressed={selected} className="tkhr" style={{ display: 'flex', alignItems: 'center', gap: 12, width: '100%', padding: '8px 12px', border: 'none', borderRadius: 'var(--radius-md)', background: selected ? 'var(--surface-accent-subtle)' : 'transparent', color: 'var(--text-primary)', font: 'var(--type-body-sm)', textAlign: 'left', cursor: 'pointer' }}>
      <DS.Icon name={selected ? 'check' : icon || 'circle'} size={15} color={selected ? 'var(--text-primary)' : 'var(--text-tertiary)'} />
      <span style={{ flex: 1, minWidth: 0 }}>{label}</span>
      {meta ? <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{meta}</span> : null}
    </button>
  );
}

export function Picker({ app, kind, ids, onClose }) {
  const S = app.S;
  const tasks = ops.tasksOf(app, ids);
  const boardIds = Array.from(new Set(tasks.map((t) => t.boardId)));
  const board = boardIds.length === 1 ? S.boards[boardIds[0]] : null;
  const many = tasks.length > 1;
  const subject = many ? tasks.length + ' tasks' : tasks[0] ? '“' + tasks[0].title + '”' : '';
  const [due, setDue] = useState(!many && tasks[0] ? tasks[0].dueDate || '' : '');
  const [toBoard, setToBoard] = useState(board ? board.id : '');
  const [copy, setCopy] = useState(false);
  const [snoozeText, setSnoozeText] = useState('');
  const [message, setMessage] = useState('');
  const me = S.session.userId;

  const people = useMemo(() => {
    const ws = S.workspaces[S.currentWorkspaceId];
    const ids2 = board && board.visibility === 'private' ? board.memberIds : (ws ? ws.memberIds : []);
    return ids2.map((id) => S.users[id]).filter((u) => u && !u.deleted);
  }, [S, board]);

  if (!tasks.length) return null;
  const done = (fn) => { fn(); onClose(); };
  let title = '';
  let body = null;

  if (kind === 'due') {
    title = 'Due date for ' + subject;
    const today = app.T.todayISO();
    const quick = [
      { label: 'Today', v: today }, { label: 'Tomorrow', v: app.T.addDays(today, 1) },
      { label: 'In 3 days', v: app.T.addDays(today, 3) }, { label: 'Next week', v: app.T.addDays(today, 7) },
    ];
    body = (
      <div style={{ display: 'flex', flexDirection: 'column', gap: 16 }}>
        <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
          {quick.map((q) => <DS.Button key={q.label} variant="secondary" size="sm" onClick={() => done(() => ops.setDue(app, ids, q.v))}>{q.label}</DS.Button>)}
        </div>
        <DS.Input label="Date" type="date" value={due} onChange={(e) => setDue(e.target.value)} />
        <div style={{ display: 'flex', gap: 8, justifyContent: 'flex-end' }}>
          <DS.Button variant="subtle" size="sm" onClick={() => done(() => ops.setDue(app, ids, null))}>Remove date</DS.Button>
          <DS.Button variant="primary" size="sm" disabled={!/^\d{4}-\d{2}-\d{2}$/.test(due)} onClick={() => done(() => ops.setDue(app, ids, due))}>Set date</DS.Button>
        </div>
      </div>
    );
  } else if (kind === 'snooze') {
    title = 'Snooze ' + subject;
    const today = app.T.todayISO();
    const typed = parseSnoozeDate(snoozeText, today);
    const snoozed = tasks.some((t) => t.snoozedUntil && t.snoozedUntil > today);
    body = (
      <div style={{ display: 'flex', flexDirection: 'column', gap: 16 }}>
        <p style={{ margin: 0, font: 'var(--type-body-sm)', color: 'var(--text-secondary)', textWrap: 'pretty' }}>{many ? 'They leave' : 'It leaves'} your boards and My tasks until then, and you get an Inbox note when {many ? 'they come' : 'it comes'} back.</p>
        <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
          {snoozePicks(today).map((q) => <DS.Button key={q.label} variant="secondary" size="sm" title={app.T.fmtLong(q.date)} onClick={() => done(() => ops.setSnooze(app, ids, q.date))}>{q.label}</DS.Button>)}
        </div>
        <DS.Input label="Pick a date" placeholder="Friday, in 2 weeks, Dec 3" value={snoozeText} onChange={(e) => setSnoozeText(e.target.value)}
          onKeyDown={(e) => { if (e.key === 'Enter' && typed) { e.preventDefault(); done(() => ops.setSnooze(app, ids, typed)); } }}
          hint={snoozeText.trim() ? (typed ? 'Until ' + app.T.fmtLong(typed) : 'Type a date after today') : undefined} />
        <DS.Input label="Or choose on the calendar" type="date" min={app.T.addDays(today, 1)} value={typed && /^\d{4}-\d{2}-\d{2}$/.test(snoozeText.trim()) ? typed : ''} onChange={(e) => setSnoozeText(e.target.value)} />
        <div style={{ display: 'flex', gap: 8, justifyContent: 'flex-end' }}>
          {snoozed ? <DS.Button variant="subtle" size="sm" onClick={() => done(() => ops.setSnooze(app, ids, null))}>Unsnooze</DS.Button> : null}
          <DS.Button variant="primary" size="sm" disabled={!typed} onClick={() => done(() => ops.setSnooze(app, ids, typed))}>{typed ? 'Snooze until ' + app.T.fmtShort(typed) : 'Snooze'}</DS.Button>
        </div>
      </div>
    );
  } else if (kind === 'approval') {
    title = 'Ask for client approval of ' + subject;
    body = (
      <div style={{ display: 'flex', flexDirection: 'column', gap: 16 }}>
        <p style={{ margin: 0, font: 'var(--type-body-sm)', color: 'var(--text-secondary)', textWrap: 'pretty' }}>The task shows it’s waiting for your client. Services connected with webhooks can get your name, your message, and the task’s title, number, board and due date to show them.</p>
        <DS.Textarea label="Message to the client (optional)" rows={3} maxLength={MAX_APPROVAL_MESSAGE} placeholder="The homepage is ready to look at." value={message} onChange={(e) => setMessage(e.target.value)} />
        <div style={{ display: 'flex', justifyContent: 'flex-end' }}>
          <DS.Button variant="primary" size="sm" onClick={() => done(() => ops.askClient(app, ids[0], message))}>Ask for approval</DS.Button>
        </div>
      </div>
    );
  } else if (kind === 'labels') {
    title = 'Labels for ' + subject;
    body = !board ? (
      <p style={{ margin: 0, font: 'var(--type-body-sm)', color: 'var(--text-secondary)' }}>These tasks are on different boards, and labels belong to a board. Select tasks from one board.</p>
    ) : !board.labels.length ? (
      <p style={{ margin: 0, font: 'var(--type-body-sm)', color: 'var(--text-secondary)' }}>{board.name} has no labels yet. Add them from the board’s Labels menu.</p>
    ) : (
      <div role="group" aria-label="Labels" style={{ display: 'flex', flexDirection: 'column', gap: 2 }}>
        {board.labels.map((l) => {
          const on = tasks.every((t) => (t.labelIds || []).includes(l.id));
          return (
            <button key={l.id} type="button" aria-pressed={on} onClick={() => ops.toggleLabel(app, ids, l.id, !on)} className="tkhr" style={{ display: 'flex', alignItems: 'center', gap: 12, padding: '8px 12px', border: 'none', borderRadius: 'var(--radius-md)', background: 'transparent', cursor: 'pointer', textAlign: 'left' }}>
              <DS.Icon name={on ? 'check' : 'tag'} size={15} color="var(--text-tertiary)" />
              <DS.Tag tone={l.tone} size="sm">{l.name}</DS.Tag>
            </button>
          );
        })}
      </div>
    );
  } else if (kind === 'priority') {
    title = 'Priority for ' + subject;
    body = PRIORITIES.map((p) => <Choice key={p.value} label={p.label} selected={tasks.every((t) => (t.priority || 'none') === p.value)} onClick={() => done(() => ops.setPriority(app, ids, p.value))} icon="flag" />);
  } else if (kind === 'assign') {
    title = 'Assign ' + subject;
    body = (
      <div data-cut-lines="" style={{ display: 'flex', flexDirection: 'column', gap: 2, maxHeight: 340, overflowY: 'auto' }}>
        {people.map((u) => {
          const on = tasks.every((t) => (t.assigneeIds || []).includes(u.id));
          return (
            <button key={u.id} type="button" aria-pressed={on} onClick={() => ops.setAssignees(app, ids, [u.id], on ? 'remove' : 'add')} className="tkhr" style={{ display: 'flex', alignItems: 'center', gap: 12, padding: '8px 12px', border: 'none', borderRadius: 'var(--radius-md)', background: on ? 'var(--surface-accent-subtle)' : 'transparent', cursor: 'pointer', textAlign: 'left', font: 'var(--type-body-sm)', color: 'var(--text-primary)' }}>
              <DS.Avatar name={u.name} src={u.avatar} color={u.color} size="sm" />
              <span style={{ flex: 1 }}>{u.name}{u.id === me ? ' (you)' : ''}</span>
              {on ? <DS.Icon name="check" size={15} /> : null}
            </button>
          );
        })}
      </div>
    );
  } else if (kind === 'move') {
    title = (copy ? 'Copy ' : 'Move ') + subject;
    const boards = app.T.visibleBoards(S, me).filter((b) => !b.archived && b.wsId === S.currentWorkspaceId);
    const target = S.boards[toBoard] || board || boards[0];
    const lists = target ? target.listOrder.map((id) => S.lists[id]).filter((l) => l && !l.archived) : [];
    const sameBoard = board && target && board.id === target.id;
    body = (
      <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
        <div style={{ display: 'flex', gap: 12, flexWrap: 'wrap', alignItems: 'flex-end' }}>
          <div style={{ flex: '1 1 200px' }}>
            <DS.Select label="Board" value={target ? target.id : ''} options={boards.map((b) => ({ value: b.id, label: b.name, board: b }))} onChange={(v) => setToBoard(v)} />
          </div>
          <DS.Checkbox checked={copy} label="Copy instead of move" size="sm" onChange={() => setCopy(!copy)} />
        </div>
        <div role="group" aria-label="Lists" style={{ display: 'flex', flexDirection: 'column', gap: 2 }}>
          {lists.map((l) => (
            <Choice key={l.id} label={l.name} icon="arrow-right" meta={target.completionListId === l.id ? 'Completes tasks' : null}
              selected={!copy && sameBoard && tasks.every((t) => t.listId === l.id)}
              onClick={() => done(() => {
                if (copy) ops.copyToBoard(app, ids, target.id, l.id);
                else if (sameBoard) ops.moveToList(app, ids, l.id);
                else ops.moveToBoard(app, ids, target.id, l.id);
              })} />
          ))}
        </div>
        {!sameBoard && !copy ? <p style={{ margin: 0, font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>Comments, files, and history move with the task, and its key stays the same. Labels are matched by name.</p> : null}
        {copy ? <p style={{ margin: 0, font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>Copies get new keys and keep the description, checklists, files, dates, and matching labels. Comments aren’t copied.</p> : null}
      </div>
    );
  } else if (kind === 'place') {
    // "Also show on…" (src/shared/placements): the same task in a column of another board, not a copy.
    title = 'Also show ' + subject + ' on…';
    const ws = S.workspaces[S.currentWorkspaceId] || {};
    const pro = planOf(ws.plan).features.reports;
    const able = tasks.filter((t) => !t.homeHidden && !isSubtask(S, t));
    // A board is offered when at least one task can go there: not its home, not there already, room left.
    const fits = (b, t) => t.boardId !== b.id && !app.placementOf(t.id, b.id) && app.placementsOf(t.id).length < MAX_PLACEMENTS;
    const boards = app.T.visibleBoards(S, me).filter((b) => !b.archived && able.some((t) => fits(b, t)));
    const target = S.boards[toBoard] && boards.includes(S.boards[toBoard]) ? S.boards[toBoard] : boards[0];
    const lists = target ? target.listOrder.map((id) => S.lists[id]).filter((l) => l && !l.archived) : [];
    const place = (l) => done(() => ops.place(app, able.filter((t) => fits(target, t)).map((t) => t.id), target.id, l.id));
    body = !pro ? (
      <p style={{ margin: 0, font: 'var(--type-body-sm)', color: 'var(--text-secondary)', textWrap: 'pretty' }}>Showing one task on several boards is part of the Pro plan. An owner or admin can upgrade in Settings → Plan & billing. Tasks already on other boards stay there.</p>
    ) : !able.length ? (
      <p style={{ margin: 0, font: 'var(--type-body-sm)', color: 'var(--text-secondary)', textWrap: 'pretty' }}>Subtasks show inside their parent, and a task whose home board is private to you can only be shown elsewhere by someone on that board.</p>
    ) : !boards.length ? (
      <p style={{ margin: 0, font: 'var(--type-body-sm)', color: 'var(--text-secondary)', textWrap: 'pretty' }}>There’s no other board to show {many ? 'them' : 'it'} on. {many ? 'They' : 'It'} already show{many ? '' : 's'} on every board you can see.</p>
    ) : (
      <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
        <DS.Select label="Board" value={target ? target.id : ''} options={boards.map((b) => ({ value: b.id, label: b.name, board: b }))} onChange={(v) => setToBoard(v)} />
        <div role="group" aria-label="Columns" style={{ display: 'flex', flexDirection: 'column', gap: 2 }}>
          {lists.map((l) => <Choice key={l.id} label={l.name} icon="arrow-right" meta={target.completionListId === l.id ? 'Completes tasks' : null} selected={false} onClick={() => place(l)} />)}
        </div>
        <p style={{ margin: 0, font: 'var(--type-meta)', color: 'var(--text-tertiary)', textWrap: 'pretty' }}>It’s the same task, not a copy: one title, one set of comments and one done state. It keeps its home board, and moving it on {target ? target.name : 'that board'} doesn’t move it there.</p>
      </div>
    );
  }

  return (
    <DS.Dialog open title={title} width={kind === 'move' || kind === 'place' ? 520 : 420} onClose={onClose}>
      {body}
    </DS.Dialog>
  );
}
