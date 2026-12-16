/*
 * Board → Automations: simple rules ("when a task moves to Review, assign Jonas and set the due
 * date two days out"). One trigger, up to three actions. Rules run on the server right after the
 * change and log "Automation “…”" in the task's activity; they never trigger each other.
 */
import { useState } from 'react';
import { useMutation, useQuery } from 'convex/react';
import { api } from '../../../../convex/_generated/api';
import { DS } from '@/ds';
import { errorText, relDate } from '../ui';

const TRIGGERS = [
  { value: 'moved_to_list', label: 'A task moves to a list' },
  { value: 'created_in_list', label: 'A task is created in a list' },
  { value: 'label_added', label: 'A label is added' },
  { value: 'completed', label: 'A task is completed' },
  { value: 'checklist_completed', label: 'Its checklist is finished' },
  { value: 'due_passed', label: 'The due date passes' },
  { value: 'idle_in_list', label: 'A task sits in a list for a while' },
];
const ACTIONS = [
  { value: 'assign', label: 'Assign' }, { value: 'unassign', label: 'Unassign' },
  { value: 'add_label', label: 'Add label' }, { value: 'remove_label', label: 'Remove label' },
  { value: 'set_priority', label: 'Set priority' }, { value: 'set_due', label: 'Set due date' },
  { value: 'move_to_list', label: 'Move to list' }, { value: 'mark_done', label: 'Mark done' },
  { value: 'comment', label: 'Post a comment' }, { value: 'notify', label: 'Notify' },
];
const PRIORITIES = [{ value: 'urgent', label: 'Urgent' }, { value: 'high', label: 'High' }, { value: 'medium', label: 'Medium' }, { value: 'low', label: 'Low' }, { value: 'none', label: 'None' }];

function describe(rule, board, S) {
  const list = (id) => (S.lists[id] || {}).name || 'a list';
  const label = (id) => ((board.labels || []).find((l) => l.id === id) || {}).name || 'a label';
  const person = (id) => (S.users[id] || {}).name || 'someone';
  const t = rule.trigger || {};
  const when = {
    moved_to_list: 'moves to ' + list(t.listId), created_in_list: 'is created in ' + list(t.listId), label_added: 'gets ' + label(t.labelId),
    completed: 'is completed', checklist_completed: 'finishes its checklist', due_passed: 'passes its due date',
    idle_in_list: 'sits in ' + list(t.listId) + ' for ' + (t.days || 0) + (t.days === 1 ? ' day' : ' days'),
  }[t.type] || '…';
  const what = (rule.actions || []).map((a) => ({
    assign: 'assign ' + person(a.userId), unassign: 'unassign ' + person(a.userId), add_label: 'add ' + label(a.labelId), remove_label: 'remove ' + label(a.labelId),
    set_priority: 'set priority ' + a.priority, set_due: a.days === 0 ? 'set due today' : 'set due in ' + a.days + ' days', move_to_list: 'move to ' + list(a.listId),
    mark_done: 'mark it done', comment: 'comment “' + (a.text || '').slice(0, 30) + '”', notify: 'notify ' + (['assignees', 'followers', 'creator'].includes(a.who) ? a.who : person(a.who)),
  }[a.type] || a.type)).join(', ');
  return 'When a task ' + when + ': ' + what + '.';
}

