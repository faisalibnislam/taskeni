/*
 * Board guide (boards.guide, src/shared/guide.ts): one Markdown page on how a board works, shown as
 * the board's Guide view, with a legend of its columns and labels worked out from the board.
 *
 * - Members and admins edit it; guests read it (the server refuses their edits too).
 * - GuideFirstVisit shows it once to anyone who opens the board and hasn't seen this version
 *   (users.prefs.guideSeen[boardId] = guideHash). Opening the Guide view or saving counts as seen.
 */
import { useEffect, useState } from 'react';
import { DS } from '@/ds';
import { GUIDE_MAX, guideHash, guideLegend, shouldShowGuide } from '@/shared/guide';
import { TaskMarkdown } from '../task/TaskExtras';
import { GuideLegend } from './GuideLegend';

const STARTER = '## What this board is for\n\n\n## What each list means\n\n- **To do**: \n\n## When a task is done\n\n\n## Who to ask\n\n';

function markSeen(app, b) {
  const h = guideHash(b.guide);
  const seen = app.S.prefs.guideSeen || {};
  if (!h || seen[b.id] === h) return;
  app.S.prefs.guideSeen = Object.assign({}, seen, { [b.id]: h });
  app.touch();
}

/** Saves the guide; the writer has seen their own version, so it doesn't pop up for them. */
function saveGuide(app, b, draft) {
  b.guide = draft.slice(0, GUIDE_MAX).replace(/\s+$/, '');
  if (b.guide) app.S.prefs.guideSeen = Object.assign({}, app.S.prefs.guideSeen || {}, { [b.id]: guideHash(b.guide) });
  app.touch();
  app.pushToast({ tone: 'success', title: b.guide ? 'Guide saved' : 'Guide cleared' });
}

const canEditGuide =(app) => app.T.roleOf(app.S, app.S.session.userId) !== 'guest';

const legendOf = (app, b) => guideLegend(b, app.S.lists);

/** The board's Guide view. */
export function BoardGuide({ v }) {
  const app = v && v.ctrl;
  const b = app && app.S.boards[app.state.route.boardId];
  const [draft, setDraft] = useState(null);
  useEffect(() => { if (app && b && draft === null) markSeen(app, b); });
  if (!app || !b) return null;
  const editable = canEditGuide(app);
  const text = b.guide || '';
  const editing = draft !== null;
  const save = () => { saveGuide(app, b, draft); setDraft(null); };
  return (
    <div style={{ padding: '4px var(--pad-page-x) 60px' }}>
      <div style={{ maxWidth: 'var(--content-measure, 720px)', display: 'flex', flexDirection: 'column', gap: 20, padding: 24, borderRadius: 'var(--radius-2xl)', background: 'var(--surface-default)', border: '1px solid var(--border-subtle)', boxShadow: 'var(--shadow-xs)' }}>
        <div style={{ display: 'flex', alignItems: 'center', gap: 12 }}>
          <DS.Icon name="book-open" size={18} color="var(--text-tertiary)" />
          <h2 style={{ flex: 1, margin: 0, font: 'var(--type-title-sm, var(--type-label))', color: 'var(--text-primary)' }}>How this board works</h2>
          {editable && !editing ? <DS.Button size="sm" variant="secondary" iconLeft="pencil" onClick={() => setDraft(text || STARTER)}>{text ? 'Edit guide' : 'Write a guide'}</DS.Button> : null}
        </div>
        {editing ? (
          <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
            <DS.Textarea value={draft} rows={16} autoFocus onChange={(e) => setDraft(e.target.value)} placeholder="What each list means, what done looks like, who to ask. Markdown works." />
            <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
              <DS.Button size="sm" variant="primary" onClick={save}>Save guide</DS.Button>
              <DS.Button size="sm" variant="subtle" onClick={() => setDraft(null)}>Cancel</DS.Button>
              <div style={{ flex: 1 }} />
              <span style={{ font: 'var(--type-meta)', color: draft.length > GUIDE_MAX ? 'var(--text-danger)' : 'var(--text-tertiary)' }}>
                {draft.length > GUIDE_MAX ? 'Too long: ' + (draft.length - GUIDE_MAX).toLocaleString('en-US') + ' characters over' : 'Markdown works. Everyone on the board sees it once after you change it.'}
              </span>
            </div>
          </div>
        ) : text ? (
          <TaskMarkdown v={v} text={text} />
        ) : (
          <p style={{ margin: 0, font: 'var(--type-body-sm)', color: 'var(--text-tertiary)' }}>
            {editable ? 'No guide yet. Write down what each list means, what done looks like and who to ask. New members see it the first time they open the board, and Keni AI follows it.' : 'This board has no guide yet.'}
          </p>
        )}
        <GuideLegend legend={legendOf(app, b)} />
      </div>
    </div>
  );
}

/** Shows the guide once to anyone opening a board whose current guide they haven't seen. */
export function GuideFirstVisit({ v }) {
  const app = v && v.ctrl;
  const r = app && app.state.route;
  const b = app && r && r.name === 'board' && !r.taskId && r.view !== 'guide' ? app.S.boards[r.boardId] : null;
  if (!b || !shouldShowGuide(b.guide, app.S.prefs.guideSeen, b.id)) return null;
  const close = () => markSeen(app, b);
  return (
    <DS.Dialog open title={'How ' + b.name + ' works'} description="The team wrote this guide for the board. You can open it again from the Guide view." width={620} onClose={close}
      footer={(
        <>
          <DS.Button variant="secondary" onClick={() => { close(); app.go('/b/' + b.id + '?view=guide'); }}>Open the guide</DS.Button>
          <DS.Button variant="primary" onClick={close}>Got it</DS.Button>
        </>
      )}>
      <div className="tkscroll" style={{ maxHeight: '60vh', overflowY: 'auto', display: 'flex', flexDirection: 'column', gap: 20 }}>
        <TaskMarkdown v={v} text={b.guide} />
        <GuideLegend legend={legendOf(app, b)} />
      </div>
    </DS.Dialog>
  );
}
