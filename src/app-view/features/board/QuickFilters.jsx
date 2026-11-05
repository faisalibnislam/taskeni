import { isSnoozed } from '@/shared/snooze';

/* One-click filters next to Filter: Mine, Due this week, Hide done. They set the same filters as
   the Filter popover, so chips, saved filters, and "Clear all" keep working. Snoozed (N) shows the
   board's snoozed tasks, which are otherwise hidden. */
export function QuickFilters({ v }) {
  const app = v.ctrl;
  if (!app || !v.board) return null;
  const f = (app.state.ui && app.state.ui.filters) || {};
  const me = app.S.session.userId;
  const mine = (f.assignees || []).length === 1 && f.assignees[0] === me;
  const week = f.due === 'week';
  const open = f.done === 'open';
  const chip = (label, on, onClick) => (
    <button type="button" aria-pressed={on} onClick={onClick} style={{ display: 'inline-flex', alignItems: 'center', height: 30, padding: '0 12px', borderRadius: 999, border: '1px solid ' + (on ? 'var(--border-accent)' : 'var(--border-default)'), background: on ? 'var(--surface-accent-subtle)' : 'var(--surface-default)', color: 'var(--text-primary)', font: 'var(--type-label)', cursor: 'pointer', whiteSpace: 'nowrap' }}>
      {label}
    </button>
  );
  return (
    <span role="group" aria-label="Quick filters" style={{ display: 'inline-flex', gap: 8, flexWrap: 'wrap' }}>
      {chip('Mine', mine, () => app.setFilter('assignees', mine ? [] : [me]))}
      {chip('Due this week', week, () => app.setFilter('due', week ? 'any' : 'week'))}
      {chip('Hide done', open, () => app.setFilter('done', open ? 'any' : 'open'))}
      <SnoozedChip app={app} boardId={v.board.id} chip={chip} />
      <OlderChip app={app} boardId={v.board.id} chip={chip} />
    </span>
  );
}

/* Completed tasks older than 60 days aren't loaded with the workspace; this brings a board's back. */
function OlderChip({ app, boardId, chip }) {
  const cold = (app.props.data && app.props.data.cold) || { counts: {}, loaded: [] };
  const n = cold.counts[boardId] || 0;
  const on = cold.loaded.includes(boardId);
  if (!n || !app.props.onColdBoard) return null;
  return chip(on ? (cold.loading ? 'Loading older…' : 'Hide older (' + n + ')') : 'Show older (' + n + ')', on, () => app.props.onColdBoard(boardId, !on));
}

/* Snoozed tasks leave the board until their date (src/shared/snooze); this brings them back into view. */
function SnoozedChip({ app, boardId, chip }) {
  const S = app.S;
  const on = !!(app.state.ui && app.state.ui.showSnoozed);
  let n = 0;
  for (const t of Object.values(S.tasks)) if (t.boardId === boardId && !t.archived && isSnoozed(t, S.demoDate)) n += 1;
  if (!n && !on) return null;
  return chip('Snoozed (' + n + ')', on, () => app.setUI({ showSnoozed: !on }));
}
