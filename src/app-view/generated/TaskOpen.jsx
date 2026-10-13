/* Generated from Taskeni Main App.dc.html by scripts/convert-dc.mjs, and maintained by hand since. */
/* eslint-disable */
import { Fragment } from 'react';
import { DS } from '@/ds';

export default function TaskOpen({ v }) {
  return (
    <div role="dialog" aria-modal="true" aria-label={v.task?.title ? "Task " + (v.task?.key || "") + ": " + v.task?.title : "Task"} style={{ position: "fixed", inset: "0", zIndex: "var(--z-drawer)", display: "flex", alignItems: "center", justifyContent: "center", padding: "28px" }}>
        <div className="tk-anim-scrim" onClick={v.task?.onClose} style={{ position: "absolute", inset: "0", background: "rgba(20, 20, 14, .38)", backdropFilter: "blur(8px)", WebkitBackdropFilter: "blur(8px)" }} />
        <div className="tk-anim-sheet" style={{ position: "relative", width: "min(860px, 100%)", height: "min(88vh, 920px)", boxShadow: "0 30px 80px rgba(10, 10, 6, .28)", borderRadius: "8px" }}>
          <DS.Drawer open={v.task?.open} title={v.task?.key} subtitle={v.task?.crumb} width={v.task?.width} actions={v.task?.headerActions} onClose={v.task?.onClose} inline={true}>
            {v.task?.missing ? (
              <div style={{ padding: "30px 0" }}>
                <DS.EmptyState icon="triangle-alert" title="This task was deleted" description="It is no longer on this board. Anything you had open here is gone." size="lg" action={v.task?.missingAction} />
              </div>
            ) : null}
            {v.task?.exists ? (
              <div style={{ display: "flex", flexDirection: "column", gap: "22px" }}>
                <div>
                  {v.task?.editingTitle ? (
                    <>
                    <DS.Textarea value={v.ui?.titleDraft} rows={2} onChange={v.task?.onTitleDraft} />
                    <div style={{ display: "flex", gap: "8px", marginTop: "8px" }}>
                      <DS.Button variant="primary" size="sm" onClick={v.task?.onSaveTitle}>
                        Save title
                      </DS.Button>
                      <DS.Button variant="subtle" size="sm" onClick={v.task?.onCancelTitle}>
                        Cancel
                      </DS.Button>
                    </div>
                    </>
                  ) : null}
                  {v.task?.showTitle ? (
                    <button type="button" onClick={v.task?.onEditTitle} title="Edit title" style={{ display: "block", width: "100%", textAlign: "left", border: "none", background: "none", padding: "0", cursor: "text", font: "var(--type-h2)", letterSpacing: "var(--tracking-tight)", color: "var(--text-primary)", textWrap: "pretty" }}>
                      {v.task?.title}
                    </button>
                  ) : null}
                  <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", gap: "8px", marginTop: "10px", font: "var(--type-meta)", color: "var(--text-tertiary)" }}>
                    <DS.Avatar name={v.task?.creatorName} color={v.task?.creatorColor} size="xs" />
                    <span>
                      {v.task?.byline}
                    </span>
                  </div>
                </div>
                {v.task?.isOccurrence ? (
                  <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", gap: "10px", padding: "12px 14px", borderRadius: "var(--radius-lg)", background: "var(--surface-info-subtle)", border: "1px solid var(--border-subtle)" }}>
                    <DS.Icon name="repeat" size={15} color="var(--text-info)" />
                    <span style={{ flex: "1", minWidth: "200px", font: "var(--type-body-sm)", color: "var(--text-primary)", textWrap: "pretty" }}>
                      {v.task?.seriesNote}
                    </span>
                    <DS.Button variant="secondary" size="sm" iconLeft="repeat" onClick={v.task?.onOpenSeries}>
                      Edit schedule
                    </DS.Button>
                  </div>
                ) : null}
                <div style={{ display: "grid", gap: "2px", gridTemplateColumns: "minmax(0, 1fr)" }}>
                  <DS.PropertyRow icon="users" label="Assignees">
                    <DS.Popover width="264px" align="start" title="Assignees" trigger={v.task?.assigneeTrigger}>
                      <div style={{ display: "flex", flexDirection: "column", gap: "1px", maxHeight: "232px", overflowY: "auto", margin: "-4px" }} className={"tkscroll"}>
                        {(v.task?.assigneeRows || []).map((p, i0) => (
                          <Fragment key={p != null && typeof p === 'object' && (p.id ?? p.key) != null ? String(p.id ?? p.key) + ':' + i0 : i0}>
                            <button type="button" onClick={p.onToggle} style={{ display: "flex", alignItems: "center", gap: "9px", width: "100%", padding: "6px 8px", border: "none", borderRadius: "var(--radius-md)", background: p.bg, textAlign: "left", cursor: "pointer", transition: "var(--transition-control)" }} className={"tkhl"}>
                              <DS.Avatar name={p.name} color={p.color} size="sm" />
                              <span style={{ flex: "1", minWidth: "0" }}>
                                <span style={{ display: "block", font: "var(--type-body-sm)", color: "var(--text-primary)", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
                                  {p.name}
                                </span>
                                <span style={{ display: "block", font: "var(--type-meta)", color: "var(--text-tertiary)", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
                                  {p.role}
                                </span>
                              </span>
                              {p.selected ? (
                                <DS.Icon name="check" size={15} color="var(--accent-primary)" />
                              ) : null}
                            </button>
                          </Fragment>
                        ))}
                      </div>
                    </DS.Popover>
                  </DS.PropertyRow>
                  <DS.PropertyRow icon="flag" label="Priority">
                    <DS.DropdownMenu onSelect={v.menuSelect} align="left" width="190px" items={v.task?.priorityMenu} trigger={v.task?.priorityTrigger} />
                  </DS.PropertyRow>
                  <DS.PropertyRow icon="tag" label="Labels">
                    <DS.Popover width="280px" align="start" title="Labels" trigger={v.task?.labelTrigger}>
                      <DS.MultiSelect options={v.task?.labelOptions} value={v.task?.labelIds} placeholder="Pick labels" onChange={v.task?.onLabels} />
                    </DS.Popover>
                  </DS.PropertyRow>
                  <DS.PropertyRow icon="calendar" label="Start date">
                    <DS.Popover width="300px" align="start" trigger={v.task?.startTrigger}>
                      <div>
                        <div style={{ display: "flex", alignItems: "center", gap: "8px", marginBottom: "8px" }}>
                          <DS.IconButton icon="chevron-left" label="Previous month" variant="subtle" size="sm" onClick={v.task?.onStartPrev} />
                          <span style={{ flex: "1", textAlign: "center", font: "var(--type-label)", color: "var(--text-secondary)" }}>
                            {v.task?.startMonthLabel}
                          </span>
                          <DS.IconButton icon="chevron-right" label="Next month" variant="subtle" size="sm" onClick={v.task?.onStartNext} />
                        </div>
                        <DS.DatePicker year={v.task?.startYear} month={v.task?.startMonth} selected={v.task?.startSelected} today={v.task?.startToday} onSelect={v.task?.onStartPick} onClear={v.task?.onStartClear} />
                      </div>
                    </DS.Popover>
                  </DS.PropertyRow>
                  <DS.PropertyRow icon="calendar-days" label="Due date">
                    <DS.Popover width="470px" align="start" trigger={v.task?.dueTrigger}>
                      <div style={{ display: "flex", gap: "12px", alignItems: "flex-start" }}>
                        <div style={{ flex: "1", minWidth: "0" }}>
                          <div style={{ display: "flex", alignItems: "center", gap: "8px", marginBottom: "8px" }}>
                            <DS.IconButton icon="chevron-left" label="Previous month" variant="subtle" size="sm" onClick={v.task?.onDuePrev} />
                            <span style={{ flex: "1", textAlign: "center", font: "var(--type-label)", color: "var(--text-secondary)" }}>
                              {v.task?.dueMonthLabel}
                            </span>
                            <DS.IconButton icon="chevron-right" label="Next month" variant="subtle" size="sm" onClick={v.task?.onDueNext} />
                          </div>
                          <DS.DatePicker year={v.task?.dueYear} month={v.task?.dueMonth} selected={v.task?.dueSelected} today={v.task?.dueToday} shortcuts={true} onSelect={v.task?.onDuePick} onClear={v.task?.onDueClear} />
                        </div>
                        <DS.TimePicker value={v.task?.dueTimeLabel} onSelect={v.task?.onDueTime} />
                      </div>
                    </DS.Popover>
                  </DS.PropertyRow>
                  <DS.PropertyRow icon="repeat" label="Repeats">
                    <button type="button" onClick={v.task?.onOpenSeries} style={{ display: "inline-flex", alignItems: "center", gap: "7px", border: "none", background: "none", padding: "0", cursor: "pointer", color: "var(--text-primary)", font: "var(--type-body-sm)" }}>
                      <DS.RecurrenceIndicator cadence={v.task?.cadence} showLabel={true} tone={v.task?.cadenceTone} />
                    </button>
                  </DS.PropertyRow>
                  <DS.PropertyRow icon="columns-3" label="List">
                    <DS.DropdownMenu onSelect={v.menuSelect} align="left" width="220px" items={v.task?.listMenu} trigger={v.task?.listTrigger} />
                  </DS.PropertyRow>
                  <DS.PropertyRow icon="clock" label="Created" interactive={false}>
                    <span style={{ color: "var(--text-tertiary)" }}>
                      {v.task?.createdLabel}
                    </span>
                  </DS.PropertyRow>
                  <DS.PropertyRow icon="bell" label="Reminder">
                    <DS.DropdownMenu onSelect={v.menuSelect} align="left" width="220px" items={v.task?.reminderMenu} trigger={v.task?.reminderTrigger} />
                  </DS.PropertyRow>
                  {(v.task?.customFields || []).map((cf, i0) => (
                    <Fragment key={cf != null && typeof cf === 'object' && (cf.id ?? cf.key) != null ? String(cf.id ?? cf.key) + ':' + i0 : i0}>
                      <DS.PropertyRow icon={cf.icon} label={cf.name}>
                        {cf.isSelect ? (
                          <DS.DropdownMenu onSelect={v.menuSelect} align="left" width="200px" items={cf.menu} trigger={cf.trigger} />
                        ) : null}
                        {cf.isCheck ? (
                          <button type="button" onClick={cf.onToggle} style={{ border: "none", background: "none", padding: "0", cursor: "pointer", font: "var(--type-body-sm)", color: "var(--text-primary)", textAlign: "left" }}>
                            {cf.display}
                          </button>
                        ) : null}
                        {cf.isInput ? (
                          <input key={cf.key} type={cf.inputType} defaultValue={cf.value} placeholder={cf.placeholder} onBlur={cf.onCommit} onKeyDown={cf.onKey} style={{ width: "100%", maxWidth: "220px", height: "28px", padding: "0 8px", borderRadius: "4px", border: "1px solid transparent", background: "transparent", font: "var(--type-body-sm)", color: "var(--text-primary)", outline: "none" }} className={["tkhm", "tkfn"].filter(Boolean).join(" ")} />
                        ) : null}
                      </DS.PropertyRow>
                    </Fragment>
                  ))}
                </div>
                <div style={{ display: "flex", gap: "10px", flexWrap: "wrap" }}>
                  <DS.Button variant={v.task?.completeVariant} iconLeft="circle-check" onClick={v.task?.onToggleDone}>
                    {v.task?.completeLabel}
                  </DS.Button>
                  <DS.Button variant="secondary" iconLeft="link" onClick={v.task?.onCopyLink}>
                    Copy link
                  </DS.Button>
                  <div style={{ flex: "1" }} />
                  <span style={{ font: "var(--type-meta)", color: "var(--text-tertiary)", alignSelf: "center" }}>
                    {v.task?.savedLabel}
                  </span>
                </div>
                <DS.Tabs value={v.task?.tab} items={v.task?.tabs} onChange={v.task?.onTab} />
                {v.task?.tabOverview ? (
                  <div style={{ display: "flex", flexDirection: "column", gap: "30px" }}>
                    <div>
                      <div style={{ font: "var(--type-label)", color: "var(--text-secondary)", marginBottom: "10px" }}>
                        Description
                      </div>
                      <DS.EditableDescription value={v.task?.description} placeholder="Add a description. What does done look like?" onSave={v.task?.onDescription} />
                    </div>
                    <div>
                      <div style={{ display: "flex", alignItems: "center", gap: "10px", marginBottom: "10px" }}>
                        <span style={{ font: "var(--type-label)", color: "var(--text-secondary)" }}>
                          Subtasks
                        </span>
                        <span style={{ font: "var(--type-meta)", color: "var(--text-tertiary)" }}>
                          {v.task?.subCount}
                        </span>
                      </div>
                      <div style={{ display: "flex", flexDirection: "column", borderRadius: "var(--radius-lg)", border: "1px solid var(--border-subtle)", overflow: "hidden" }}>
                        {(v.task?.subtasks || []).map((st, i0) => (
                          <Fragment key={st != null && typeof st === 'object' && (st.id ?? st.key) != null ? String(st.id ?? st.key) + ':' + i0 : i0}>
                            <div style={{ display: "flex", alignItems: "center", gap: "10px", minHeight: "40px", padding: "0 12px", borderBottom: "1px solid var(--border-subtle)" }} className={"tkho"}>
                              <input type="checkbox" checked={st.done} onChange={st.onToggle} aria-label="Mark subtask complete" style={{ width: "16px", height: "16px", accentColor: "var(--text-primary)", cursor: "pointer", flex: "0 0 auto" }} />
                              <button type="button" onClick={st.onOpen} style={{ flex: "1", minWidth: "0", border: "none", background: "none", padding: "0", cursor: "pointer", font: "var(--type-body-sm)", color: "var(--text-primary)", textAlign: "left", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis", textDecoration: st.deco, color: st.color }}>
                                {st.title}
                              </button>
                              <span style={{ font: "var(--type-meta)", color: "var(--text-tertiary)" }}>
                                {st.meta}
                              </span>
                            </div>
                          </Fragment>
                        ))}
                        <form onSubmit={v.task?.onAddSub} style={{ display: "flex", alignItems: "center", gap: "8px", padding: "6px 8px 6px 12px", margin: "0" }}>
                          <DS.Icon name="plus" size={15} color="var(--text-tertiary)" />
                          <input value={v.task?.subDraft} onChange={v.task?.onSubDraft} placeholder="Add a subtask" aria-label="New subtask title" style={{ flex: "1", minWidth: "0", height: "30px", border: "none", outline: "none", background: "transparent", font: "var(--type-body-sm)", color: "var(--text-primary)" }} />
                          {v.task?.hasSubDraft ? (
                            <DS.Button variant="primary" size="sm" onClick={v.task?.onAddSub}>
                              Add
                            </DS.Button>
                          ) : null}
                        </form>
                      </div>
                      {v.task?.hasParent ? (
                        <button type="button" onClick={v.task?.onOpenParent} style={{ marginTop: "8px", border: "none", background: "none", padding: "0", cursor: "pointer", font: "var(--type-body-sm)", color: "var(--text-primary)", textAlign: "left", font: "var(--type-meta)", color: "var(--text-secondary)", textDecoration: "underline", textUnderlineOffset: "3px" }}>
                          Subtask of {v.task?.parentTitle}
                        </button>
                      ) : null}
                    </div>
                    <div>
                      <div style={{ display: "flex", alignItems: "center", gap: "10px", marginBottom: "10px" }}>
                        <span style={{ font: "var(--type-label)", color: "var(--text-secondary)" }}>
                          Dependencies
                        </span>
                        <div style={{ flex: "1" }} />
                        <DS.DropdownMenu onSelect={v.menuSelect} align="right" width="300px" items={v.task?.blockerMenu} trigger={v.task?.blockerTrigger} />
                      </div>
                      {v.task?.noDeps ? (
                        <div style={{ padding: "12px 14px", borderRadius: "var(--radius-lg)", border: "1px dashed var(--border-default)", font: "var(--type-body-sm)", color: "var(--text-tertiary)" }}>
                          Nothing blocks this task.
                        </div>
                      ) : null}
                      {(v.task?.deps || []).map((dp, i0) => (
                        <Fragment key={dp != null && typeof dp === 'object' && (dp.id ?? dp.key) != null ? String(dp.id ?? dp.key) + ':' + i0 : i0}>
                          <div style={{ display: "flex", alignItems: "center", gap: "10px", minHeight: "40px", padding: "0 4px 0 12px", borderRadius: "var(--radius-lg)", border: "1px solid var(--border-subtle)", marginBottom: "6px" }}>
                            <span style={{ font: "var(--type-meta)", color: "var(--text-tertiary)", flex: "0 0 auto" }}>
                              {dp.rel}
                            </span>
                            <button type="button" onClick={dp.onOpen} style={{ flex: "1", minWidth: "0", border: "none", background: "none", padding: "0", cursor: "pointer", font: "var(--type-body-sm)", color: "var(--text-primary)", textAlign: "left", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
                              {dp.title}
                            </button>
                            <DS.Tag tone={dp.tone} size="sm">
                              {dp.status}
                            </DS.Tag>
                            {dp.canRemove ? (
                              <DS.IconButton icon="x" label="Remove dependency" variant="subtle" size="sm" onClick={dp.onRemove} />
                            ) : null}
                          </div>
                        </Fragment>
                      ))}
                    </div>
                    <div>
                      <div style={{ display: "flex", alignItems: "center", gap: "10px", marginBottom: "10px", flexWrap: "wrap" }}>
                        <span style={{ font: "var(--type-label)", color: "var(--text-secondary)" }}>
                          Time
                        </span>
                        <span style={{ font: "var(--type-meta)", color: "var(--text-tertiary)" }}>
                          {v.task?.timeSummary}
                        </span>
                        <div style={{ flex: "1" }} />
                        <DS.Button variant="subtle" size="sm" onClick={v.task?.onEstimate}>
                          {v.task?.estimateLabel}
                        </DS.Button>
                        <DS.Button variant="subtle" size="sm" iconLeft="plus" onClick={v.task?.onLogTime}>
                          Log time
                        </DS.Button>
                        <DS.Button variant={v.task?.timerVariant} size="sm" iconLeft="clock" onClick={v.task?.onTimer}>
                          {v.task?.timerLabel}
                        </DS.Button>
                      </div>
                      {v.task?.hasEstimate ? (
                        <DS.ProgressBar value={v.task?.timePct} />
                      ) : null}
                      {(v.task?.timeLogs || []).map((lg, i0) => (
                        <Fragment key={lg != null && typeof lg === 'object' && (lg.id ?? lg.key) != null ? String(lg.id ?? lg.key) + ':' + i0 : i0}>
                          <div style={{ display: "flex", alignItems: "center", gap: "10px", minHeight: "34px", font: "var(--type-body-sm)", color: "var(--text-secondary)" }}>
                            <span style={{ color: "var(--text-primary)", fontWeight: "var(--weight-medium)", minWidth: "64px" }}>
                              {lg.amount}
                            </span>
                            <span style={{ flex: "1", minWidth: "0", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
                              {lg.who}
                            </span>
                            {lg.canRemove ? (
                              <DS.IconButton icon="trash" label="Remove entry" variant="subtle" size="sm" onClick={lg.onRemove} />
                            ) : null}
                          </div>
                        </Fragment>
                      ))}
                    </div>
                    <div>
                      <div style={{ display: "flex", alignItems: "center", gap: "10px", marginBottom: "12px" }}>
                        <span style={{ font: "var(--type-label)", color: "var(--text-secondary)" }}>
                          Checklists
                        </span>
                        <div style={{ flex: "1" }} />
                        <DS.Button variant="subtle" size="sm" iconLeft="plus" onClick={v.task?.onAddChecklist}>
                          Add checklist
                        </DS.Button>
                      </div>
                      {v.task?.noChecklists ? (
                        <div style={{ padding: "14px 16px", borderRadius: "var(--radius-lg)", border: "1px dashed var(--border-default)", font: "var(--type-body-sm)", color: "var(--text-tertiary)" }}>
                          No checklists yet. Add one to break this task into steps.
                        </div>
                      ) : null}
                      <div style={{ display: "flex", flexDirection: "column", gap: "20px" }}>
                        {(v.task?.checklists || []).map((cl, i0) => (
                          <Fragment key={cl != null && typeof cl === 'object' && (cl.id ?? cl.key) != null ? String(cl.id ?? cl.key) + ':' + i0 : i0}>
                            <div style={{ padding: "14px", borderRadius: "var(--radius-2xl)", background: "var(--surface-subtle)", border: "1px solid var(--border-subtle)" }}>
                              <div style={{ display: "flex", alignItems: "center", gap: "10px", marginBottom: "10px" }}>
                                {cl.editingTitle ? (
                                  <>
                                  <div style={{ flex: "1" }}>
                                    <DS.Input value={v.ui?.clTitleDraft} size="sm" onChange={cl.onTitleDraft} />
                                  </div>
                                  <DS.IconButton icon="check" label="Save checklist name" variant="primary" size="sm" onClick={cl.onSaveTitle} />
                                  </>
                                ) : null}
                                {cl.showTitle ? (
                                  <>
                                  <button type="button" onClick={cl.onEditTitle} title="Rename checklist" style={{ border: "none", background: "none", padding: "0", cursor: "text", font: "var(--weight-medium) var(--text-sm)/1.3 var(--font-core)", color: "var(--text-primary)" }}>
                                    {cl.title}
                                  </button>
                                  <span style={{ font: "var(--type-meta)", color: "var(--text-tertiary)" }}>
                                    {cl.progressLabel}
                                  </span>
                                  <div style={{ flex: "1" }} />
                                  <DS.IconButton icon="trash" label="Delete checklist" variant="subtle" size="sm" onClick={cl.onDelete} />
                                  </>
                                ) : null}
                              </div>
                              <DS.ProgressBar value={cl.doneCount} max={cl.total} size="sm" />
                              <div style={{ display: "flex", flexDirection: "column", gap: "2px", marginTop: "12px" }}>
                                {(cl.items || []).map((it, i1) => (
                                  <Fragment key={it != null && typeof it === 'object' && (it.id ?? it.key) != null ? String(it.id ?? it.key) + ':' + i1 : i1}>
                                    <div style={{ display: "flex", alignItems: "center", gap: "8px", padding: "4px 2px", borderRadius: "var(--radius-md)" }} className={"tkhp"}>
                                      <DS.Checkbox checked={it.done} size="sm" onChange={it.onToggle} />
                                      {it.editing ? (
                                        <>
                                        <div style={{ flex: "1" }}>
                                          <DS.Input value={v.ui?.itemDraft} size="sm" onChange={it.onDraft} />
                                        </div>
                                        <DS.IconButton icon="check" label="Save item" variant="primary" size="sm" onClick={it.onSave} />
                                        <DS.IconButton icon="x" label="Cancel" variant="subtle" size="sm" onClick={it.onCancel} />
                                        </>
                                      ) : null}
                                      {it.showText ? (
                                        <>
                                        {it.done ? (
                                          <button type="button" onClick={it.onEdit} title="Edit item" style={{ flex: "1", minWidth: "0", textAlign: "left", border: "none", background: "none", padding: "2px 0", cursor: "text", font: "var(--type-body-sm)", color: "var(--text-tertiary)", textDecoration: "line-through" }}>
                                            {it.text}
                                          </button>
                                        ) : null}
                                        {it.open ? (
                                          <button type="button" onClick={it.onEdit} title="Edit item" style={{ flex: "1", minWidth: "0", textAlign: "left", border: "none", background: "none", padding: "2px 0", cursor: "text", font: "var(--type-body-sm)", color: "var(--text-primary)" }}>
                                            {it.text}
                                          </button>
                                        ) : null}
                                        <DS.IconButton icon="chevron-up" label="Move item up" variant="subtle" size="sm" disabled={it.isFirst} onClick={it.onUp} />
                                        <DS.IconButton icon="chevron-down" label="Move item down" variant="subtle" size="sm" disabled={it.isLast} onClick={it.onDown} />
                                        <DS.IconButton icon="x" label="Delete item" variant="subtle" size="sm" onClick={it.onDelete} />
                                        </>
                                      ) : null}
                                    </div>
                                  </Fragment>
                                ))}
                              </div>
                              <div style={{ display: "flex", gap: "8px", marginTop: "10px" }}>
                                <div style={{ flex: "1" }}>
                                  <DS.Input value={cl.newItem} size="sm" placeholder="Add an item" onChange={cl.onNewItem} />
                                </div>
                                <DS.Button variant="secondary" size="sm" onClick={cl.onAddItem}>
                                  Add
                                </DS.Button>
                              </div>
                            </div>
                          </Fragment>
                        ))}
                      </div>
                    </div>
                    <div>
                      <div style={{ display: "flex", alignItems: "center", gap: "10px", marginBottom: "12px" }}>
                        <span style={{ font: "var(--type-label)", color: "var(--text-secondary)" }}>
                          Attachments
                        </span>
                        <span style={{ font: "var(--type-meta)", color: "var(--text-tertiary)" }}>
                          {v.task?.attachCount}
                        </span>
                        <div style={{ flex: "1" }} />
                        <DS.Button variant="secondary" size="sm" iconLeft="upload" onClick={v.task?.onPickFiles}>
                          Choose files
                        </DS.Button>
                      </div>
                      <div onDragOver={v.task?.onDragOverFiles} onDrop={v.task?.onDropFiles} style={{ padding: "14px", borderRadius: "var(--radius-lg)", border: "1px dashed var(--border-default)", font: "var(--type-body-sm)", color: "var(--text-tertiary)", textAlign: "center", marginBottom: "10px" }}>
                        {v.task?.dropHint}
                      </div>
                      <div style={{ display: "flex", flexDirection: "column", gap: "8px" }}>
                        {(v.task?.attachments || []).map((a, i0) => (
                          <Fragment key={a != null && typeof a === 'object' && (a.id ?? a.key) != null ? String(a.id ?? a.key) + ':' + i0 : i0}>
                            <div>
                              <DS.AttachmentTile name={a.name} meta={a.meta} kind={a.kind} uploading={a.uploading} onOpen={a.onOpen} onRemove={a.onRemove} />
                              <div style={{ display: "flex", flexWrap: "wrap", gap: "8px", margin: "6px 0 2px", paddingLeft: "2px" }}>
                                {a.canCover ? (
                                  <DS.Button variant="subtle" size="sm" iconLeft="eye" onClick={a.onCover}>
                                    {a.coverLabel}
                                  </DS.Button>
                                ) : null}
                                {a.failed ? (
                                  <>
                                  <span style={{ font: "var(--type-meta)", color: "var(--text-danger)" }}>
                                    {a.errorText}
                                  </span>
                                  <DS.Button variant="secondary" size="sm" iconLeft="loader-circle" onClick={a.onRetry}>
                                    Retry upload
                                  </DS.Button>
                                  </>
                                ) : null}
                                {a.sessionOnly ? (
                                  <span style={{ font: "var(--type-meta)", color: "var(--text-warning)" }}>
                                    Kept in memory for this session only — too large for browser storage.
                                  </span>
                                ) : null}
                                {a.noPreview ? (
                                  <span style={{ font: "var(--type-meta)", color: "var(--text-tertiary)" }}>
                                    No preview for this format. Download to open it.
                                  </span>
                                ) : null}
                              </div>
                            </div>
                          </Fragment>
                        ))}
                      </div>
                    </div>
                    <div style={{ paddingTop: "22px", borderTop: "1px solid var(--border-subtle)" }}>
                      <div style={{ font: "var(--type-label)", color: "var(--text-secondary)", marginBottom: "14px" }}>
                        Comments
                      </div>
                      <div style={{ display: "flex", flexDirection: "column", gap: "14px" }}>
                        {(v.task?.comments || []).map((cm, i0) => (
                          <Fragment key={cm != null && typeof cm === 'object' && (cm.id ?? cm.key) != null ? String(cm.id ?? cm.key) + ':' + i0 : i0}>
                            <div>
                              {cm.editing ? (
                                <>
                                <DS.Textarea value={v.ui?.commentDraft} rows={3} onChange={cm.onDraft} />
                                <div style={{ display: "flex", gap: "8px", marginTop: "8px" }}>
                                  <DS.Button variant="primary" size="sm" onClick={cm.onSave}>
                                    Save changes
                                  </DS.Button>
                                  <DS.Button variant="subtle" size="sm" onClick={cm.onCancel}>
                                    Cancel
                                  </DS.Button>
                                </div>
                                </>
                              ) : null}
                              {cm.showBody ? (
                                <>
                                <DS.Comment author={cm.author} time={cm.time} body={cm.body} mentions={cm.mentions} edited={cm.edited} />
                                <div style={{ display: "flex", flexWrap: "wrap", gap: "6px", padding: "6px 0 0 34px" }}>
                                  {(cm.reactions || []).map((rx, i1) => (
                                    <Fragment key={rx != null && typeof rx === 'object' && (rx.id ?? rx.key) != null ? String(rx.id ?? rx.key) + ':' + i1 : i1}>
                                      <button type="button" onClick={rx.onToggle} title={rx.tip} aria-pressed={rx.on} style={{ display: "inline-flex", alignItems: "center", gap: "5px", height: "26px", padding: "0 9px", borderRadius: "8px", border: `1px solid ${rx.border ?? ''}`, background: rx.bg, cursor: "pointer", font: "var(--weight-medium) 12px/1 var(--font-core)", color: "var(--text-primary)" }} className={"tkhq"}>
                                        <DS.Icon name={rx.icon} size={13} color="var(--text-secondary)" />
                                        <span>
                                          {rx.label}
                                        </span>
                                      </button>
                                    </Fragment>
                                  ))}
                                </div>
                                {cm.mine ? (
                                  <div style={{ display: "flex", gap: "6px", padding: "2px 0 0 34px" }}>
                                    <DS.Button variant="subtle" size="sm" onClick={cm.onEdit}>
                                      Edit
                                    </DS.Button>
                                    <DS.Button variant="subtle" size="sm" onClick={cm.onDelete}>
                                      Delete
                                    </DS.Button>
                                  </div>
                                ) : null}
                                </>
                              ) : null}
                            </div>
                          </Fragment>
                        ))}
                      </div>
                      <div style={{ display: "flex", gap: "10px", marginTop: "18px" }}>
                        <DS.Avatar name={v.task?.meName} color={v.task?.meColor} size="sm" />
                        <div style={{ flex: "1", minWidth: "0" }}>
                          <DS.Textarea value={v.ui?.newComment} rows={3} placeholder="Write a comment…" onChange={v.task?.onNewComment} hint={v.task?.mentionHint} />
                          <div style={{ display: "flex", gap: "8px", marginTop: "8px" }}>
                            <DS.Button variant="primary" size="sm" onClick={v.task?.onPostComment}>
                              Comment
                            </DS.Button>
                          </div>
                        </div>
                      </div>
                    </div>
                  </div>
                ) : null}
                {v.task?.tabActivity ? (
                  <div style={{ display: "flex", flexDirection: "column", gap: "14px" }}>
                    {(v.task?.activity || []).map((a, i0) => (
                      <Fragment key={a != null && typeof a === 'object' && (a.id ?? a.key) != null ? String(a.id ?? a.key) + ':' + i0 : i0}>
                        <div style={{ display: "flex", alignItems: "flex-start", gap: "10px" }}>
                          <DS.Avatar name={a.name} color={a.color} size="sm" />
                          <span style={{ flex: "1", minWidth: "0", font: "var(--type-body-sm)", color: "var(--text-secondary)", textWrap: "pretty" }}>
                            <strong style={{ font: "var(--weight-medium) var(--text-sm)/1.5 var(--font-core)", color: "var(--text-primary)" }}>
                              {a.name}
                            </strong>
                            {" "}{a.text}{" "}
                          </span>
                          <span style={{ font: "var(--type-meta)", color: "var(--text-tertiary)", whiteSpace: "nowrap" }}>
                            {a.when}
                          </span>
                        </div>
                      </Fragment>
                    ))}
                  </div>
                ) : null}
                {v.task?.tabFiles ? (
                  <div style={{ display: "flex", flexDirection: "column", gap: "8px" }}>
                    {v.task?.noFiles ? (
                      <DS.EmptyState icon="paperclip" title="No files yet" description="Drop a file on the Overview tab, or choose one from your computer." action={v.task?.filesAction} />
                    ) : null}
                    {(v.task?.attachments || []).map((a, i0) => (
                      <Fragment key={a != null && typeof a === 'object' && (a.id ?? a.key) != null ? String(a.id ?? a.key) + ':' + i0 : i0}>
                        <DS.AttachmentTile name={a.name} meta={a.meta} kind={a.kind} uploading={a.uploading} onOpen={a.onOpen} onRemove={a.onRemove} />
                      </Fragment>
                    ))}
                  </div>
                ) : null}
              </div>
            ) : null}
          </DS.Drawer>
        </div>
      </div>
  );
}
