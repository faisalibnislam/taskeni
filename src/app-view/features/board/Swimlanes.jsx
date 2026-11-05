/*
 * Swimlanes: the board view with rows ("Group rows by" assignee, priority, label or a dropdown
 * field; src/shared/lanes.ts). Column headers stay on top with their counts, task limits and
 * totals; each row has a header that folds it away, its count and (with list totals on) its total.
 * Every cell is a drop target (data-drop-list + data-drop-lane): dropping a card in another row
 * changes that field (controller.moveTaskToLane); another column moves it as usual.
 */
import { Fragment } from 'react';
import { DS } from '@/ds';

function Card({ c, v }) {
  return (
    <div data-card={c.id} data-task-id={c.isPlaceholder ? undefined : c.id} onPointerDown={c.onPointerDown} style={{ position: 'relative', touchAction: 'manipulation' }}>
      {c.isPlaceholder ? (
        <div data-placeholder={c.id} style={{ borderRadius: 'var(--radius-xl)', border: '1px dashed var(--border-strong)', background: 'var(--surface-muted)' }}>
          <span style={{ display: 'block', padding: 'var(--pad-card-compact)', font: 'var(--type-body-sm)', color: 'var(--text-tertiary)', opacity: 0.5 }}>{c.title}</span>
        </div>
      ) : null}
      {c.showCard ? (
        <>
          <DS.TaskCard title={c.title} labels={c.labels} priority={c.priority} due={c.due} dueStatus={c.dueStatus} assignees={c.assignees} comments={c.comments} attachments={c.attachments} checklist={c.checklist} recurrence={c.recurrence} cover={c.cover} done={c.done} chips={c.chips} faded={c.faded} vote={c.vote} onClick={c.onOpen} />
          <span style={{ position: 'absolute', top: 6, right: 6 }}>
            <DS.DropdownMenu onSelect={v.menuSelect} align="right" width="232px" items={c.menu} trigger={c.menuTrigger} />
          </span>
        </>
      ) : null}
    </div>
  );
}

function Cell({ cell, v }) {
  return (
    <section data-drop-list={cell.id} data-drop-lane={cell.lane} style={{ position: 'relative', display: 'flex', flexDirection: 'column', gap: 'var(--gap-board-card)', minHeight: 56, padding: 8, borderRadius: 'var(--radius-xl)', background: 'var(--tk-column)' }}>
      {cell.isOver ? <span style={{ position: 'absolute', inset: 0, borderRadius: 'var(--radius-xl)', border: '1px solid var(--border-accent)', background: 'var(--tk-hero)', opacity: 0.55, pointerEvents: 'none' }} /> : null}
      {cell.cards.map((c) => <Card key={c.id} c={c} v={v} />)}
      {cell.composing ? (
        <div style={{ padding: 12, borderRadius: 'var(--radius-xl)', background: 'var(--surface-default)', border: '1px solid var(--border-accent)', boxShadow: 'var(--shadow-sm)' }}>
          <DS.Textarea value={v.ui?.composerText} rows={2} placeholder="Task title, then press Enter" autoFocus onChange={cell.onComposerChange} onKeyDown={cell.onComposerKey} />
          <div style={{ display: 'flex', gap: 8, marginTop: 8 }}>
            <DS.Button variant="primary" size="sm" onClick={cell.onComposerSave}>Add task</DS.Button>
            <DS.Button variant="subtle" size="sm" onClick={cell.onComposerCancel}>Cancel</DS.Button>
          </div>
        </div>
      ) : (
        <button type="button" onClick={cell.onAdd} aria-label={cell.addLabel} title={cell.addLabel} className="tkhh tk-lane-add" style={{ display: 'flex', alignItems: 'center', gap: 4, padding: '4px 8px', border: 'none', borderRadius: 'var(--radius-lg)', background: 'transparent', color: 'var(--text-tertiary)', font: 'var(--type-meta)', cursor: 'pointer' }}>
          <DS.Icon name="plus" size={13} /> Add
        </button>
      )}
    </section>
  );
}

