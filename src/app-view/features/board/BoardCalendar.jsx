/*
 * Board → Calendar: month, week, and agenda, built from the controller's calVM() (the design's
 * logic, which the prototype never rendered). Cards drag onto a day to reschedule (the drag
 * machinery finds days through data-drop-date); recurring work shows projected occurrences as
 * dashed events; tasks without a date wait in "Unscheduled".
 */
import { DS } from '@/ds';

// One day's column plus the space to the next (cell padding, borders and the gap between cells).
const STEP = 'calc(100% + 26px)';

function Event({ e }) {
  // A row kept free, so a bar that crosses this day has its place.
  if (e.gap) return <div aria-hidden="true" className="tk-calrow" />;
  const projected = /· projected$/.test(e.title);
  const days = e.days || 1;
  // A task over several days is one bar across them; an end that runs on past the week is cut square.
  return (
    <div className="tk-calrow" data-ctx={e.ctx} onPointerDown={e.onPointerDown} title={e.tooltip}
      style={{ position: 'relative', zIndex: days > 1 ? 2 : undefined, width: days > 1 ? `calc(${days} * ${STEP} - 26px)` : '100%', touchAction: 'manipulation', borderRadius: 'var(--radius-sm)', outline: projected ? '1px dashed var(--border-strong)' : 'none', outlineOffset: -1 }}>
      <DS.TaskEvent title={e.title} tone={e.tone} time={e.time} done={e.done} onClick={e.onOpen}
        style={{ height: '100%', borderRadius: `${e.before ? 0 : 'var(--radius-md)'} ${e.after ? 0 : 'var(--radius-md)'} ${e.after ? 0 : 'var(--radius-md)'} ${e.before ? 0 : 'var(--radius-md)'}` }} />
    </div>
  );
}

