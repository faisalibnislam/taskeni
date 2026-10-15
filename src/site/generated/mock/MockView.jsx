/* Generated from Taskeni App Mock.dc.html by scripts/convert-dc.mjs. Edit the generator or regenerate rather than hand-editing structure. */
/* eslint-disable */
import { Fragment } from 'react';
import { DS } from '@/ds';

export default function MockView({ v }) {
  return (
    <div ref={v.rootRef} style={{ position: "relative", width: "100%", height: v.outerH, aspectRatio: v.ratio, overflow: "hidden", background: "var(--surface-page)", fontFamily: "var(--font-core)", color: "var(--text-primary)", textAlign: "left" }} className={"tkmock"}>
      <div style={{ position: "absolute", left: "0", top: "0", width: "1120px", height: `${v.canvasH ?? ''}px`, transform: `scale(${v.scale ?? ''})`, transformOrigin: "top left", display: "flex", background: "var(--surface-page)", pointerEvents: "none" }} className={"tkmock"}>
        {v.chrome ? (
          <div style={{ flex: "0 0 236px", padding: "12px 0 12px 12px" }}>
            <div style={{ height: "100%", borderRadius: "12px", background: "var(--surface-default)", border: "1px solid var(--border-subtle)", overflow: "hidden", display: "flex", flexDirection: "column" }}>
              <DS.SideNav sections={v.nav} active={v.active} brand={v.brand} footer={v.navFooter} {...v.navProps} />
            </div>
          </div>
        ) : null}
        <div style={{ flex: "1", minWidth: "0", display: "flex", flexDirection: "column" }}>
          <div style={{ display: "flex", justifyContent: "flex-end", padding: "12px 20px 0" }}>
            <div style={{ display: "flex", gap: "8px", padding: "6px", borderRadius: "12px", background: "var(--surface-default)", border: "1px solid var(--border-subtle)" }}>
              <div style={{ width: "280px" }}>
                <DS.SearchField size="sm" placeholder="Search boards and tasks" shortcut="⌘K" />
              </div>
              <DS.Button variant="primary" size="sm" iconLeft="plus" {...v.darkBtn}>
                Add a task
              </DS.Button>
              <span style={{ display: "inline-flex", "--accent-primary": "var(--red-500)" }}>
                <DS.IconButton icon="bell" size="sm" label="Notifications" variant="secondary" badge={3} {...v.darkBtn} />
              </span>
            </div>
          </div>
          <div style={{ flex: "1", minHeight: "0", overflow: "hidden", padding: "22px 24px 0" }}>
            {v.isBoard ? (
              <div>
                <div style={{ display: "flex", alignItems: "center", gap: "12px", marginBottom: "6px" }}>
                  <span style={{ display: "inline-flex", alignItems: "center", justifyContent: "center", width: "38px", height: "38px", borderRadius: "8px", background: "var(--surface-muted)" }}>
                    <DS.Icon name="columns-3" size={18} />
                  </span>
                  <span style={{ font: "var(--type-title-lg)", letterSpacing: "var(--tracking-display)" }}>
                    {v.boardName}
                  </span>
                  <DS.Tag tone="gray" size="md">
                    Workspace visible
                  </DS.Tag>
                </div>
                <div style={{ font: "var(--type-body-sm)", color: "var(--text-secondary)", marginBottom: "14px" }}>
                  {v.boardDesc}
                </div>
                <div style={{ display: "flex", alignItems: "center", gap: "10px", marginBottom: "16px" }}>
                  <DS.SegmentedControl value={v.view} options={v.viewOptions} />
                  <div style={{ width: "220px" }}>
                    <DS.SearchField size="sm" placeholder="Search this board" />
                  </div>
                  <DS.Button variant="secondary" size="sm" iconLeft="funnel">
                    Filter
                  </DS.Button>
                  <div style={{ flex: "1" }} />
                  <DS.AvatarGroup members={v.people} size="md" max={4} />
                </div>
                <div style={{ display: "flex", gap: "12px", alignItems: "flex-start" }}>
                  {(v.columns || []).map((col, i0) => (
                    <Fragment key={col != null && typeof col === 'object' && (col.id ?? col.key) != null ? String(col.id ?? col.key) + ':' + i0 : i0}>
                      <div style={{ flex: "0 0 256px", padding: "10px", borderRadius: "10px", background: "var(--surface-sunken)" }}>
                        <div style={{ display: "flex", alignItems: "center", gap: "8px", padding: "2px 4px 10px" }}>
                          <span style={{ width: "7px", height: "7px", borderRadius: "50%", background: "var(--text-primary)" }} />
                          <span style={{ font: "var(--weight-medium) var(--text-sm)/1 var(--font-core)" }}>
                            {col.name}
                          </span>
                          <span style={{ font: "var(--type-label-sm)", color: "var(--text-tertiary)" }}>
                            {col.count}
                          </span>
                        </div>
                        <div style={{ display: "flex", flexDirection: "column", gap: "8px" }}>
                          {(col.cards || []).map((c, i1) => (
                            <Fragment key={c != null && typeof c === 'object' && (c.id ?? c.key) != null ? String(c.id ?? c.key) + ':' + i1 : i1}>
                              <DS.TaskCard title={c.title} id={c.key} labels={c.labels} priority={c.priority} due={c.due} dueStatus={c.dueStatus} assignees={c.assignees} checklist={c.checklist} comments={c.comments} />
                            </Fragment>
                          ))}
                        </div>
                      </div>
                    </Fragment>
                  ))}
                </div>
              </div>
            ) : null}
            {v.isList ? (
              <div>
                <div style={{ display: "flex", alignItems: "center", gap: "12px", marginBottom: "6px" }}>
                  <span style={{ display: "inline-flex", alignItems: "center", justifyContent: "center", width: "38px", height: "38px", borderRadius: "8px", background: "var(--surface-muted)" }}>
                    <DS.Icon name="columns-3" size={18} />
                  </span>
                  <span style={{ font: "var(--type-title-lg)", letterSpacing: "var(--tracking-display)" }}>
                    {v.boardName}
                  </span>
                  <DS.Tag tone="gray" size="md">
                    Workspace visible
                  </DS.Tag>
                </div>
                <div style={{ font: "var(--type-body-sm)", color: "var(--text-secondary)", marginBottom: "14px" }}>
                  {v.boardDesc}
                </div>
                <div style={{ display: "flex", alignItems: "center", gap: "10px", marginBottom: "16px" }}>
                  <DS.SegmentedControl value={v.view} options={v.viewOptions} />
                  <div style={{ width: "220px" }}>
                    <DS.SearchField size="sm" placeholder="Search this board" />
                  </div>
                  <DS.Button variant="secondary" size="sm" iconLeft="funnel">
                    Filter
                  </DS.Button>
                  <div style={{ flex: "1" }} />
                  <DS.AvatarGroup members={v.people} size="md" max={4} />
                </div>
                <div style={{ display: "flex", flexDirection: "column", gap: "16px" }}>
                  {(v.columns || []).map((col, i0) => (
                    <Fragment key={col != null && typeof col === 'object' && (col.id ?? col.key) != null ? String(col.id ?? col.key) + ':' + i0 : i0}>
                      <div>
                        <div style={{ display: "flex", gap: "8px", marginBottom: "8px", font: "var(--type-label)", color: "var(--text-secondary)" }}>
                          {col.name}
                          <span style={{ color: "var(--text-tertiary)" }}>
                            {col.count}
                          </span>
                        </div>
                        <div style={{ border: "1px solid var(--border-subtle)", borderRadius: "8px", overflow: "hidden", background: "var(--surface-default)" }}>
                          {(col.cards || []).map((c, i1) => (
                            <Fragment key={c != null && typeof c === 'object' && (c.id ?? c.key) != null ? String(c.id ?? c.key) + ':' + i1 : i1}>
                              <DS.TaskListRow title={c.title} id={c.key} priority={c.priority} labels={c.labels} due={c.due} dueStatus={c.dueStatus} assignee={c.assignee} subtasks={c.checklist} />
                            </Fragment>
                          ))}
                        </div>
                      </div>
                    </Fragment>
                  ))}
                </div>
              </div>
            ) : null}
            {v.isTable ? (
              <div>
                <div style={{ display: "flex", alignItems: "center", gap: "12px", marginBottom: "6px" }}>
                  <span style={{ display: "inline-flex", alignItems: "center", justifyContent: "center", width: "38px", height: "38px", borderRadius: "8px", background: "var(--surface-muted)" }}>
                    <DS.Icon name="columns-3" size={18} />
                  </span>
                  <span style={{ font: "var(--type-title-lg)", letterSpacing: "var(--tracking-display)" }}>
                    {v.boardName}
                  </span>
                  <DS.Tag tone="gray" size="md">
                    Workspace visible
                  </DS.Tag>
                </div>
                <div style={{ font: "var(--type-body-sm)", color: "var(--text-secondary)", marginBottom: "14px" }}>
                  {v.boardDesc}
                </div>
                <div style={{ display: "flex", alignItems: "center", gap: "10px", marginBottom: "16px" }}>
                  <DS.SegmentedControl value={v.view} options={v.viewOptions} />
                  <div style={{ width: "220px" }}>
                    <DS.SearchField size="sm" placeholder="Search this board" />
                  </div>
                  <DS.Button variant="secondary" size="sm" iconLeft="funnel">
                    Filter
                  </DS.Button>
                  <div style={{ flex: "1" }} />
                  <DS.AvatarGroup members={v.people} size="md" max={4} />
                </div>
                <div style={{ borderRadius: "8px", overflow: "hidden", border: "1px solid var(--border-subtle)", background: "var(--surface-default)" }}>
                  <DS.DataTable columns={v.tableCols} rows={v.tableRows} sort={v.tableSort} />
                </div>
              </div>
            ) : null}
            {v.isTimeline ? (
              <div>
                <div style={{ display: "flex", alignItems: "center", gap: "12px", marginBottom: "6px" }}>
                  <span style={{ display: "inline-flex", alignItems: "center", justifyContent: "center", width: "38px", height: "38px", borderRadius: "8px", background: "var(--surface-muted)" }}>
                    <DS.Icon name="columns-3" size={18} />
                  </span>
                  <span style={{ font: "var(--type-title-lg)", letterSpacing: "var(--tracking-display)" }}>
                    {v.boardName}
                  </span>
                  <DS.Tag tone="gray" size="md">
                    Workspace visible
                  </DS.Tag>
                </div>
                <div style={{ font: "var(--type-body-sm)", color: "var(--text-secondary)", marginBottom: "14px" }}>
                  {v.boardDesc}
                </div>
                <div style={{ display: "flex", alignItems: "center", gap: "10px", marginBottom: "16px" }}>
                  <DS.SegmentedControl value={v.view} options={v.viewOptions} />
                  <div style={{ width: "220px" }}>
                    <DS.SearchField size="sm" placeholder="Search this board" />
                  </div>
                  <DS.Button variant="secondary" size="sm" iconLeft="funnel">
                    Filter
                  </DS.Button>
                  <div style={{ flex: "1" }} />
                  <DS.AvatarGroup members={v.people} size="md" max={4} />
                </div>
                <div style={{ borderRadius: "8px", overflow: "hidden", border: "1px solid var(--border-subtle)", background: "var(--surface-default)" }}>
                  <div style={{ display: "grid", gridTemplateColumns: "200px minmax(0, 1fr)", borderBottom: "1px solid var(--border-subtle)", background: "var(--surface-subtle)" }}>
                    <div style={{ padding: "10px 14px", font: "var(--type-label-sm)", color: "var(--text-tertiary)" }}>
                      Task
                    </div>
                    <div style={{ display: "grid", gridTemplateColumns: "repeat(21, minmax(0, 1fr))" }}>
                      {(v.tlDays || []).map((d, i0) => (
                        <Fragment key={d != null && typeof d === 'object' && (d.id ?? d.key) != null ? String(d.id ?? d.key) + ':' + i0 : i0}>
                          <div style={{ padding: "6px 0", textAlign: "center", borderLeft: "1px solid var(--border-subtle)", background: d.bg }}>
                            <div style={{ font: "var(--type-meta)", color: "var(--text-tertiary)" }}>
                              {d.wd}
                            </div>
                            <div style={{ font: "var(--weight-medium) 12px/1.3 var(--font-core)", color: d.color }}>
                              {d.n}
                            </div>
                          </div>
                        </Fragment>
                      ))}
                    </div>
                  </div>
                  {(v.tlRows || []).map((t, i0) => (
                    <Fragment key={t != null && typeof t === 'object' && (t.id ?? t.key) != null ? String(t.id ?? t.key) + ':' + i0 : i0}>
                      <div style={{ display: "grid", gridTemplateColumns: "200px minmax(0, 1fr)", borderBottom: "1px solid var(--border-subtle)", height: "44px" }}>
                        <div style={{ padding: "6px 14px", display: "flex", flexDirection: "column", justifyContent: "center", minWidth: "0" }}>
                          <span style={{ font: "var(--type-body-sm)", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
                            {t.title}
                          </span>
                          <span style={{ font: "var(--type-meta)", color: "var(--text-tertiary)" }}>
                            {t.meta}
                          </span>
                        </div>
                        <div style={{ position: "relative", backgroundImage: "linear-gradient(to right, var(--border-subtle) 1px, transparent 1px)", backgroundSize: "calc(100% / 21) 100%" }}>
                          <div style={{ position: "absolute", top: "0", bottom: "0", left: "33.8%", width: "2px", background: "var(--red-500)", opacity: ".5" }} />
                          <div style={{ position: "absolute", top: "10px", height: "24px", left: t.left, width: t.width, borderRadius: "6px", border: `1px solid ${t.border ?? ''}`, background: t.bg, padding: "0 8px", font: "var(--weight-medium) 12px/22px var(--font-core)", whiteSpace: "nowrap", overflow: "hidden" }}>
                            {t.who}
                          </div>
                        </div>
                      </div>
                    </Fragment>
                  ))}
                </div>
              </div>
            ) : null}
            {v.isMy ? (
              <div>
                <div style={{ font: "var(--type-title-lg)", letterSpacing: "var(--tracking-display)", marginBottom: "18px" }}>
                  My tasks
                </div>
                <div style={{ display: "flex", flexDirection: "column", gap: "18px" }}>
                  {(v.myGroups || []).map((g, i0) => (
                    <Fragment key={g != null && typeof g === 'object' && (g.id ?? g.key) != null ? String(g.id ?? g.key) + ':' + i0 : i0}>
                      <div>
                        <div style={{ display: "flex", alignItems: "center", gap: "8px", marginBottom: "8px" }}>
                          <span style={{ width: "6px", height: "6px", borderRadius: "50%", background: g.dot }} />
                          <span style={{ font: "var(--type-eyebrow)", letterSpacing: "var(--tracking-caps)", textTransform: "uppercase", color: "var(--text-tertiary)" }}>
                            {g.title}
                          </span>
                          <span style={{ font: "var(--type-label-sm)", color: "var(--text-tertiary)" }}>
                            {g.count}
                          </span>
                        </div>
                        <div style={{ display: "flex", flexDirection: "column", gap: "6px" }}>
                          {(g.rows || []).map((c, i1) => (
                            <Fragment key={c != null && typeof c === 'object' && (c.id ?? c.key) != null ? String(c.id ?? c.key) + ':' + i1 : i1}>
                              <DS.TaskListRow title={c.title} id={c.key} priority={c.priority} due={c.due} dueStatus={c.dueStatus} assignee={c.assignee} {...v.rowProps} />
                            </Fragment>
                          ))}
                        </div>
                      </div>
                    </Fragment>
                  ))}
                </div>
              </div>
            ) : null}
            {v.isActivity ? (
              <div>
                <div style={{ font: "var(--type-title-lg)", letterSpacing: "var(--tracking-display)" }}>
                  Team activity
                </div>
                <div style={{ font: "var(--type-body-sm)", color: "var(--text-secondary)", margin: "6px 0 18px" }}>
                  68 updates across the boards you can open in Taskeni Team
                </div>
                {(v.actDays || []).map((d, i0) => (
                  <Fragment key={d != null && typeof d === 'object' && (d.id ?? d.key) != null ? String(d.id ?? d.key) + ':' + i0 : i0}>
                    <div style={{ marginBottom: "16px" }}>
                      <div style={{ font: "var(--type-label)", color: "var(--text-secondary)", marginBottom: "8px" }}>
                        {d.label}
                      </div>
                      <div style={{ display: "flex", flexDirection: "column", gap: "6px" }}>
                        {(d.items || []).map((a, i1) => (
                          <Fragment key={a != null && typeof a === 'object' && (a.id ?? a.key) != null ? String(a.id ?? a.key) + ':' + i1 : i1}>
                            <div style={{ display: "flex", alignItems: "center", gap: "10px", padding: "9px 14px", borderRadius: "8px", border: "1px solid var(--border-subtle)", background: "var(--surface-default)" }}>
                              <DS.Avatar name={a.name} color={a.color} size="sm" />
                              <span style={{ flex: "1", minWidth: "0", font: "var(--type-body-sm)", color: "var(--text-secondary)" }}>
                                <strong style={{ fontWeight: "500", color: "var(--text-primary)" }}>
                                  {a.name}
                                </strong>
                                {" "}{a.text}{" "}
                                <span style={{ color: "var(--text-link)" }}>
                                  {a.target}
                                </span>
                              </span>
                              <span style={{ font: "var(--type-meta)", color: "var(--text-tertiary)" }}>
                                {a.when}
                              </span>
                            </div>
                          </Fragment>
                        ))}
                      </div>
                    </div>
                  </Fragment>
                ))}
              </div>
            ) : null}
            {v.isHome ? (
              <div style={{ display: "flex", flexDirection: "column", gap: "14px", marginTop: "24px" }}>
                <div style={{ display: "flex", gap: "14px" }}>
                  <div style={{ flex: "3", display: "flex", borderRadius: "12px", overflow: "hidden", border: "1px solid var(--border-subtle)", background: "var(--surface-default)" }}>
                    <div style={{ flex: "0 0 250px", padding: "16px 18px", background: "var(--tk-hero)", display: "flex", flexDirection: "column", alignItems: "center", gap: "10px" }}>
                      <div style={{ alignSelf: "flex-start", font: "var(--type-label)" }}>
                        Your progress
                      </div>
                      <DS.ProgressRing value={v.homePct} size={120} thickness={9} tone="success" />
                      <div style={{ display: "flex", alignItems: "baseline", gap: "6px" }}>
                        <span style={{ font: "var(--type-metric-sm)" }}>
                          3
                        </span>
                        <span style={{ font: "var(--type-label-sm)" }}>
                          of 11 done
                        </span>
                      </div>
                      <div style={{ display: "flex", gap: "8px", width: "100%" }}>
                        <div style={{ flex: "1", padding: "8px", borderRadius: "8px", background: "rgba(255,255,255,.3)" }}>
                          <div style={{ font: "var(--type-metric-sm)" }}>
                            3
                          </div>
                          <div style={{ font: "var(--type-label-sm)" }}>
                            Overdue
                          </div>
                        </div>
                        <div style={{ flex: "1", padding: "8px", borderRadius: "8px", background: "rgba(255,255,255,.3)" }}>
                          <div style={{ font: "var(--type-metric-sm)" }}>
                            4
                          </div>
                          <div style={{ font: "var(--type-label-sm)" }}>
                            This week
                          </div>
                        </div>
                      </div>
                    </div>
                    <div style={{ flex: "1", minWidth: "0", padding: "16px 18px" }}>
                      <div style={{ display: "flex", alignItems: "center", marginBottom: "10px" }}>
                        <span style={{ font: "var(--type-h3)", flex: "1" }}>
                          Your tasks
                        </span>
                        <DS.Button variant="subtle" size="sm" iconRight="arrow-right">
                          See all
                        </DS.Button>
                      </div>
                      <div style={{ marginBottom: "10px" }}>
                        <DS.SegmentedControl value="all" options={v.dueTabs} size="sm" />
                      </div>
                      <div style={{ display: "flex", flexDirection: "column", gap: "6px" }}>
                        {(v.homeRows || []).map((c, i0) => (
                          <Fragment key={c != null && typeof c === 'object' && (c.id ?? c.key) != null ? String(c.id ?? c.key) + ':' + i0 : i0}>
                            <DS.TaskListRow title={c.title} priority={c.priority} due={c.due} dueStatus={c.dueStatus} assignee={c.assignee} {...v.rowProps} />
                          </Fragment>
                        ))}
                      </div>
                    </div>
                  </div>
                  <div style={{ flex: "2", minWidth: "0", padding: "16px 18px", borderRadius: "12px", border: "1px solid var(--border-subtle)", background: "var(--surface-default)" }}>
                    <div style={{ font: "var(--type-h3)", marginBottom: "4px" }}>
                      Every board at a glance
                    </div>
                    <div style={{ font: "var(--type-meta)", color: "var(--text-tertiary)", marginBottom: "12px" }}>
                      Done, open, and overdue over the last 14 days
                    </div>
                    {(v.glance || []).map((g, i0) => (
                      <Fragment key={g != null && typeof g === 'object' && (g.id ?? g.key) != null ? String(g.id ?? g.key) + ':' + i0 : i0}>
                        <div style={{ display: "flex", alignItems: "center", gap: "10px", padding: "9px 0", borderTop: "1px solid var(--border-subtle)" }}>
                          <div style={{ flex: "1", minWidth: "0" }}>
                            <div style={{ font: "var(--weight-medium) 13px/1.3 var(--font-core)" }}>
                              {g.name}
                            </div>
                            <div style={{ font: "var(--type-meta)", color: "var(--text-tertiary)" }}>
                              {g.meta}
                            </div>
                          </div>
                          <div style={{ flex: "0 0 90px", height: "6px", borderRadius: "99px", background: "var(--surface-sunken)", overflow: "hidden" }}>
                            <div style={{ height: "100%", width: g.pct, background: "var(--leaf-500)" }} />
                          </div>
                          <span style={{ flex: "0 0 26px", textAlign: "right", font: "var(--type-label-sm)", color: g.odColor }}>
                            {g.od}
                          </span>
                        </div>
                      </Fragment>
                    ))}
                  </div>
                </div>
                <div style={{ padding: "16px 18px", borderRadius: "12px", border: "1px solid var(--border-subtle)", background: "var(--surface-default)" }}>
                  <div style={{ display: "flex", alignItems: "baseline", gap: "10px", marginBottom: "12px" }}>
                    <span style={{ font: "var(--type-h3)" }}>
                      Team overview
                    </span>
                    <span style={{ font: "var(--type-meta)", color: "var(--text-tertiary)" }}>
                      9 boards · 6 people
                    </span>
                  </div>
                  <div style={{ display: "flex", gap: "2px", height: "26px", borderRadius: "6px", overflow: "hidden" }}>
                    <span style={{ width: "31%", background: "#BEDC8C" }} />
                    <span style={{ width: "22%", background: "#AED8DC" }} />
                    <span style={{ width: "26%", background: "#FBE77C" }} />
                    <span style={{ width: "21%", background: "#F2AE9F" }} />
                  </div>
                  <div style={{ display: "flex", gap: "18px", marginTop: "10px", font: "var(--type-label-sm)", color: "var(--text-secondary)" }}>
                    <span>
                      Done 18
                    </span>
                    <span>
                      Open 13
                    </span>
                    <span>
                      Due soon 15
                    </span>
                    <span>
                      Overdue 12
                    </span>
                  </div>
                </div>
              </div>
            ) : null}
            {v.isTask ? (
              <div style={{ maxWidth: "760px" }}>
                <div style={{ font: "var(--type-meta)", color: "var(--text-tertiary)" }}>
                  Content calendar · Editing · TSK-273
                </div>
                <div style={{ font: "var(--type-title-lg)", letterSpacing: "var(--tracking-display)", margin: "8px 0 16px" }}>
                  Permissions guide rewrite
                </div>
                <div style={{ display: "flex", flexDirection: "column" }}>
                  <DS.PropertyRow icon="users" label="Assignees">
                    <DS.AvatarGroup members={v.taskPeople} size="sm" />
                  </DS.PropertyRow>
                  <DS.PropertyRow icon="flag" label="Priority">
                    <DS.PriorityBadge priority="high" />
                  </DS.PropertyRow>
                  <DS.PropertyRow icon="calendar-days" label="Due date">
                    <DS.DueDateBadge date="Sep 30, 2026" status="soon" />
                  </DS.PropertyRow>
                  <DS.PropertyRow icon="clock" label="Time">
                    <span style={{ font: "var(--type-body-sm)" }}>
                      2h 15m tracked of 4h
                    </span>
                  </DS.PropertyRow>
                </div>
                <DS.PropertyRow icon="tag" label="Labels">
                  <DS.Tag tone="gray" size="sm">
                    Docs
                  </DS.Tag>
                  <DS.Tag tone="blue" size="sm">
                    Support
                  </DS.Tag>
                </DS.PropertyRow>
                <div style={{ marginTop: "16px", font: "var(--type-label)", color: "var(--text-secondary)", marginBottom: "6px" }}>
                  Description
                </div>
                <p style={{ margin: "0 0 16px", font: "var(--type-body-sm)", color: "var(--text-secondary)" }}>
                  Rewrite the permissions guide for the new guest roles. Cover private boards, single-board guests, and what admins can change.
                </p>
                <div style={{ marginTop: "4px", font: "var(--type-label)", color: "var(--text-secondary)", marginBottom: "8px" }}>
                  Subtasks{" "}
                  <span style={{ color: "var(--text-tertiary)" }}>
                    2 of 3
                  </span>
                </div>
                <div style={{ border: "1px solid var(--border-subtle)", borderRadius: "8px", overflow: "hidden", background: "var(--surface-default)" }}>
                  {(v.subs || []).map((c, i0) => (
                    <Fragment key={c != null && typeof c === 'object' && (c.id ?? c.key) != null ? String(c.id ?? c.key) + ':' + i0 : i0}>
                      <DS.TaskListRow title={c.title} done={c.done} />
                    </Fragment>
                  ))}
                </div>
                <div style={{ marginTop: "16px", font: "var(--type-label)", color: "var(--text-secondary)", marginBottom: "8px" }}>
                  Comments
                </div>
                <div style={{ display: "flex", flexDirection: "column", gap: "10px" }}>
                  {(v.taskComments || []).map((cm, i0) => (
                    <Fragment key={cm != null && typeof cm === 'object' && (cm.id ?? cm.key) != null ? String(cm.id ?? cm.key) + ':' + i0 : i0}>
                      <DS.Comment author={cm.author} time={cm.time} body={cm.body} />
                    </Fragment>
                  ))}
                </div>
              </div>
            ) : null}
          </div>
        </div>
      </div>
    </div>
  );
}