export function Swimlanes({ v }) {
  const L = v.board && v.board.lanes;
  if (!L) return null;
  const cols = L.columns;
  const grid = { display: 'grid', gridTemplateColumns: 'repeat(' + cols.length + ', var(--board-column-width))', columnGap: 'var(--gap-board-column)' };
  return (
    <div data-lanes="" data-ctx={'boardcanvas:' + v.board.id} className="tkscroll tkboard" style={{ flex: '1 1 0', minHeight: 320, overflow: 'auto', padding: '4px var(--pad-page-x) 40px' }}>
      <div style={{ width: 'max-content' }}>
        <div style={{ ...grid, position: 'sticky', top: 0, zIndex: 2, background: 'var(--surface-page, var(--surface-default))', paddingBottom: 8 }}>
          {cols.map((col) => (
            <header key={col.id} data-ctx={col.ctx} style={{ display: 'flex', alignItems: 'center', gap: 8, padding: '8px 12px', borderRadius: 'var(--radius-xl)', background: 'var(--tk-column)' }}>
              <span style={{ width: 7, height: 7, borderRadius: '50%', background: 'var(--accent-primary)', flex: '0 0 auto' }} />
              <span style={{ maxWidth: 130, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap', font: 'var(--weight-medium) var(--text-sm)/1 var(--font-core)', color: 'var(--text-primary)' }}>{col.name}</span>
              <span title={col.countTip} style={{ font: 'var(--type-label-sm)', color: col.countColor }}>{col.count}</span>
              {col.total ? (
                <span title={col.totalTip} style={{ display: 'inline-flex', alignItems: 'center', gap: 2, font: 'var(--type-label-sm)', color: 'var(--text-secondary)', fontVariantNumeric: 'tabular-nums', whiteSpace: 'nowrap' }}>
                  <DS.Icon name="sigma" size={12} color="var(--text-tertiary)" />{col.total}
                </span>
              ) : null}
              {col.isCompletion ? <DS.Tag tone="teal" size="sm" icon="circle-check" title="Completes tasks moved here" /> : null}
              <div style={{ flex: 1 }} />
              <DS.DropdownMenu onSelect={v.menuSelect} align="right" width="228px" items={col.menu} trigger={col.menuTrigger} />
            </header>
          ))}
        </div>
        {L.rows.map((row) => (
          <Fragment key={row.key}>
            <div style={{ position: 'sticky', left: 0, display: 'flex', width: 'fit-content', alignItems: 'center', gap: 8, margin: '12px 0 8px', maxWidth: 'calc(100vw - 2 * var(--pad-page-x))' }} title={row.tip || undefined}>
              <button type="button" onClick={row.onToggle} aria-expanded={!row.collapsed} aria-label={(row.collapsed ? 'Show ' : 'Hide ') + row.name} style={{ display: 'inline-flex', alignItems: 'center', gap: 8, padding: '4px 8px', border: 'none', borderRadius: 'var(--radius-lg)', background: 'transparent', cursor: 'pointer', color: 'var(--text-primary)' }} className="tkhh">
                <DS.Icon name={row.collapsed ? 'chevron-right' : 'chevron-down'} size={14} color="var(--text-tertiary)" />
                {row.person ? <DS.Avatar name={row.person.name} src={row.person.src} color={row.person.color} size="xs" /> : null}
                {row.tone
                  ? <DS.Tag tone={row.tone} size="sm">{row.name}</DS.Tag>
                  : <span style={{ font: 'var(--type-label)', color: row.empty ? 'var(--text-secondary)' : 'var(--text-primary)' }}>{row.name}</span>}
              </button>
              <span style={{ font: 'var(--type-label-sm)', color: 'var(--text-tertiary)' }}>{row.count}</span>
              {row.total ? (
                <span title={row.totalTip} style={{ display: 'inline-flex', alignItems: 'center', gap: 2, font: 'var(--type-label-sm)', color: 'var(--text-secondary)', fontVariantNumeric: 'tabular-nums' }}>
                  <DS.Icon name="sigma" size={12} color="var(--text-tertiary)" />{row.total}
                </span>
              ) : null}
            </div>
            {row.collapsed ? null : (
              <div style={{ ...grid, alignItems: 'stretch' }}>
                {row.cells.map((cell) => <Cell key={cell.id} cell={cell} v={v} />)}
              </div>
            )}
          </Fragment>
        ))}
      </div>
    </div>
  );
}