export function BoardCalendar({ v }) {
  const c = v.board && v.board.cal;
  if (!c) return null;
  return (
    <div className="tk-tabroom" style={{ padding: '4px var(--pad-page-x) 60px', display: 'flex', gap: 16, alignItems: 'flex-start', flexWrap: 'wrap' }}>
      <div style={{ flex: '1 1 640px', minWidth: 0 }}>
        <div style={{ display: 'flex', alignItems: 'center', gap: 8, flexWrap: 'wrap', marginBottom: 12 }}>
          <DS.SegmentedControl value={c.mode} options={c.modes} onChange={c.onMode} />
          <div style={{ display: 'flex', gap: 4 }}>
            <DS.IconButton icon="chevron-left" label="Previous" size="bar" variant="secondary" onClick={c.onPrev} />
            <DS.IconButton icon="chevron-right" label="Next" size="bar" variant="secondary" onClick={c.onNext} />
          </div>
          <DS.Button variant="secondary" size="bar" onClick={c.onToday}>Today</DS.Button>
          <h2 aria-live="polite" className="tk-cal-title" style={{ margin: '0 0 0 8px', font: 'var(--weight-medium) var(--text-md)/1.3 var(--font-core)' }}>{c.label}</h2>
        </div>
        {c.isGrid ? (
          <div role="grid" aria-label={c.label} style={{ overflowX: 'auto' }} className="tkscroll">
            <div style={{ minWidth: 640 }}>
              <div role="row" style={{ display: 'grid', gridTemplateColumns: 'repeat(7, minmax(0, 1fr))', gap: 8, marginBottom: 8 }}>
                {c.weekdayNames.map((d) => <div key={d.label} role="columnheader" style={{ font: 'var(--type-eyebrow)', letterSpacing: 'var(--tracking-caps)', textTransform: 'uppercase', color: 'var(--text-tertiary)', padding: '0 13px' }}>{d.label}</div>)}
              </div>
              <div role="rowgroup" style={{ display: 'grid', gridTemplateColumns: 'repeat(7, minmax(0, 1fr))', gap: 8 }}>
                {Array.from({ length: Math.ceil(c.cells.length / 7) }, (_, w) => c.cells.slice(w * 7, w * 7 + 7)).map((week) => (
                <div key={week[0].iso} role="row" style={{ display: 'contents' }}>
                {week.map((cell) => (
                  <div data-ctx={'calday:' + cell.iso} key={cell.iso} role="gridcell" aria-label={cell.addLabel.replace('Add a task on ', '')} data-drop-date={cell.iso} onClick={cell.onSelect}
                    style={{ position: 'relative', display: 'flex', flexDirection: 'column', gap: 3, minHeight: c.mode === 'week' ? 220 : 108, padding: 8, background: cell.isDropTarget ? 'var(--surface-accent-subtle)' : cell.bg, border: '1px solid ' + (cell.isDropTarget ? 'var(--border-accent)' : cell.bd), borderRadius: 'var(--radius-lg)', transition: 'var(--transition-control)' }}>
                    <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', marginBottom: 2 }}>
                      <span style={{ display: 'inline-flex', alignItems: 'center', justifyContent: 'center', minWidth: 22, height: 22, borderRadius: 999, background: cell.numBg, color: cell.numColor, font: 'var(--weight-medium) var(--text-xs)/1 var(--font-core)', padding: '0 4px' }}>{cell.day}</span>
                      <button type="button" aria-label={cell.addLabel} title={cell.addLabel} onClick={(e) => { e.stopPropagation(); cell.onAdd(); }} className="tkhs" style={{ display: 'inline-flex', alignItems: 'center', justifyContent: 'center', width: 24, height: 24, border: 'none', borderRadius: 'var(--radius-sm)', background: 'transparent', color: 'var(--text-tertiary)', cursor: 'pointer' }}>
                        <DS.Icon name="plus" size={13} />
                      </button>
                    </div>
                    {cell.events.map((e, i) => <Event key={i} e={e} />)}
                    {cell.hasOverflow ? (
                      <button className="tk-textlink" type="button" onClick={(e) => { e.stopPropagation(); cell.onExpand(); }} style={{ minHeight: 24, border: 'none', background: 'none', padding: '2px 4px', textAlign: 'left', font: 'var(--type-label-sm)', color: 'var(--text-secondary)', cursor: 'pointer' }}>+{cell.overflow} more</button>
                    ) : cell.canCollapse ? (
                      <button className="tk-textlink" type="button" onClick={(e) => { e.stopPropagation(); cell.onExpand(); }} style={{ minHeight: 24, border: 'none', background: 'none', padding: '2px 4px', textAlign: 'left', font: 'var(--type-label-sm)', color: 'var(--text-secondary)', cursor: 'pointer' }}>Show less</button>
                    ) : null}
                  </div>
                ))}
                </div>
                ))}
              </div>
            </div>
          </div>
        ) : (
          <div style={{ display: 'flex', flexDirection: 'column', gap: 20 }}>
            {c.agendaEmpty ? <DS.EmptyState icon="calendar" title="Nothing due in the next three weeks" description="Tasks with due dates on this board show up here, day by day." /> : null}
            {c.agenda.map((day) => (
              <section key={day.iso}>
                <div style={{ display: 'flex', alignItems: 'baseline', gap: 8, marginBottom: 8 }}>
                  <h3 style={{ margin: 0, font: 'var(--weight-medium) var(--text-sm)/1.3 var(--font-core)' }}>{day.label}</h3>
                  <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{day.count}</span>
                </div>
                <div data-drop-date={day.iso} style={{ background: 'var(--surface-default)', border: '1px solid var(--border-subtle)', borderRadius: 'var(--radius-2xl)', overflow: 'hidden' }}>
                  {day.rows.map((row) => (
                    <div key={row.id} data-task-id={row.id}>
                      <DS.TaskListRow title={row.title} done={row.done} priority={row.priority} labels={row.labels} due={row.due} dueStatus={row.dueStatus} assignee={row.assignee} subtasks={row.checklist} onToggle={row.onToggle} onClick={row.onOpen} />
                    </div>
                  ))}
                </div>
              </section>
            ))}
          </div>
        )}
      </div>
      <aside aria-label="Unscheduled tasks" style={{ flex: '0 1 260px', minWidth: 220, padding: 12, borderRadius: 'var(--radius-2xl)', background: 'var(--surface-column, var(--surface-muted))', border: '1px solid var(--border-subtle)' }}>
        <div style={{ display: 'flex', alignItems: 'baseline', gap: 8, marginBottom: 8 }}>
          <h3 style={{ margin: 0, font: 'var(--type-section)', textTransform: 'uppercase', letterSpacing: 'var(--tracking-section)' }}>Unscheduled</h3>
          <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{c.unscheduledCount}</span>
        </div>
        <p style={{ margin: '0 0 12px', font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{c.dragHint}</p>
        {c.noUnscheduled ? <p style={{ margin: 0, font: 'var(--type-body-sm)', color: 'var(--text-tertiary)' }}>Every open task has a date.</p> : null}
        <div data-cut-lines="" style={{ display: 'flex', flexDirection: 'column', gap: 8, maxHeight: '60vh', overflowY: 'auto' }} className="tkscroll">
          {c.unscheduled.map((cv) => (
            <div key={cv.id} data-card={cv.id} data-task-id={cv.id} onPointerDown={cv.onPointerDown} style={{ touchAction: 'manipulation' }}>
              <DS.TaskCard title={cv.title} labels={cv.labels} priority={cv.priority} assignees={cv.assignees} done={cv.done} onClick={cv.onOpen} />
              <DS.Button variant="subtle" size="sm" iconLeft="calendar" onClick={cv.onSchedule} style={{ marginTop: 4 }}>Set a date</DS.Button>
            </div>
          ))}
        </div>
      </aside>
    </div>
  );
}
