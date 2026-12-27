/* Generated from Taskeni Main App.dc.html by scripts/convert-dc.mjs, and maintained by hand since. */
import { Fragment } from 'react';
import { DS } from '@/ds';
import { BoardCalendar, QuickFilters, PresenceFaces, BoardScrollbar, TimelineBar, BoardGuide, GuideFirstVisit, Swimlanes } from '../features';

export default function ScrBoard({ v }) {
  return (
    <>
    <div style={{ flex: "0 0 auto", padding: "92px var(--pad-page-x) 0" }}>
                <div style={{ display: "flex", alignItems: "flex-start", gap: "12px 16px", flexWrap: "wrap" }}>
                  <div style={{ flex: "1 1 360px", minWidth: "0" }}>
                    {v.board?.editingName ? (
                      <div style={{ display: "flex", gap: "8px", alignItems: "center", marginBottom: "8px" }}>
                        <div style={{ flex: "1", maxWidth: "420px" }}>
                          <DS.Input value={v.ui?.boardNameDraft} size="lg" onChange={v.board?.onNameDraft} />
                        </div>
                        <DS.Button variant="primary" size="sm" onClick={v.board?.onSaveName}>
                          Save
                        </DS.Button>
                        <DS.Button variant="subtle" size="sm" onClick={v.board?.onCancelName}>
                          Cancel
                        </DS.Button>
                      </div>
                    ) : null}
                    {v.board?.showName ? (
                      <div data-ctx={'boardcanvas:' + v.board?.id} style={{ display: "flex", alignItems: "center", gap: "12px 12px", flexWrap: "wrap" }}>
                        <span style={{ display: "flex", alignItems: "center", gap: "12px", minWidth: "0" }}>
                          <button type="button" onClick={v.board?.onIcon} title={"Change icon and colour (" + (v.board?.lookName || "") + ")"} aria-label="Change board icon and colour" style={{ display: "inline-flex", alignItems: "center", justifyContent: "center", flex: "0 0 auto", width: "36px", height: "36px", padding: "0", border: "none", borderRadius: "8px", background: "none", cursor: "pointer", transition: "var(--transition-control)" }} className={"tk-tile-btn"}>
                            <DS.BoardIcon board={v.board?.look} size="xl" />
                          </button>
                          <h1 style={{ display: "flex", flex: "0 1 auto", minWidth: "0", margin: "0", font: "inherit" }}><button className="tk-edit" type="button" onClick={v.board?.onEditName} title="Rename board" style={{ flex: "0 1 auto", minWidth: "0", border: "none", background: "none", padding: "0", cursor: "text", textAlign: "left", font: "var(--type-title-lg)", letterSpacing: "var(--tracking-display)", color: "var(--text-primary)", textWrap: "balance" }}>
                            {v.board?.name}
                          </button></h1>
                          {/* My star (personal): the board shows in the sidebar's Starred section. */}
                          <button type="button" onClick={v.board?.onStar} aria-pressed={!!v.board?.starred} aria-label={v.board?.starLabel} title={v.board?.starLabel} className="tk-star-btn" data-on={v.board?.starred ? "" : undefined} style={{ display: "inline-flex", alignItems: "center", justifyContent: "center", flex: "0 0 auto", width: "32px", height: "32px", padding: "0", border: "none", borderRadius: "var(--radius-md)", background: "none", cursor: "pointer", color: v.board?.starred ? "var(--text-warning)" : "var(--text-tertiary)", transition: "var(--transition-control)" }}>
                            <DS.Icon name="star" size={19} strokeWidth={1.75} fill={v.board?.starred ? "currentColor" : "none"} />
                          </button>
                        </span>
                        <DS.DropdownMenu onSelect={v.menuSelect} align="left" width="220px" items={v.board?.visMenu} trigger={v.board?.visTrigger} />
                      </div>
                    ) : null}
                    {v.board?.editingDesc ? (
                      <div style={{ maxWidth: "640px", marginTop: "12px" }}>
                        <DS.Textarea value={v.ui?.boardDescDraft} rows={3} onChange={v.board?.onDescDraft} />
                        <div style={{ display: "flex", gap: "8px", marginTop: "8px" }}>
                          <DS.Button variant="primary" size="sm" onClick={v.board?.onSaveDesc}>
                            Save
                          </DS.Button>
                          <DS.Button variant="subtle" size="sm" onClick={v.board?.onCancelDesc}>
                            Cancel
                          </DS.Button>
                        </div>
                      </div>
                    ) : null}
                    {v.board?.showDesc ? (
                      <button className="tk-edit" type="button" onClick={v.board?.onEditDesc} title="Edit description" style={{ display: "block", marginTop: "8px", maxWidth: "var(--content-measure)", border: "none", background: "none", padding: "0", textAlign: "left", cursor: "text", font: "var(--type-body-sm)", color: "var(--text-primary)", textWrap: "pretty" }}>
                        {v.board?.description}
                      </button>
                    ) : null}
                  </div>
                  <div style={{ display: "flex", alignItems: "center", gap: "8px", flex: "0 0 auto", flexWrap: "nowrap", height: "36px" }}>
                    <PresenceFaces v={v} room={'board:' + v.board?.id} />
                    {(v.board?.members || []).length ? <DS.AvatarGroup members={v.board?.members} size="md" max={4} /> : null}
                    <DS.Button variant="secondary" size="bar" iconLeft="user-plus" onClick={v.board?.onInvite}>
                      Invite
                    </DS.Button>
                    <DS.DropdownMenu onSelect={v.menuSelect} align="right" width="238px" items={v.board?.settingsMenu} trigger={v.board?.settingsTrigger} />
                    <DS.Button variant="primary" size="bar" iconLeft="plus" onClick={v.board?.onNewTask}>
                      New task
                    </DS.Button>
                  </div>
                </div>
                {/* The toolbar picks a layout from its own width (skin.css, .tk-btools): one row when wide;
                    views, search and Filter, then the quick filters, when medium; stacked when narrow. */}
                <div className="tk-btools">
                <div className="tk-btools-grid" data-view={v.board?.viewGuide ? "guide" : undefined}>
                  <div className="tk-bt-view"><DS.SegmentedControl value={v.board?.viewValue} options={v.board?.viewOptions} onChange={v.board?.onView} /></div>
                  {/* The guide is a page, not a list of tasks: nothing on it to search or filter. */}
                  {v.board?.viewGuide ? null : <>
                  <div className="tk-bt-search">
                    <DS.SearchField value={v.ui?.boardQ} size="sm" placeholder="Search this board" style={{ maxWidth: "none" }} onChange={v.board?.onQuery} onClear={v.board?.onClearQuery} />
                  </div>
                  <div className="tk-bt-chips tk-noscrollbar"><QuickFilters v={v} /></div>
                  <div className="tk-bt-tools">
                  <DS.Popover width="300px" align="end" title="Filters" trigger={v.board?.filterTrigger}>
                    <div style={{ display: "flex", flexDirection: "column", gap: "16px" }}>
                      <div>
                        <div style={{ font: "var(--type-label)", color: "var(--text-secondary)", marginBottom: "8px" }}>
                          Assignees
                        </div>
                        <DS.MemberPicker members={v.board?.memberOptions} value={v.board?.filterAssignees} placeholder="Anyone" onChange={v.board?.onFilterAssignees} />
                      </div>
                      <div>
                        <div style={{ font: "var(--type-label)", color: "var(--text-secondary)", marginBottom: "8px" }}>
                          Labels
                        </div>
                        <DS.MultiSelect style={{ maxWidth: "none" }} options={v.board?.labelOptions} value={v.board?.filterLabels} placeholder="Any label" onChange={v.board?.onFilterLabels} />
                      </div>
                      <div>
                        <div style={{ font: "var(--type-label)", color: "var(--text-secondary)", marginBottom: "8px" }}>
                          Priority
                        </div>
                        <DS.MultiSelect style={{ maxWidth: "none" }} options={v.priorityOptions} value={v.board?.filterPriority} placeholder="Any priority" onChange={v.board?.onFilterPriority} />
                      </div>
                      <div>
                        <div style={{ font: "var(--type-label)", color: "var(--text-secondary)", marginBottom: "8px" }}>
                          Due date
                        </div>
                        <DS.Select value={v.board?.filterDue} options={v.dueFilterOptions} style={{ maxWidth: "none" }} onChange={v.board?.onFilterDue} />
                      </div>
                      <div>
                        <div style={{ font: "var(--type-label)", color: "var(--text-secondary)", marginBottom: "8px" }}>
                          Completion
                        </div>
                        <DS.Select value={v.board?.filterDone} options={v.doneFilterOptions} style={{ maxWidth: "none" }} onChange={v.board?.onFilterDone} />
                      </div>
                      <div style={{ display: "flex", justifyContent: "space-between", gap: "8px", margin: "0 -12px -12px", padding: "12px", borderTop: "1px solid var(--border-subtle)" }}>
                        <DS.Button variant="secondary" size="sm" iconLeft="star" onClick={v.board?.onSaveFilter}>
                          Save filter
                        </DS.Button>
                        <DS.Button variant="subtle" size="sm" iconLeft="x" onClick={v.board?.onClearFilters}>
                          Clear all
                        </DS.Button>
                      </div>
                    </div>
                  </DS.Popover>
                  {v.board?.hasSaved ? (
                    <DS.DropdownMenu onSelect={v.menuSelect} align="right" width="240px" items={v.board?.savedMenu} trigger={v.board?.savedTrigger} />
                  ) : null}
                  {v.board?.showSort ? (
                    <DS.DropdownMenu onSelect={v.menuSelect} align="right" width="200px" items={v.board?.sort?.menu} trigger={v.board?.sort?.trigger} />
                  ) : null}
                  {v.board?.laneControl ? (
                    <DS.DropdownMenu onSelect={v.menuSelect} align="right" width="200px" items={v.board.laneControl.menu} trigger={v.board.laneControl.trigger} />
                  ) : null}
                  </div>
                  {(v.board?.activeFilters || []).length || v.board?.hasFilters ? (
                  <div className="tk-bt-active">
                  {(v.board?.activeFilters || []).map((f, i0) => (
                    <Fragment key={f != null && typeof f === 'object' && (f.id ?? f.key) != null ? String(f.id ?? f.key) + ':' + i0 : i0}>
                      <DS.Tag tone="orange" size="md" onRemove={f.onRemove}>
                        {f.label}
                      </DS.Tag>
                    </Fragment>
                  ))}
                  {v.board?.hasFilters ? (
                    <DS.Button variant="subtle" size="sm" onClick={v.board?.onClearFilters}>
                      Clear all
                    </DS.Button>
                  ) : null}
                  </div>
                  ) : null}
                  </>}
                </div>
                </div>
              </div>
    {v.board?.viewList ? (
                <div className="tk-tabroom" style={{ display: "flex", flexDirection: "column", gap: "24px", padding: "8px var(--pad-page-x) 60px" }}>
                  {(v.board?.groups || []).map((g, i0) => (
                    <Fragment key={g != null && typeof g === 'object' && (g.id ?? g.key) != null ? String(g.id ?? g.key) + ':' + i0 : i0}>
                      <section data-drop-list={g.canDrag ? g.id : undefined}>
                        <div style={{ display: "flex", alignItems: "center", gap: "12px", marginBottom: "12px" }}>
                          <h2 style={{ font: "var(--type-label)", color: "var(--text-secondary)", margin: "0" }}>
                            {g.title}
                          </h2>
                          <span style={{ font: "var(--type-label-sm)", color: "var(--text-tertiary)" }}>
                            {g.count}
                          </span>
                          {g.total ? (
                            <span title={g.totalTip} style={{ display: "inline-flex", alignItems: "center", gap: "2px", font: "var(--type-label-sm)", color: "var(--text-secondary)", fontVariantNumeric: "tabular-nums" }}>
                              <DS.Icon name="sigma" size={12} color="var(--text-tertiary)" />
                              {g.total}
                            </span>
                          ) : null}
                        </div>
                        <div className="tk-rows" data-over={g.isOver ? "" : undefined} style={{ background: "var(--surface-default)", border: "1px solid var(--border-subtle)", borderRadius: "var(--radius-2xl)", overflow: "hidden", boxShadow: "var(--shadow-xs)" }}>
                          {g.empty ? (
                            <div className="tk-rows-empty">
                              {g.emptyText}
                            </div>
                          ) : null}
                          {(g.rows || []).map((row, i1) => (
                            <Fragment key={row != null && typeof row === 'object' && (row.id ?? row.key) != null ? String(row.id ?? row.key) + ':' + i1 : i1}>
                              <div data-task-id={row.isPlaceholder ? undefined : row.id} data-card={g.canDrag ? row.id : undefined} data-placeholder={g.canDrag && row.isPlaceholder ? row.id : undefined} onPointerDown={g.canDrag ? row.onPointerDown : undefined} className={row.isPlaceholder ? "tk-lrow-slot" : undefined} style={{ touchAction: "manipulation" }}><DS.TaskListRow grip={g.canDrag} title={row.title} done={row.done} priority={row.priority} labels={row.labels} due={row.due} dueStatus={row.dueStatus} assignee={row.assignee} subtasks={row.checklist} vote={row.vote} onToggle={row.onToggle} onClick={row.onOpen} /></div>
                            </Fragment>
                          ))}
                          {g.composing ? (
                            <div style={{ display: "flex", alignItems: "center", gap: "8px", minHeight: "44px", padding: "4px 8px 4px var(--tk-add-x, 30px)", boxShadow: "none" }}>
                              <DS.Icon name="plus" size={15} color="var(--text-tertiary)" />
                              <input value={v.ui?.composerText || ""} onChange={g.onComposerChange} onKeyDown={g.onComposerKey} autoFocus placeholder="Task title, then press Enter" aria-label={"New task in " + g.title} style={{ flex: "1", minWidth: "0", height: "32px", marginLeft: "24px", border: "none", outline: "none", background: "transparent", font: "var(--type-body-sm)", color: "var(--text-primary)" }} />
                              <DS.Button variant="primary" size="sm" onClick={g.onComposerSave}>Add task</DS.Button>
                              <DS.Button variant="subtle" size="sm" onClick={g.onComposerCancel}>Cancel</DS.Button>
                            </div>
                          ) : (
                            <button type="button" onClick={g.onAdd} aria-label={"Add task to " + g.title} className="tk-addrow">
                              <DS.Icon name="plus" size={15} />Add task
                            </button>
                          )}
                        </div>
                      </section>
                    </Fragment>
                  ))}
                </div>
              ) : null}
    {v.board?.viewTable ? (
                <div className="tk-tabroom" style={{ padding: "4px var(--pad-page-x) 60px" }}>
                  <div style={{ overflowX: "auto", borderRadius: "var(--radius-2xl)", background: "var(--surface-default)", border: "1px solid var(--border-subtle)", boxShadow: "var(--shadow-xs)" }} className={"tkscroll"}>
                    <div style={{ minWidth: "1060px" }}>
                      <DS.DataTable columns={v.board?.table?.columns} rows={v.board?.table?.rows} sort={v.board?.table?.sort} onSort={v.board?.table?.onSort} onRowClick={v.board?.table?.onRow} empty={v.board?.table?.empty} footer={v.board?.table?.footer} style={{ border: "none", borderRadius: 0, boxShadow: "none" }} />
                    </div>
                  </div>
                </div>
              ) : null}
    {v.board?.viewCalendar ? <BoardCalendar v={v} /> : null}
    {v.board?.viewGuide ? <BoardGuide v={v} /> : null}
    <GuideFirstVisit v={v} />
    {v.board?.viewTimeline ? (
                <div className="tk-tabroom" style={{ padding: "4px var(--pad-page-x) 60px", display: "flex", flexDirection: "column", gap: "12px" }}>
                  <div style={{ display: "flex", alignItems: "center", gap: "8px", flexWrap: "wrap" }}>
                    <DS.IconButton icon="chevron-left" label="Earlier" variant="secondary" size="bar" onClick={v.board?.tl?.onPrev} />
                    <DS.Button variant="secondary" size="bar" onClick={v.board?.tl?.onToday}>
                      Today
                    </DS.Button>
                    <DS.IconButton icon="chevron-right" label="Later" variant="secondary" size="bar" onClick={v.board?.tl?.onNext} />
                    <span style={{ font: "var(--type-label)", color: "var(--text-primary)", marginLeft: "8px" }}>
                      {v.board?.tl?.range}
                    </span>
                    <div style={{ flex: "1" }} />
                    <span style={{ font: "var(--type-meta)", color: "var(--text-tertiary)" }}>
                      {v.board?.tl?.undated}
                    </span>
                  </div>
                  <div style={{ overflowX: "auto", borderRadius: "var(--radius-2xl)", background: "var(--surface-default)", border: "1px solid var(--border-subtle)", boxShadow: "var(--shadow-xs)" }} className={"tkscroll"}>
                    <div style={{ position: "relative", minWidth: "980px" }}>
                      {/* One grid behind every row: day lines, weekends and today. */}
                      <div aria-hidden="true" style={{ position: "absolute", top: "0", bottom: "0", left: "240px", right: "0", display: "grid", gridTemplateColumns: "repeat(28, minmax(0, 1fr))", pointerEvents: "none" }}>
                        {(v.board?.tl?.days || []).map((d, i0) => (
                          <span key={i0} style={{ position: "relative", borderLeft: "1px solid var(--border-subtle)", background: d.weekend ? "color-mix(in srgb, var(--surface-muted) 45%, transparent)" : "transparent" }}>
                            {d.today ? <span style={{ position: "absolute", top: "48px", bottom: "0", left: "50%", width: "2px", marginLeft: "-1px", background: "var(--red-500)", opacity: ".55" }} /> : null}
                          </span>
                        ))}
                      </div>
                      <div style={{ display: "grid", gridTemplateColumns: "240px minmax(0, 1fr)", position: "relative", borderBottom: "1px solid var(--border-subtle)" }}>
                        <div style={{ display: "flex", alignItems: "center", padding: "0 16px", background: "var(--surface-subtle)", font: "var(--type-label)", color: "var(--text-tertiary)" }}>
                          Task
                        </div>
                        <div style={{ display: "grid", gridTemplateColumns: "repeat(28, minmax(0, 1fr))" }}>
                          {(v.board?.tl?.days || []).map((d, i0) => (
                            <Fragment key={d != null && typeof d === 'object' && (d.id ?? d.key) != null ? String(d.id ?? d.key) + ':' + i0 : i0}>
                              <div style={{ display: "flex", flexDirection: "column", alignItems: "center", justifyContent: "center", gap: "2px", height: "48px", borderLeft: "1px solid var(--border-subtle)", background: d.weekend ? "var(--surface-muted)" : "var(--surface-subtle)" }}>
                                <div style={{ font: "var(--type-meta)", color: "var(--text-tertiary)" }}>
                                  {d.wd}
                                </div>
                                <div style={{ display: "grid", placeItems: "center", minWidth: "22px", height: "20px", borderRadius: "var(--radius-md)", background: d.today ? "var(--surface-inverse)" : "transparent", font: "var(--weight-medium) 12px/1 var(--font-core)", fontVariantNumeric: "tabular-nums", color: d.color }}>
                                  {d.n}
                                </div>
                              </div>
                            </Fragment>
                          ))}
                        </div>
                      </div>
                      {v.board?.tl?.isEmpty ? (
                        <div style={{ padding: "28px 16px", textAlign: "center", font: "var(--type-body-sm)", color: "var(--text-tertiary)" }}>
                          No tasks with dates in this range. Add a start or due date to a task to see it here.
                        </div>
                      ) : null}
                      {(v.board?.tl?.rows || []).map((t, i0) => (
                        <Fragment key={t != null && typeof t === 'object' && (t.id ?? t.key) != null ? String(t.id ?? t.key) + ':' + i0 : i0}>
                          <div data-ctx={t.ctx} style={{ display: "grid", gridTemplateColumns: "240px minmax(0, 1fr)", position: "relative", borderBottom: "1px solid var(--border-subtle)", minHeight: "52px" }}>
                            <button type="button" onClick={t.onOpen} style={{ display: "flex", flexDirection: "column", justifyContent: "center", gap: "1px", padding: "8px 16px", border: "none", background: "transparent", textAlign: "left", cursor: "pointer", minWidth: "0" }} className={"tkhg"}>
                              <span style={{ font: "var(--type-body-sm)", color: "var(--text-primary)", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
                                {t.title}
                              </span>
                              <span style={{ font: "var(--type-meta)", color: "var(--text-tertiary)", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
                                {t.meta}
                              </span>
                            </button>
                            <div style={{ position: "relative" }}>
                              <TimelineBar t={t} />
                            </div>
                          </div>
                        </Fragment>
                      ))}
                    </div>
                  </div>
                </div>
              ) : null}
    {v.board?.viewBoard && v.board?.lanes ? <Swimlanes v={v} /> : null}
    {v.board?.viewBoard && !v.board?.lanes ? (
                <>
                {/* Fills the window under the header: each list's cards scroll inside it, and the
                    board scrolls sideways with the bar below (BoardScrollbar). */}
                <div data-ctx={'boardcanvas:' + v.board?.id} style={{ flex: "1 1 0", minHeight: "320px", display: "flex", gap: "var(--gap-board-column)", padding: "4px var(--pad-page-x) 0", overflowX: "auto", alignItems: "flex-start" }} className={"tkscroll tkboard"}>
                  {(v.board?.lists || []).map((col, i0) => (
                    <Fragment key={col != null && typeof col === 'object' && (col.id ?? col.key) != null ? String(col.id ?? col.key) + ':' + i0 : i0}>
                      <section data-ctx={col.ctx} data-drop-list={col.id} style={{ position: "relative", display: "flex", flexDirection: "column", width: "var(--board-column-width)", flex: "0 0 auto", maxHeight: "100%", padding: "12px", borderRadius: "var(--radius-2xl)", background: "var(--tk-column)", transition: "var(--transition-control)" }}>
                        {col.isOver ? (
                          <span style={{ position: "absolute", inset: "0", borderRadius: "var(--radius-2xl)", border: "1px solid var(--border-accent)", background: "var(--tk-hero)", opacity: ".55", pointerEvents: "none" }} />
                        ) : null}
                        {col.isListTarget ? (
                          <span style={{ position: "absolute", top: "6px", bottom: "6px", left: "-9px", width: "3px", borderRadius: "3px", background: "var(--accent-primary)" }} />
                        ) : null}
                        <header style={{ position: "relative", display: "flex", alignItems: "center", gap: "8px", padding: "4px 8px 12px" }}>
                          <span data-list-handle={col.id} onPointerDown={col.onHandleDown} title="Drag to reorder this list" style={{ display: "inline-flex", cursor: "grab", touchAction: "none" }}>
                            <DS.Icon name="grip-vertical" size={14} color="var(--sage-400)" />
                          </span>
                          <span style={{ width: "7px", height: "7px", borderRadius: "50%", background: "var(--accent-primary)", flex: "0 0 auto" }} />
                          {col.editing ? (
                            <>
                            <div style={{ flex: "1" }}>
                              <DS.Input value={v.ui?.listNameDraft} size="sm" onChange={col.onNameDraft} />
                            </div>
                            <DS.IconButton icon="check" label="Save list name" variant="primary" size="sm" onClick={col.onSaveName} />
                            <DS.IconButton icon="x" label="Cancel" variant="subtle" size="sm" onClick={col.onCancelName} />
                            </>
                          ) : null}
                          {col.showName ? (
                            <>
                            <button className="tk-edit" type="button" onClick={col.onEditName} title="Rename list" style={{ maxWidth: "130px", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap", border: "none", background: "none", padding: "0", cursor: "text", font: "var(--weight-medium) var(--text-sm)/1 var(--font-core)", color: "var(--text-primary)" }}>
                              {col.name}
                            </button>
                            <span title={col.countTip} style={{ font: "var(--type-label-sm)", color: col.countColor }}>
                              {col.count}
                            </span>
                            {col.total ? (
                              <span title={col.totalTip} style={{ display: "inline-flex", alignItems: "center", gap: "2px", flex: "0 0 auto", font: "var(--type-label-sm)", color: "var(--text-secondary)", fontVariantNumeric: "tabular-nums", whiteSpace: "nowrap" }}>
                                <DS.Icon name="sigma" size={12} color="var(--text-tertiary)" />
                                {col.total}
                              </span>
                            ) : null}
                            {col.isCompletion ? (
                              <DS.Tag tone="teal" size="sm" icon="circle-check" title="Completes tasks moved here" />
                            ) : null}
                            <div style={{ flex: "1" }} />
                            <DS.IconButton icon="plus" label={col.addLabel} variant="subtle" size="sm" onClick={col.onAdd} />
                            <DS.DropdownMenu onSelect={v.menuSelect} align="right" width="228px" items={col.menu} trigger={col.menuTrigger} />
                            </>
                          ) : null}
                        </header>
                        <div data-cut-lines="" style={{ position: "relative", display: "flex", flexDirection: "column", gap: "var(--gap-board-card)", overflowY: "auto", minHeight: "0", flex: "0 1 auto", margin: "0 -12px", padding: "1px 12px 2px" }} className={"tkscroll"}>
                          {col.emptyVisible ? (
                            <div style={{ padding: "16px 12px", borderRadius: "var(--radius-lg)", border: "1px dashed var(--border-default)", font: "var(--type-body-sm)", color: "var(--text-tertiary)", textWrap: "pretty" }}>
                              {col.emptyText}
                            </div>
                          ) : null}
                          {(col.cards || []).map((c, i1) => (
                            <Fragment key={c != null && typeof c === 'object' && (c.id ?? c.key) != null ? String(c.id ?? c.key) + ':' + i1 : i1}>
                              <div data-card={c.id} data-task-id={c.isPlaceholder ? undefined : c.id} onPointerDown={c.onPointerDown} style={{ position: "relative", touchAction: "manipulation" }}>
                                {c.isPlaceholder ? (
                                  <div data-placeholder={c.id} style={{ borderRadius: "var(--radius-xl)", border: "1px dashed var(--border-strong)", background: "var(--surface-muted)" }}>
                                    <span style={{ display: "block", padding: "var(--pad-card-compact)", font: "var(--type-body-sm)", color: "var(--text-tertiary)", opacity: ".5" }}>
                                      {c.title}
                                    </span>
                                  </div>
                                ) : null}
                                {c.showCard ? (
                                  <>
                                  <DS.TaskCard title={c.title} labels={c.labels} priority={c.priority} due={c.due} dueStatus={c.dueStatus} assignees={c.assignees} comments={c.comments} attachments={c.attachments} checklist={c.checklist} recurrence={c.recurrence} cover={c.cover} done={c.done} chips={c.chips} faded={c.faded} vote={c.vote} onClick={c.onOpen} />
                                  <span className="tk-card-menu" data-tk-reveal="" style={{ position: "absolute", top: "8px", right: "8px" }}>
                                    <DS.DropdownMenu onSelect={v.menuSelect} align="right" width="232px" items={c.menu} trigger={c.menuTrigger} />
                                  </span>
                                  </>
                                ) : null}
                              </div>
                            </Fragment>
                          ))}
                          {col.composing ? (
                            <div className="tk-composer" ref={(el) => { if (el && !el.dataset.shown) { el.dataset.shown = "1"; el.scrollIntoView({ block: "nearest" }); } }} style={{ padding: "12px", borderRadius: "var(--radius-xl)", background: "var(--surface-default)", border: "1px solid var(--border-accent)" }}>
                              <textarea value={v.ui?.composerText} rows={2} placeholder="Task title, then press Enter" aria-label="Task title" autoFocus onChange={col.onComposerChange} onKeyDown={col.onComposerKey} style={{ display: "block", width: "100%", padding: "0", border: "none", outline: "none", resize: "none", fieldSizing: "content", minHeight: "37px", background: "transparent", font: "var(--weight-regular) var(--text-sm)/1.42 var(--font-core)", color: "var(--text-primary)" }} />
                              <div style={{ display: "flex", gap: "8px", marginTop: "8px" }}>
                                <DS.Button variant="primary" size="sm" onClick={col.onComposerSave}>
                                  Add task
                                </DS.Button>
                                <DS.Button variant="subtle" size="sm" onClick={col.onComposerCancel}>
                                  Cancel
                                </DS.Button>
                              </div>
                            </div>
                          ) : null}
                        </div>
{/* While the composer is open its own button adds the task; a second one below would be the same thing. */}
                        {col.composing ? null : (<button type="button" onClick={col.onAdd} style={{ display: "flex", alignItems: "center", gap: "8px", width: "100%", marginTop: "8px", padding: "8px", border: "none", borderRadius: "var(--radius-lg)", background: "transparent", color: "var(--text-tertiary)", font: "var(--type-body-sm)", cursor: "pointer", transition: "var(--transition-control)" }} className={"tkhh"}>
                          <DS.Icon name="plus" size={15} />
                          {" "}Add task{" "}
                        </button>)}
                      </section>
                    </Fragment>
                  ))}
                  <div style={{ width: "260px", flex: "0 0 auto" }}>
                    {v.board?.addingList ? (
                      <div style={{ padding: "12px", borderRadius: "var(--radius-2xl)", background: "var(--surface-sunken)" }}>
                        <DS.Input value={v.ui?.newListName} size="sm" placeholder="List name" onChange={v.board?.onNewListName} />
                        <div style={{ display: "flex", gap: "8px", marginTop: "8px" }}>
                          <DS.Button variant="primary" size="sm" onClick={v.board?.onAddListSave}>
                            Add list
                          </DS.Button>
                          <DS.Button variant="subtle" size="sm" onClick={v.board?.onAddListCancel}>
                            Cancel
                          </DS.Button>
                        </div>
                      </div>
                    ) : null}
                    {v.board?.notAddingList ? (
                      <button type="button" onClick={v.board?.onAddList} style={{ display: "flex", alignItems: "center", gap: "8px", width: "100%", padding: "12px 16px", border: "1px dashed var(--border-default)", borderRadius: "var(--radius-2xl)", background: "transparent", color: "var(--text-secondary)", font: "var(--type-body-sm)", cursor: "pointer", transition: "var(--transition-control)" }} className={"tkhi"}>
                        <DS.Icon name="plus" size={15} />
                        {" "}Add another list{" "}
                      </button>
                    ) : null}
                  </div>
                </div>
                <BoardScrollbar />
                </>
              ) : null}
    </>
  );
}
