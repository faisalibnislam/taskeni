/*
 * "Print board": a clean, ink-friendly copy of the board view (one column per list, landscape) or
 * the List view (one section per list), with what's on screen: the same filters, search and
 * hidden snoozed tasks. It is drawn into its own layer on <body>; while it prints, the print
 * stylesheet (features.css, .tk-print) hides the rest of the app. Opened by the controller's
 * printBoard() through app._fx.open('print', { boardId, mode }).
 */
import { useEffect } from 'react';
import { createPortal } from 'react-dom';

const meta = (c) => [
  (c.assignees || []).map((a) => a.name).filter(Boolean).join(', '),
  c.due ? 'Due ' + c.due : null,
  c.priority ? c.priority[0].toUpperCase() + c.priority.slice(1) : null,
  c.checklist ? 'Checklist ' + c.checklist : null,
].filter(Boolean);

function Card({ c }) {
  const m = meta(c);
  return (
    <div className="tk-print-card">
      <div className="tk-print-title">
        {c.key && !c.parent ? <span className="tk-print-key">{c.key}</span> : null}
        <span style={{ textDecoration: c.done ? 'line-through' : 'none' }}>{c.title}</span>
      </div>
      {(c.labels || []).length ? <div className="tk-print-labels">{c.labels.map((l) => <span key={l.label}>{l.label}</span>)}</div> : null}
      {m.length ? <div className="tk-print-meta">{m.join(' · ')}</div> : null}
    </div>
  );
}

export function PrintBoard({ app, boardId, mode, onDone }) {
  const vm = app.boardVM();
  const b = app.S.boards[boardId];
  useEffect(() => {
    document.body.classList.add('tk-printing');
    let done = false;
    const finish = () => { if (done) return; done = true; document.body.classList.remove('tk-printing'); onDone(); };
    window.addEventListener('afterprint', finish);
    // Give the layer a frame to lay out, then print. Most browsers block in print(); afterprint covers the rest.
    const t = setTimeout(() => { window.print(); setTimeout(finish, 500); }, 60);
    return () => { clearTimeout(t); window.removeEventListener('afterprint', finish); document.body.classList.remove('tk-printing'); };
  }, [onDone]);
  if (!vm || !b || vm.id !== boardId) return null;
  const lists = vm.lists || [];
  const cols = Math.max(1, Math.min(lists.length, 4));
  const filtered = vm.countLabel && vm.countLabel.indexOf(' of ') >= 0;
  const head = (
    <header className="tk-print-head">
      <h1>{b.name}</h1>
      <p>{[vm.countLabel, filtered ? 'filtered' : null, 'Printed ' + new Date().toLocaleDateString(undefined, { month: 'long', day: 'numeric', year: 'numeric' })].filter(Boolean).join(' · ')}</p>
    </header>
  );
  const body = mode === 'list' ? (
    <div className="tk-print-list">
      {lists.map((l) => (
        <section key={l.id}>
          <h2>{l.name} <span>{l.cards.length}{l.total ? ' · ' + l.total : ''}</span></h2>
          {l.cards.length ? l.cards.map((c) => <Card key={c.id} c={c} />) : <p className="tk-print-empty">No tasks</p>}
        </section>
      ))}
    </div>
  ) : (
    <div className="tk-print-columns" style={{ gridTemplateColumns: 'repeat(' + cols + ', minmax(0, 1fr))' }}>
      {lists.map((l) => (
        <section key={l.id}>
          <h2>{l.name} <span>{l.cards.length}{l.total ? ' · ' + l.total : ''}</span></h2>
          {l.cards.length ? l.cards.map((c) => <Card key={c.id} c={c} />) : <p className="tk-print-empty">No tasks</p>}
        </section>
      ))}
    </div>
  );
  return createPortal(<div className={'tk-print' + (mode === 'list' ? '' : ' tk-print-board')} aria-hidden="true">{head}{body}</div>, document.body);
}
