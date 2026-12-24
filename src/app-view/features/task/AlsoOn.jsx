/*
 * Task drawer: where this task shows ("Also show on…", src/shared/placements). Its home board and
 * column, then each other board it also shows on (board · column, with ✕ to take it off that
 * board), and a button to show it on one more. Only boards I can see are listed: the server never
 * sends placements on boards that are private to me, and a home board I can't see is named
 * "From a private board".
 */
import { DS } from '@/ds';
import { PRIVATE_HOME } from '@/shared/placements';
import { isSubtask } from '../subtasks';

function Row({ icon, board, list, title, onOpen, onRemove, removeLabel }) {
  return (
    <div style={{ display: 'flex', alignItems: 'center', gap: 8, minHeight: 32, font: 'var(--type-body-sm)', color: 'var(--text-primary)' }}>
      <DS.Icon name={icon} size={15} color="var(--text-tertiary)" />
      {onOpen ? (
        <button type="button" onClick={onOpen} title={title} className="tkhr" style={{ flex: 1, minWidth: 0, display: 'flex', gap: 4, padding: '4px 8px', margin: '0 -8px', border: 'none', borderRadius: 'var(--radius-md)', background: 'transparent', color: 'inherit', font: 'inherit', textAlign: 'left', cursor: 'pointer' }}>
          <span style={{ fontWeight: 'var(--weight-medium)', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{board}</span>
          {list ? <span style={{ color: 'var(--text-secondary)', whiteSpace: 'nowrap' }}>· {list}</span> : null}
        </button>
      ) : (
        <span title={title} style={{ flex: 1, minWidth: 0, color: 'var(--text-secondary)' }}>{board}</span>
      )}
      {onRemove ? <DS.IconButton icon="x" label={removeLabel} variant="subtle" size="sm" onClick={onRemove} /> : null}
    </div>
  );
}

export function AlsoOn({ app, t }) {
  const S = app.S;
  const home = S.boards[t.boardId];
  const placements = app.placementsOf(t.id).filter((p) => S.boards[p.boardId] && !S.boards[p.boardId].archived);
  const canAdd = app.canPlace() && !t.homeHidden && !isSubtask(S, t);
  const guest = app.T.roleOf(S, S.session.userId) === 'guest';
  if (!placements.length && !canAdd) return null;
  const open = (boardId) => () => app.showOnBoard(t, null, boardId);
  return (
    <section aria-label="Boards this task shows on" style={{ display: 'flex', flexDirection: 'column', gap: 4 }}>
      <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
        <span style={{ flex: 1, font: 'var(--type-label)', color: 'var(--text-secondary)' }}>Shows on</span>
        {canAdd ? <DS.Button variant="subtle" size="sm" flush="end" iconLeft="copy-plus" onClick={() => app._fx && app._fx.open('place', { ids: [t.id] })}>Also show on…</DS.Button> : null}
      </div>
      {home && !home.stub
        ? <Row icon="house" board={home.name} list={(S.lists[t.listId] || {}).name} title={'Home board. Open ' + home.name} onOpen={open(home.id)} />
        : <Row icon="lock" board={PRIVATE_HOME} title="Its home board is private to you. Everything else about the task is shared here." />}
      {placements.map((p) => {
        const b = S.boards[p.boardId];
        return (
          <Row key={p.id} icon="columns-3" board={b.name} list={(S.lists[p.listId] || {}).name} title={'Open ' + b.name}
            onOpen={open(b.id)} onRemove={guest ? null : () => app.unplaceTask(p.id)} removeLabel={'Remove from ' + b.name} />
        );
      })}
    </section>
  );
}