function recipes(board, S, me) {
  const lists = board.listOrder.map((id) => S.lists[id]).filter((l) => l && !l.archived);
  const find = (re) => lists.find((l) => re.test(l.name));
  const review = find(/review|qa|check/i) || lists[1] || lists[0];
  const doing = find(/progress|doing|active/i) || lists[1] || lists[0];
  const first = lists[0];
  const bug = (board.labels || []).find((l) => /bug|issue|defect/i.test(l.name));
  const anyLabel = (board.labels || [])[0];
  return [
    { name: 'Review handoff', trigger: { type: 'moved_to_list', listId: review && review.id }, actions: [{ type: 'assign', userId: me }, { type: 'set_due', days: 2 }] },
    anyLabel ? { name: 'Triage new tasks', trigger: { type: 'created_in_list', listId: first && first.id }, actions: [{ type: 'add_label', labelId: anyLabel.id }, { type: 'notify', who: me }] } : null,
    { name: 'Nudge stalled reviews', trigger: { type: 'idle_in_list', listId: review && review.id, days: 3 }, actions: [{ type: 'notify', who: 'assignees', text: 'has waited in review for 3 days' }] },
    { name: 'Escalate overdue work', trigger: { type: 'due_passed' }, actions: [{ type: 'set_priority', priority: 'urgent' }, { type: 'notify', who: 'assignees', text: 'is overdue' }] },
    { name: 'Checklist done → review', trigger: { type: 'checklist_completed' }, actions: [{ type: 'move_to_list', listId: review && review.id }] },
    bug ? { name: 'Bugs are high priority', trigger: { type: 'label_added', labelId: bug.id }, actions: [{ type: 'set_priority', priority: 'high' }] } : null,
    { name: 'Tell the requester it’s done', trigger: { type: 'completed' }, actions: [{ type: 'notify', who: 'creator', text: 'finished the task you created' }] },
    { name: 'Start work → assign me', trigger: { type: 'moved_to_list', listId: doing && doing.id }, actions: [{ type: 'assign', userId: me }] },
  ].filter(Boolean).slice(0, 6);
}

