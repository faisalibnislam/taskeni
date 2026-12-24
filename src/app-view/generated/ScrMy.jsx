/* Generated from Taskeni Main App.dc.html by scripts/convert-dc.mjs, and maintained by hand since. */
import { Fragment } from 'react';
import { DS } from '@/ds';

export default function ScrMy({ v }) {
  return (
    <div style={{ paddingTop: "92px", paddingLeft: "var(--pad-page-x)", paddingRight: "var(--pad-page-x)" }} className={"tkpage"}>
                <div style={{ display: "flex", alignItems: "flex-end", gap: "16px", flexWrap: "wrap", marginBottom: "20px" }}>
                  <div style={{ flex: "1", minWidth: "180px" }}>
                    <div style={{ font: "var(--type-eyebrow)", letterSpacing: "var(--tracking-caps)", textTransform: "uppercase", color: "var(--text-tertiary)", marginBottom: "8px" }}>
                      {v.my?.eyebrow}
                    </div>
                    <h1 style={{ font: "var(--type-title-lg)", letterSpacing: "var(--tracking-display)", margin: "0" }}>
                      My tasks
                    </h1>
                  </div>
                  <DS.SegmentedControl value={v.my?.view} options={v.my?.views} onChange={v.my?.onView} />
                </div>
                <div style={{ display: "flex", alignItems: "center", gap: "8px", flexWrap: "wrap", marginBottom: "20px" }}>
                  <div style={{ flex: "1 1 150px", maxWidth: "220px" }}>
                    <DS.MultiSelect options={v.my?.boardOptions} value={v.my?.boardFilter} placeholder="All boards" onChange={v.my?.onBoardFilter} />
                  </div>
                  <div style={{ flex: "1 1 150px", maxWidth: "220px" }}>
                    <DS.MultiSelect options={v.priorityOptions} value={v.my?.priorityFilter} placeholder="Any priority" onChange={v.my?.onPriorityFilter} />
                  </div>
                  <DS.DropdownMenu onSelect={v.menuSelect} align="left" width="200px" items={v.my?.sort?.menu} trigger={v.my?.sort?.trigger} />
                  {v.my?.hasFilters ? (
                    <DS.Button variant="subtle" size="bar" iconLeft="x" onClick={v.my?.onClear}>
                      Clear filters
                    </DS.Button>
                  ) : null}
                  <span style={{ marginLeft: "auto", font: "var(--type-meta)", color: "var(--text-tertiary)", fontVariantNumeric: "tabular-nums" }}>
                    {v.my?.countLabel}
                  </span>
                </div>
                {v.my?.isList ? (
                  <>
                  {v.my?.empty ? (
                    <div style={{ padding: "40px 20px", borderRadius: "var(--radius-3xl)", background: "var(--surface-default)", border: "1px dashed var(--border-default)" }}>
                      <DS.EmptyState icon="circle-check" title={v.my?.emptyTitle} description={v.my?.emptyBody} size="lg" />
                    </div>
                  ) : null}
                  <div style={{ display: "flex", flexDirection: "column", gap: "24px" }}>
                    {(v.my?.groups || []).map((g, i0) => (
                      <Fragment key={g != null && typeof g === 'object' && (g.id ?? g.key) != null ? String(g.id ?? g.key) + ':' + i0 : i0}>
                        <section>
                          <div style={{ display: "flex", alignItems: "center", gap: "12px", minHeight: "28px", marginBottom: "6px" }}>
                            <h2 style={{ font: "var(--type-label)", color: "var(--text-secondary)", margin: "0" }}>
                              {g.title}
                            </h2>
                            <span style={{ font: "var(--type-label-sm)", color: "var(--text-tertiary)" }}>
                              {g.count}
                            </span>
                            {g.reschedule ? (
                              <DS.DropdownMenu align="right" width="232px" style={{ marginLeft: "auto" }} onSelect={v.menuSelect} items={g.reschedule} trigger={<DS.Button variant="subtle" size="sm" flush="end" iconLeft="calendar">Reschedule</DS.Button>} />
                            ) : null}
                          </div>
                          <div className="tk-rows" style={{ background: "var(--surface-default)", border: "1px solid var(--border-subtle)", borderRadius: "var(--radius-2xl)", overflow: "hidden", boxShadow: "var(--shadow-xs)" }}>
                            {(g.rows || []).map((row, i1) => (
                              <Fragment key={row != null && typeof row === 'object' && (row.id ?? row.key) != null ? String(row.id ?? row.key) + ':' + i1 : i1}>
                                <div data-task-id={row.id}><DS.TaskListRow title={row.title} done={row.done} priority={row.priority} labels={row.labels} due={row.due} dueStatus={row.dueStatus} assignee={row.assignee} subtasks={row.checklist} parent={row.parent} onToggle={row.onToggle} onClick={row.onOpen} /></div>
                              </Fragment>
                            ))}
                          </div>
                        </section>
                      </Fragment>
                    ))}
                  </div>
                  </>
                ) : null}
                {v.my?.isCalendar ? (
                  <div style={{ display: "flex", flexDirection: "column", gap: "20px" }}>
                    {(v.my?.agenda || []).map((day, i0) => (
                      <Fragment key={day != null && typeof day === 'object' && (day.id ?? day.key) != null ? String(day.id ?? day.key) + ':' + i0 : i0}>
                        <div>
                          <div style={{ display: "flex", alignItems: "center", gap: "8px", marginBottom: "8px" }}>
                            <span style={{ font: "var(--weight-medium) var(--text-sm)/1.3 var(--font-core)" }}>
                              {day.label}
                            </span>
                            <span style={{ font: "var(--type-meta)", color: "var(--text-tertiary)" }}>
                              {day.count}
                            </span>
                          </div>
                          <div className="tk-rows" style={{ background: "var(--surface-default)", border: "1px solid var(--border-subtle)", borderRadius: "var(--radius-2xl)", overflow: "hidden", boxShadow: "var(--shadow-xs)" }}>
                            {(day.rows || []).map((row, i1) => (
                              <Fragment key={row != null && typeof row === 'object' && (row.id ?? row.key) != null ? String(row.id ?? row.key) + ':' + i1 : i1}>
                                <div data-task-id={row.id}><DS.TaskListRow title={row.title} done={row.done} priority={row.priority} labels={row.labels} due={row.due} dueStatus={row.dueStatus} assignee={row.assignee} subtasks={row.checklist} parent={row.parent} onToggle={row.onToggle} onClick={row.onOpen} /></div>
                              </Fragment>
                            ))}
                          </div>
                        </div>
                      </Fragment>
                    ))}
                  </div>
                ) : null}
              </div>
  );
}