function Editor({ app, board, initial, onDone }) {
  const S = app.S;
  const save = useMutation(api.automations.save);
  const [rule, setRule] = useState(() => JSON.parse(JSON.stringify(initial)));
  const lists = board.listOrder.map((id) => S.lists[id]).filter((l) => l && !l.archived).map((l) => ({ value: l.id, label: l.name }));
  const labels = (board.labels || []).map((l) => ({ value: l.id, label: l.name }));
  const ws = S.workspaces[board.wsId] || S.workspaces[S.currentWorkspaceId];
  const people = (ws ? ws.memberIds : []).map((id) => S.users[id]).filter(Boolean).map((u) => ({ value: u.id, label: u.name }));
  const setT = (patch) => setRule({ ...rule, trigger: { ...rule.trigger, ...patch } });
  const setA = (i, patch) => setRule({ ...rule, actions: rule.actions.map((a, j) => (j === i ? { ...a, ...patch } : a)) });
  const [busy, setBusy] = useState(false);
  const submit = async () => {
    setBusy(true);
    try {
      await save({ id: rule.id, boardId: board.id, name: rule.name || 'Untitled rule', enabled: rule.enabled !== false, trigger: rule.trigger, actions: rule.actions });
      app.pushToast({ tone: 'success', title: 'Rule saved' });
      onDone();
    } catch (err) {
      app.pushToast({ tone: 'error', title: "Couldn't save the rule", description: errorText(err) });
    } finally { setBusy(false); }
  };
  const param = (a, i) => {
    switch (a.type) {
      case 'assign': case 'unassign': return <DS.Select label="Person" value={a.userId || ''} options={people} onChange={(v) => setA(i, { userId: v })} />;
      case 'add_label': case 'remove_label': return <DS.Select label="Label" value={a.labelId || ''} options={labels} onChange={(v) => setA(i, { labelId: v })} />;
      case 'set_priority': return <DS.Select label="Priority" value={a.priority || 'high'} options={PRIORITIES} onChange={(v) => setA(i, { priority: v })} />;
      case 'set_due': return <DS.Input label="Days from now" type="number" value={String(a.days ?? 2)} onChange={(e) => setA(i, { days: Number(e.target.value) })} />;
      case 'move_to_list': return <DS.Select label="List" value={a.listId || ''} options={lists} onChange={(v) => setA(i, { listId: v })} />;
      case 'comment': return <DS.Input label="Comment" value={a.text || ''} placeholder="Ready for review" onChange={(e) => setA(i, { text: e.target.value })} />;
      case 'notify': return <DS.Select label="Who" value={a.who || 'assignees'} options={[{ value: 'assignees', label: 'Assignees' }, { value: 'followers', label: 'Followers' }, { value: 'creator', label: 'Whoever created it' }].concat(people)} onChange={(v) => setA(i, { who: v })} />;
      default: return null;
    }
  };
  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 16 }}>
      <DS.Input label="Rule name" value={rule.name || ''} placeholder="Review handoff" onChange={(e) => setRule({ ...rule, name: e.target.value })} />
      <div style={{ display: 'flex', gap: 12, flexWrap: 'wrap' }}>
        <div style={{ flex: '1 1 220px' }}><DS.Select label="When" value={rule.trigger.type} options={TRIGGERS} onChange={(v) => setT(v === 'idle_in_list' ? { type: v, listId: rule.trigger.listId || board.listOrder[0], days: rule.trigger.days || 3 } : { type: v })} /></div>
        {['moved_to_list', 'created_in_list', 'idle_in_list'].includes(rule.trigger.type) ? <div style={{ flex: '1 1 180px' }}><DS.Select label="List" value={rule.trigger.listId || ''} options={lists} onChange={(v) => setT({ listId: v })} /></div> : null}
        {rule.trigger.type === 'idle_in_list' ? <div style={{ flex: '0 1 120px' }}><DS.Input label="Days" type="number" min={1} max={365} value={String(rule.trigger.days ?? 3)} onChange={(e) => setT({ days: Number(e.target.value) })} /></div> : null}
        {rule.trigger.type === 'label_added' ? <div style={{ flex: '1 1 180px' }}><DS.Select label="Label" value={rule.trigger.labelId || ''} options={labels} onChange={(v) => setT({ labelId: v })} /></div> : null}
      </div>
      {rule.actions.map((a, i) => (
        <div key={i} style={{ display: 'flex', gap: 12, flexWrap: 'wrap', alignItems: 'flex-end', padding: 12, borderRadius: 'var(--radius-lg)', background: 'var(--surface-subtle)', border: '1px solid var(--border-subtle)' }}>
          <div style={{ flex: '1 1 160px' }}><DS.Select label={i === 0 ? 'Then' : 'And'} value={a.type} options={ACTIONS} onChange={(v) => setA(i, { type: v })} /></div>
          <div style={{ flex: '1 1 200px' }}>{param(a, i)}</div>
          {rule.actions.length > 1 ? <DS.IconButton icon="x" label="Remove this action" size="sm" variant="subtle" onClick={() => setRule({ ...rule, actions: rule.actions.filter((_, j) => j !== i) })} /> : null}
        </div>
      ))}
      {rule.actions.length < 3 ? <div><DS.Button variant="subtle" size="sm" iconLeft="plus" onClick={() => setRule({ ...rule, actions: rule.actions.concat([{ type: 'assign', userId: app.S.session.userId }]) })}>Add an action</DS.Button></div> : null}
      <div style={{ display: 'flex', gap: 8, justifyContent: 'flex-end' }}>
        <DS.Button variant="subtle" onClick={onDone}>Cancel</DS.Button>
        <DS.Button variant="primary" disabled={busy} onClick={submit}>{busy ? 'Saving…' : 'Save rule'}</DS.Button>
      </div>
    </div>
  );
}

export function AutomationsDialog({ app, boardId, onClose }) {
  const S = app.S;
  const board = S.boards[boardId];
  const rules = useQuery(api.automations.list, board ? { boardId } : 'skip');
  const setEnabled = useMutation(api.automations.setEnabled);
  const remove = useMutation(api.automations.remove);
  const [editing, setEditing] = useState(null);
  if (!board) return null;
  const me = S.session.userId;
  const blank = { name: '', enabled: true, trigger: { type: 'moved_to_list', listId: board.listOrder[0] }, actions: [{ type: 'assign', userId: me }] };
  const run = async (fn, ok) => { try { await fn(); if (ok) app.pushToast({ tone: 'success', title: ok }); } catch (err) { app.pushToast({ tone: 'error', title: 'Couldn’t update the rule', description: errorText(err) }); } };
  return (
    <DS.Dialog open title={editing ? (editing.id ? 'Edit rule' : 'New rule') : 'Automations · ' + board.name} description={editing ? null : 'Rules run right after a change, and every run is logged in the task’s activity.'} width={640} onClose={onClose}>
      {editing ? (
        <Editor app={app} board={board} initial={editing} onDone={() => setEditing(null)} />
      ) : (
        <div style={{ display: 'flex', flexDirection: 'column', gap: 16 }}>
          {rules === undefined ? <DS.Spinner size={18} /> : null}
          {rules && rules.length ? (
            <div style={{ display: 'flex', flexDirection: 'column' }}>
              {rules.map((r, i) => (
                <div key={r.id} style={{ display: 'flex', gap: 12, alignItems: 'center', padding: '12px 0', borderTop: i ? '1px solid var(--border-subtle)' : 'none', flexWrap: 'wrap' }}>
                  <div style={{ flex: '1 1 300px', minWidth: 0 }}>
                    <div style={{ font: 'var(--weight-medium) var(--text-sm)/1.35 var(--font-core)' }}>{r.name}</div>
                    <div style={{ font: 'var(--type-meta)', color: 'var(--text-secondary)', marginTop: 2 }}>{describe(r, board, S)}</div>
                    <div style={{ font: 'var(--type-meta)', color: r.lastError ? 'var(--text-danger)' : 'var(--text-tertiary)', marginTop: 2 }}>
                      {r.lastError ? 'Last run failed: ' + r.lastError : 'Ran ' + (r.runs || 0) + (r.runs === 1 ? ' time' : ' times') + (r.lastRunAt ? ' · last ' + relDate(r.lastRunAt) : '')}
                    </div>
                  </div>
                  <DS.Switch checked={r.enabled} label={r.enabled ? 'On' : 'Off'} onChange={() => run(() => setEnabled({ id: r.id, enabled: !r.enabled }))} />
                  <DS.Button variant="secondary" size="sm" onClick={() => setEditing(r)}>Edit</DS.Button>
                  <DS.IconButton icon="trash" label={'Delete ' + r.name} size="sm" variant="subtle" onClick={() => run(() => remove({ id: r.id }), 'Rule deleted')} />
                </div>
              ))}
            </div>
          ) : null}
          {rules && !rules.length ? <p style={{ margin: 0, font: 'var(--type-body-sm)', color: 'var(--text-secondary)' }}>No rules yet. Start from a recipe or write your own.</p> : null}
          <div>
            <div style={{ font: 'var(--type-eyebrow)', letterSpacing: 'var(--tracking-caps)', textTransform: 'uppercase', color: 'var(--text-tertiary)', marginBottom: 8 }}>Recipes</div>
            <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(260px, 1fr))', gap: 8 }}>
              {recipes(board, S, me).map((rc) => (
                <button key={rc.name} type="button" onClick={() => setEditing({ ...rc, enabled: true })} className="tkhr" style={{ textAlign: 'left', padding: 12, borderRadius: 'var(--radius-lg)', border: '1px solid var(--border-subtle)', background: 'var(--surface-default)', cursor: 'pointer' }}>
                  <div style={{ font: 'var(--weight-medium) var(--text-sm)/1.35 var(--font-core)', color: 'var(--text-primary)' }}>{rc.name}</div>
                  <div style={{ font: 'var(--type-meta)', color: 'var(--text-secondary)', marginTop: 3 }}>{describe(rc, board, S)}</div>
                </button>
              ))}
            </div>
          </div>
          <div style={{ display: 'flex', justifyContent: 'flex-end' }}>
            <DS.Button variant="primary" iconLeft="plus" onClick={() => setEditing(blank)}>New rule</DS.Button>
          </div>
        </div>
      )}
    </DS.Dialog>
  );
}
