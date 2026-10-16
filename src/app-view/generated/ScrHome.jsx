/* Generated from Taskeni Main App.dc.html by scripts/convert-dc.mjs, and maintained by hand since. */
import { Fragment } from 'react';
import { DS } from '@/ds';
import { HomeExtras } from '../features';

export default function ScrHome({ v }) {
  return (
    <div style={{ flex: "1", minHeight: "0", overflowY: "auto", paddingTop: "92px", paddingLeft: "var(--pad-page-x)", paddingRight: "var(--pad-page-x)" }} className={"tkscroll tkpage"}>
                <HomeExtras v={v} />
                <div style={{ display: "flex", flexDirection: "column", gap: "14px", marginBottom: "16px" }}>
                  <div style={{ display: "flex", flexWrap: "wrap", gap: "12px", alignItems: "stretch" }}>
                    <div style={{ flex: "1 1 270px", minWidth: "0", display: "flex", flexDirection: "column", gap: "8px", padding: "12px 10px 10px", borderRadius: "8px", background: "var(--tk-hero)", border: "1px solid var(--tk-hero)" }}>
                      <span style={{ font: "var(--type-section)", textTransform: "uppercase", letterSpacing: "var(--tracking-section)", paddingLeft: "2px" }}>
                        At a glance
                      </span>
                      <button type="button" onClick={v.charts?.gauge?.onOpen} style={{ position: "relative", display: "flex", flexDirection: "column", alignItems: "center", padding: "12px 10px 10px", border: "none", borderRadius: "7px", background: "transparent", color: "var(--text-primary)", cursor: "pointer", textAlign: "center" }}>
                        <span style={{ font: "var(--type-chip)", textTransform: "uppercase", background: "color-mix(in srgb, var(--surface-default) 40%, transparent)", borderRadius: "4px", padding: "5px 8px" }}>
                          Assigned to you
                        </span>
                        <span style={{ position: "relative", display: "block", width: "100%", maxWidth: "320px", marginTop: "2px" }}>
                          <svg viewBox={v.charts?.gauge?.viewBox} style={{ display: "block", width: "100%", height: "auto" }}>
                            <defs>
                              <linearGradient id="tkGaugeFill" x1="0" y1="0" x2="1" y2="0">
                                <stop offset="0" style={{ stopColor: "var(--text-primary)" }} />
                                <stop offset="1" style={{ stopColor: "var(--text-primary)" }} />
                              </linearGradient>
                            </defs>
                            <path d={v.charts?.gauge?.trackPath} fill="none" style={{ stroke: "color-mix(in srgb, var(--text-primary) 14%, transparent)" }} strokeWidth="22" strokeLinecap="round" />
                            <path d={v.charts?.gauge?.valuePath} fill="none" stroke="url(#tkGaugeFill)" strokeWidth="22" strokeLinecap="round" />
                            <circle cx={v.charts?.gauge?.startX} cy={v.charts?.gauge?.startY} r="7.5" style={{ fill: "var(--surface-default)" }} />
                            <circle cx={v.charts?.gauge?.headX} cy={v.charts?.gauge?.headY} r="7.5" style={{ fill: "var(--surface-default)" }} />
                          </svg>
                          <span style={{ position: "absolute", left: "0", right: "0", top: "40%", display: "flex", flexDirection: "column", alignItems: "center", gap: "4px" }}>
                            <span style={{ font: "300 60px/1 var(--font-core)", letterSpacing: "-.05em" }}>
                              {v.charts?.gauge?.pctLabel}
                            </span>
                            <span style={{ font: "400 14px/1.2 var(--font-core)", letterSpacing: "-.01em" }}>
                              {v.charts?.gauge?.doneOf}
                            </span>
                          </span>
                        </span>
                        <span style={{ width: "100%", display: "flex", justifyContent: "space-between", marginTop: "-6px", padding: "0 4px", font: "400 13px/1 var(--font-core)" }}>
                          <span style={{ whiteSpace: "nowrap" }}>
                            ▾ {v.charts?.gauge?.value} done
                          </span>
                          <span style={{ whiteSpace: "nowrap" }}>
                            ▴ {v.charts?.gauge?.openMine} open
                          </span>
                        </span>
                      </button>
                      <div style={{ display: "flex", flexDirection: "column", gap: "6px" }}>
                        {(v.home?.stats || []).map((st, i0) => (
                          <Fragment key={st != null && typeof st === 'object' && (st.id ?? st.key) != null ? String(st.id ?? st.key) + ':' + i0 : i0}>
                            <button type="button" onClick={st.onOpen} title={st.hint} style={{ minWidth: "0", display: "flex", alignItems: "center", justifyContent: "space-between", gap: "10px", padding: "10px", border: "none", borderRadius: "7px", background: "color-mix(in srgb, var(--surface-default) 40%, transparent)", color: "var(--text-primary)", textAlign: "left", cursor: "pointer" }} className={"tkh4"}>
                              <span style={{ flex: "1 1 auto", minWidth: "0", display: "flex", alignItems: "center", gap: "8px", font: "var(--type-chip)", textTransform: "uppercase", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
                                <DS.Icon name={st.icon} size={13} color="currentColor" />
                                {st.label}
                              </span>
                              <span style={{ flex: "0 0 auto", whiteSpace: "nowrap", font: "400 15px/1 var(--font-core)" }}>
                                {st.value} {st.unit}
                              </span>
                            </button>
                          </Fragment>
                        ))}
                      </div>
                    </div>
                    <div style={{ display: "flex", flexDirection: "column", flex: "2 1 340px", minWidth: "0", maxHeight: "460px", overflow: "hidden", padding: "16px 18px 0", borderRadius: "8px", background: "var(--surface-default)", border: "1px solid var(--border-subtle)" }}>
                      <div style={{ display: "flex", alignItems: "center", gap: "4px", marginBottom: "14px", minHeight: "30px" }}>
                        <span style={{ display: "block", font: "var(--type-section)", textTransform: "uppercase", letterSpacing: "var(--tracking-section)", whiteSpace: "nowrap" }}>
                          Your tasks
                        </span>
                        <div style={{ flex: "1" }} />
                        <div role="tablist" aria-label="Task view" style={{ display: "flex", gap: "2px", padding: "2px", borderRadius: "6px", background: "var(--surface-page)" }}>
                          {(v.due?.views || []).map((v, i0) => (
                            <Fragment key={v != null && typeof v === 'object' && (v.id ?? v.key) != null ? String(v.id ?? v.key) + ':' + i0 : i0}>
                              <button type="button" role="tab" aria-selected={v.on} onClick={v.onClick} title={v.label} style={{ height: "26px", display: "inline-flex", alignItems: "center", gap: "6px", padding: "0 9px", border: "none", borderRadius: "5px", background: v.bg, color: v.fg, cursor: "pointer", font: "var(--type-chip)", textTransform: "uppercase" }}>
                                <DS.Icon name={v.icon} size={13} color="currentColor" />
                                {v.label}
                              </button>
                            </Fragment>
                          ))}
                        </div>
                        <DS.Button variant="subtle" size="sm" iconRight="arrow-right" onClick={v.due?.onMore}>
                          See all
                        </DS.Button>
                      </div>
                      <div style={{ marginBottom: "12px" }}>
                        <DS.SegmentedControl value={v.due?.tab} options={v.due?.tabs} size="sm" onChange={v.due?.onTab} />
                      </div>
                      {v.due?.empty ? (
                        <DS.EmptyState icon="calendar" title={v.due?.emptyTitle} description={v.due?.emptyBody} />
                      ) : null}
                      {v.due?.showFocus ? (
                        <div style={{ display: "flex", flexDirection: "column", gap: "6px", flex: "1", minHeight: "0", paddingBottom: "16px" }}>
                          <div style={{ position: "relative", flex: "0 0 auto", height: "228px" }}>
                            {v.due?.focus?.back2 ? (
                              <div style={{ position: "absolute", left: "28px", right: "28px", top: "0", height: "200px", borderRadius: "10px", background: v.due?.focus?.back2, opacity: ".7" }} />
                            ) : null}
                            {v.due?.focus?.back1 ? (
                              <div style={{ position: "absolute", left: "14px", right: "14px", top: "12px", height: "200px", borderRadius: "10px", background: v.due?.focus?.back1 }} />
                            ) : null}
                            <div data-ctx={v.due?.focus?.ctx} style={{ position: "absolute", left: "0", right: "0", top: "24px", bottom: "0", boxSizing: "border-box", display: "flex", flexDirection: "column", padding: "14px 14px 14px 16px", borderRadius: "10px", background: v.due?.focus?.fill, color: "#1B1A14", boxShadow: "0 10px 24px rgba(27,26,20,.1)" }}>
                              <div style={{ display: "flex", alignItems: "center", gap: "6px" }}>
                                <span style={{ font: "var(--type-chip)", textTransform: "uppercase", background: "rgba(255,255,255,.55)", padding: "5px 8px", borderRadius: "4px" }}>
                                  {v.due?.focus?.chip}
                                </span>
                                <div style={{ flex: "1" }} />
                                <span style={{ font: "var(--type-chip)", textTransform: "uppercase", marginRight: "4px" }}>
                                  {v.due?.focus?.pos}
                                </span>
                                <button type="button" onClick={v.due?.focus?.onPrev} disabled={v.due?.focus?.atStart} aria-label="Previous task" style={{ width: "28px", height: "28px", display: "inline-flex", alignItems: "center", justifyContent: "center", border: "none", borderRadius: "6px", background: "rgba(255,255,255,.55)", color: "#1B1A14", cursor: "pointer", opacity: v.due?.focus?.prevOp }} className={"tkh5"}>
                                  <DS.Icon name="chevron-left" size={15} color="#1B1A14" />
                                </button>
                                <button type="button" onClick={v.due?.focus?.onNext} disabled={v.due?.focus?.atEnd} aria-label="Next task" style={{ width: "28px", height: "28px", display: "inline-flex", alignItems: "center", justifyContent: "center", border: "none", borderRadius: "6px", background: "rgba(255,255,255,.55)", color: "#1B1A14", cursor: "pointer", opacity: v.due?.focus?.nextOp }} className={"tkh6"}>
                                  <DS.Icon name="chevron-right" size={15} color="#1B1A14" />
                                </button>
                              </div>
                              <button type="button" onClick={v.due?.focus?.onOpen} style={{ marginTop: "auto", padding: "0", border: "none", background: "none", textAlign: "left", cursor: "pointer", color: "#1B1A14", font: "300 28px/1.05 var(--font-core)", letterSpacing: "-.04em", textWrap: "balance", display: "-webkit-box", WebkitLineClamp: "2", WebkitBoxOrient: "vertical", overflow: "hidden" }}>
                                {v.due?.focus?.title}
                              </button>
                              <span style={{ marginTop: "6px", font: "400 13px/1.2 var(--font-core)", color: "#3A392D", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
                                {v.due?.focus?.meta}
                              </span>
                              <div style={{ display: "flex", gap: "8px", marginTop: "12px" }}>
                                <button type="button" onClick={v.due?.focus?.onDone} style={{ flex: "1", height: "36px", display: "inline-flex", alignItems: "center", justifyContent: "center", gap: "8px", border: "none", borderRadius: "6px", background: "#1B1A14", color: "#FFFFFF", cursor: "pointer", font: "500 12px/1 var(--font-core)", textTransform: "uppercase" }} className={"tkh7"}>
                                  <DS.Icon name="check" size={14} color="#FFFFFF" />
                                  Mark done
                                </button>
                                <button type="button" onClick={v.due?.focus?.onOpen} style={{ flex: "0 0 auto", height: "36px", padding: "0 14px", border: "none", borderRadius: "6px", background: "rgba(255,255,255,.55)", color: "#1B1A14", cursor: "pointer", font: "500 12px/1 var(--font-core)", textTransform: "uppercase" }} className={"tkh8"}>
                                  Open
                                </button>
                              </div>
                            </div>
                          </div>
                          <div style={{ display: "flex", flexDirection: "column", gap: "6px", marginTop: "4px" }}>
                            {(v.due?.focus?.upNext || []).map((t, i0) => (
                              <Fragment key={t != null && typeof t === 'object' && (t.id ?? t.key) != null ? String(t.id ?? t.key) + ':' + i0 : i0}>
                                <button data-ctx={t.ctx} type="button" onClick={t.onJump} style={{ display: "flex", alignItems: "center", gap: "10px", padding: "9px 10px", border: "none", borderRadius: "6px", background: "var(--surface-page)", color: "var(--text-primary)", cursor: "pointer", textAlign: "left" }} className={"tkh9"}>
                                  <span style={{ flex: "0 0 auto", width: "8px", height: "8px", borderRadius: "50%", background: t.ink }} />
                                  <span style={{ flex: "1", minWidth: "0", font: "400 13px/1.2 var(--font-core)", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
                                    {t.title}
                                  </span>
                                  <span style={{ flex: "0 0 auto", font: "var(--type-chip)", textTransform: "uppercase", color: "var(--text-secondary)" }}>
                                    {t.dueText}
                                  </span>
                                </button>
                              </Fragment>
                            ))}
                          </div>
                        </div>
                      ) : null}
                      {v.due?.showList ? (
                        <div style={{ display: "flex", flexDirection: "column", gap: "6px", flex: "1", minHeight: "0", overflowY: "auto", marginRight: "-20px", paddingRight: "20px", paddingBottom: "20px" }} className={"tkscroll"}>
                          {(v.due?.tickets || []).map((t, i0) => (
                            <Fragment key={t != null && typeof t === 'object' && (t.id ?? t.key) != null ? String(t.id ?? t.key) + ':' + i0 : i0}>
                              <div data-ctx={t.ctx} style={{ flex: "0 0 auto", display: "flex", alignItems: "stretch", borderRadius: "7px", background: "var(--surface-page)", overflow: "hidden" }}>
                                <button type="button" onClick={t.onOpen} style={{ flex: "0 0 58px", display: "flex", flexDirection: "column", alignItems: "center", justifyContent: "center", gap: "3px", padding: "8px 0", border: "none", background: t.fill, color: "#1B1A14", cursor: "pointer" }}>
                                  {t.day ? (
                                    <span style={{ font: "300 24px/1 var(--font-core)", letterSpacing: "-.04em" }}>
                                      {t.day}
                                    </span>
                                  ) : null}
                                  <span style={{ font: "500 9.5px/1 var(--font-core)", textTransform: "uppercase" }}>
                                    {t.mon}
                                  </span>
                                </button>
                                <button type="button" onClick={t.onOpen} style={{ flex: "1", minWidth: "0", display: "flex", flexDirection: "column", justifyContent: "center", gap: "4px", padding: "8px 12px", border: "none", borderLeft: "1px dashed color-mix(in srgb, var(--text-primary) 20%, transparent)", background: "none", color: "var(--text-primary)", cursor: "pointer", textAlign: "left" }}>
                                  <span style={{ maxWidth: "100%", font: "500 13.5px/1.2 var(--font-core)", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
                                    {t.title}
                                  </span>
                                  <span style={{ maxWidth: "100%", font: "var(--type-chip)", textTransform: "uppercase", color: "var(--text-secondary)", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
                                    {t.meta}
                                  </span>
                                </button>
                                <div style={{ flex: "0 0 auto", display: "flex", alignItems: "center", gap: "6px", paddingRight: "10px" }}>
                                  <button type="button" onClick={t.onToggle} aria-label="Mark done" title="Mark done" style={{ width: "26px", height: "26px", display: "inline-flex", alignItems: "center", justifyContent: "center", border: "1px solid color-mix(in srgb, var(--text-primary) 20%, transparent)", borderRadius: "6px", background: "var(--surface-default)", color: "var(--text-primary)", cursor: "pointer" }} className={"tkha"}>
                                    <DS.Icon name="check" size={13} color="currentColor" />
                                  </button>
                                  <span style={{ width: "26px", height: "26px", borderRadius: "50%", background: "var(--surface-muted)", display: "inline-flex", alignItems: "center", justifyContent: "center", font: "500 10px/1 var(--font-core)" }}>
                                    {t.initials}
                                  </span>
                                </div>
                              </div>
                            </Fragment>
                          ))}
                        </div>
                      ) : null}
                    </div>
                    <div style={{ display: "flex", flexDirection: "column", flex: "2 1 400px", minWidth: "0", maxHeight: "460px", overflow: "hidden", padding: "18px 20px 0", borderRadius: "var(--radius-3xl)", background: "var(--surface-default)", border: "1px solid var(--border-subtle)", boxShadow: "var(--shadow-xs)" }}>
                      <div style={{ display: "flex", alignItems: "center", gap: "8px", flexWrap: "wrap", marginBottom: "4px" }}>
                        <span style={{ flex: "1", minWidth: "0" }}>
                          <span style={{ display: "block", font: "var(--type-section)", textTransform: "uppercase", letterSpacing: "var(--tracking-section)" }}>
                            Every board at a glance
                          </span>
                          <span style={{ display: "block", font: "var(--type-meta)", color: "var(--text-tertiary)", marginTop: "3px" }}>
                            {v.bb?.subtitle}
                          </span>
                        </span>
                      </div>
                      {v.bb?.empty ? (
                        <div style={{ font: "var(--type-body-sm)", color: "var(--text-tertiary)", marginTop: "12px" }}>
                          No boards yet. Create one and its tasks show up here.
                        </div>
                      ) : null}
                      <div style={{ display: "flex", flexDirection: "column", gap: "12px", flex: "1", minHeight: "0", marginTop: "12px", paddingBottom: "20px", overflowY: "auto", marginRight: "-20px", paddingRight: "20px" }} className={"tkscroll"}>
                        {(v.bb?.boards || []).map((b, i0) => (
                          <Fragment key={b != null && typeof b === 'object' && (b.id ?? b.key) != null ? String(b.id ?? b.key) + ':' + i0 : i0}>
                            <button data-ctx={b.ctx} type="button" onClick={b.onOpen} style={{ display: "flex", flexDirection: "column", gap: "10px", flex: "0 0 auto", width: "100%", padding: "12px", border: "none", borderRadius: "7px", background: "color-mix(in srgb, var(--surface-page) 50%, var(--surface-default))", cursor: "pointer", textAlign: "left" }} className={"tkhb"}>
                              <span style={{ display: "flex", alignItems: "baseline", justifyContent: "space-between", gap: "12px", width: "100%" }}>
                                <span style={{ flex: "1", minWidth: "0", font: "var(--weight-medium) var(--text-sm)/1.3 var(--font-core)", color: "var(--text-primary)", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
                                  {b.name}
                                </span>
                                <span style={{ flex: "0 0 auto", font: "var(--type-label-sm)", color: "var(--text-tertiary)", whiteSpace: "nowrap" }}>
                                  {b.total} · {b.pctLabel} done
                                </span>
                              </span>
                              <span style={{ display: "flex", gap: "10px", width: "100%" }}>
                                {(b.charts || []).map((c, i1) => (
                                  <Fragment key={c != null && typeof c === 'object' && (c.id ?? c.key) != null ? String(c.id ?? c.key) + ':' + i1 : i1}>
                                    <span style={{ flex: "1 1 0", minWidth: "0" }}>
                                      <span style={{ display: "block", font: "var(--weight-medium) var(--text-sm)/1 var(--font-core)", color: c.numColor, marginBottom: "5px" }}>
                                        {c.value}{" "}
                                        <span style={{ fontWeight: "400", color: "var(--text-secondary)" }}>
                                          {c.label}
                                        </span>
                                      </span>
                                      <svg viewBox="0 0 76 30" preserveAspectRatio="none" style={{ display: "block", width: "100%", height: "30px", overflow: "visible" }}>
                                        <line x1="0" y1="29" x2="76" y2="29" style={{ stroke: "color-mix(in srgb, var(--text-primary) 18%, transparent)" }} vectorEffect="non-scaling-stroke" />
                                        <path d={c.area} style={{ fill: c.color }} opacity="0.22" />
                                        <path d={c.line} fill="none" style={{ stroke: c.color }} strokeWidth="2.4" strokeLinecap="round" strokeLinejoin="round" vectorEffect="non-scaling-stroke" />
                                      </svg>
                                    </span>
                                  </Fragment>
                                ))}
                              </span>
                            </button>
                          </Fragment>
                        ))}
                      </div>
                    </div>
                  </div>
                </div>
                <div style={{ padding: "var(--pad-card-roomy)", borderRadius: "var(--radius-3xl)", background: "var(--surface-default)", border: "1px solid var(--border-subtle)", boxShadow: "var(--shadow-xs)", marginBottom: "20px" }}>
                  <div style={{ display: "flex", alignItems: "center", gap: "8px", flexWrap: "wrap", marginBottom: "18px" }}>
                    <span style={{ flex: "1", minWidth: "0" }}>
                      <span style={{ display: "block", font: "var(--type-section)", textTransform: "uppercase", letterSpacing: "var(--tracking-section)" }}>
                        Team overview
                      </span>
                      <span style={{ display: "block", font: "var(--type-meta)", color: "var(--text-tertiary)", marginTop: "3px" }}>
                        {v.ov?.subtitle}
                      </span>
                    </span>
                    <DS.IconButton icon="arrow-right" label="Open all boards" variant="subtle" size="sm" onClick={v.ov?.onBoards} />
                  </div>
                  <span style={{ display: "flex", alignItems: "baseline", gap: "8px" }}>
                    <span style={{ font: "var(--type-metric)", letterSpacing: "var(--tracking-display)" }}>
                      {v.ov?.comp?.total}
                    </span>
                    <span style={{ font: "var(--type-label)", color: "var(--text-tertiary)" }}>
                      {v.ov?.comp?.totalUnit}
                    </span>
                  </span>
                  <div>
                    <div style={{ display: "flex", alignItems: "flex-end", gap: "14px", flexWrap: "wrap", marginBottom: "14px" }}>
                      <div style={{ flex: "1" }} />
                      <span style={{ display: "flex", alignItems: "baseline", gap: "7px" }} />
                    </div>
                    <div style={{ display: "flex", justifyContent: "space-between", height: "46px" }}>
                      {(v.ov?.comp?.ticks || []).map((tk, i0) => (
                        <Fragment key={tk != null && typeof tk === 'object' && (tk.id ?? tk.key) != null ? String(tk.id ?? tk.key) + ':' + i0 : i0}>
                          <span title={tk.title} style={{ flex: "0 0 1.5px", width: "1.5px", borderRadius: "1px", background: tk.color }} />
                        </Fragment>
                      ))}
                    </div>
                    <div style={{ display: "flex", flexWrap: "wrap", gap: "16px", margin: "12px 0 20px" }}>
                      {(v.ov?.comp?.segments || []).map((sg, i0) => (
                        <Fragment key={sg != null && typeof sg === 'object' && (sg.id ?? sg.key) != null ? String(sg.id ?? sg.key) + ':' + i0 : i0}>
                          <span style={{ display: "inline-flex", alignItems: "baseline", gap: "7px" }}>
                            <span style={{ width: "9px", height: "9px", borderRadius: "3px", background: sg.color, alignSelf: "center" }} />
                            <span style={{ font: "var(--type-label)", color: "var(--text-secondary)" }}>
                              {sg.label}
                            </span>
                            <span style={{ font: "var(--weight-medium) var(--text-sm)/1 var(--font-core)", color: sg.numColor }}>
                              {sg.value}
                            </span>
                            <span style={{ font: "var(--type-label-sm)", color: "var(--text-tertiary)" }}>
                              {sg.pctLabel}
                            </span>
                          </span>
                        </Fragment>
                      ))}
                    </div>
                    <div style={{ display: "grid", gap: "20px 40px", gridTemplateColumns: "repeat(auto-fit, minmax(200px, 1fr))", paddingTop: "16px", borderTop: "1px solid var(--border-subtle)" }}>
                      <div>
                        <div style={{ display: "flex", alignItems: "baseline", gap: "7px", marginBottom: "9px" }}>
                          <span style={{ font: "var(--type-metric-sm)", letterSpacing: "var(--tracking-display)" }}>
                            {v.ov?.comp?.avgValue}
                          </span>
                          <span style={{ font: "var(--type-label-sm)", color: "var(--text-tertiary)" }}>
                            open per board
                          </span>
                        </div>
                        <div style={{ display: "flex", alignItems: "flex-end", gap: "3px", height: "26px" }}>
                          {(v.ov?.comp?.boardSpark || []).map((sp, i0) => (
                            <Fragment key={sp != null && typeof sp === 'object' && (sp.id ?? sp.key) != null ? String(sp.id ?? sp.key) + ':' + i0 : i0}>
                              <span title={sp.title} style={{ flex: "1", minWidth: "0", height: sp.h, borderRadius: "2px", background: sp.color }} />
                            </Fragment>
                          ))}
                        </div>
                        <div style={{ font: "var(--type-meta)", color: "var(--text-tertiary)", marginTop: "7px" }}>
                          {v.ov?.comp?.avgHint}
                        </div>
                      </div>
                      <div>
                        <div style={{ display: "flex", alignItems: "baseline", gap: "7px", marginBottom: "9px" }}>
                          <span style={{ font: "var(--type-metric-sm)", letterSpacing: "var(--tracking-display)" }}>
                            {v.ov?.comp?.mineValue}
                          </span>
                          <span style={{ font: "var(--type-label-sm)", color: "var(--text-tertiary)" }}>
                            assigned to you
                          </span>
                        </div>
                        <div style={{ display: "flex", justifyContent: "space-between", height: "26px" }}>
                          {(v.ov?.comp?.mineTicks || []).map((tk, i0) => (
                            <Fragment key={tk != null && typeof tk === 'object' && (tk.id ?? tk.key) != null ? String(tk.id ?? tk.key) + ':' + i0 : i0}>
                              <span title={tk.title} style={{ flex: "0 0 1.5px", width: "1.5px", borderRadius: "1px", background: tk.color }} />
                            </Fragment>
                          ))}
                        </div>
                        <div style={{ font: "var(--type-meta)", color: "var(--text-tertiary)", marginTop: "7px" }}>
                          {v.ov?.comp?.mineHint}
                        </div>
                      </div>
                      <div>
                        <div style={{ display: "flex", alignItems: "baseline", gap: "7px", marginBottom: "9px" }}>
                          <span style={{ font: "var(--type-metric-sm)", letterSpacing: "var(--tracking-display)", color: v.ov?.comp?.riskColor }}>
                            {v.ov?.comp?.riskValue}
                          </span>
                          <span style={{ font: "var(--type-label-sm)", color: "var(--text-tertiary)" }}>
                            need attention
                          </span>
                        </div>
                        <div style={{ display: "flex", justifyContent: "space-between", height: "26px" }}>
                          {(v.ov?.comp?.riskDots || []).map((rd, i0) => (
                            <Fragment key={rd != null && typeof rd === 'object' && (rd.id ?? rd.key) != null ? String(rd.id ?? rd.key) + ':' + i0 : i0}>
                              <span style={{ flex: "0 0 1.5px", width: "1.5px", borderRadius: "1px", background: rd.color }} />
                            </Fragment>
                          ))}
                        </div>
                        <div style={{ font: "var(--type-meta)", color: "var(--text-tertiary)", marginTop: "7px" }}>
                          {v.ov?.comp?.riskHint}
                        </div>
                      </div>
                    </div>
                  </div>
                </div>
                <div style={{ display: "grid", gap: "16px", gridTemplateColumns: "repeat(auto-fit, minmax(360px, 1fr))", marginBottom: "20px" }}>
                  <section style={{ display: "flex", flexDirection: "column", overflow: "hidden", padding: "18px 20px 0", borderRadius: "var(--radius-3xl)", background: "var(--surface-default)", border: "1px solid var(--border-subtle)", boxShadow: "var(--shadow-xs)" }}>
                    <div style={{ display: "flex", alignItems: "flex-start", gap: "10px", flexWrap: "wrap", marginBottom: "14px" }}>
                      <div style={{ flex: "1", minWidth: "160px" }}>
                        <h2 style={{ font: "var(--type-section)", textTransform: "uppercase", letterSpacing: "var(--tracking-section)", margin: "0" }}>
                          By board
                        </h2>
                        <p style={{ font: "var(--type-meta)", color: "var(--text-tertiary)", margin: "4px 0 0" }}>
                          {v.ov?.avgNote}
                        </p>
                      </div>
                      <DS.IconButton icon="arrow-right" label="Open all boards" variant="subtle" size="sm" onClick={v.ov?.onBoards} />
                    </div>
                    <div style={{ display: "flex", flexDirection: "column", gap: "4px", maxHeight: "340px", overflowY: "auto", marginRight: "-20px", paddingRight: "20px", paddingBottom: "16px" }} className={"tkscroll"}>
                      {(v.ov?.boards || []).map((b, i0) => (
                        <Fragment key={b != null && typeof b === 'object' && (b.id ?? b.key) != null ? String(b.id ?? b.key) + ':' + i0 : i0}>
                          <button data-ctx={b.ctx} type="button" onClick={b.onOpen} title={b.tileTitle} style={{ flex: "0 0 auto", display: "grid", gridTemplateColumns: "minmax(110px, 160px) minmax(0, 1fr)", alignItems: "center", gap: "12px", padding: "7px 8px", margin: "0 -8px", border: "none", borderRadius: "6px", background: "none", color: "var(--text-primary)", cursor: "pointer", textAlign: "left" }} className={"tkhc"}>
                            <span style={{ display: "flex", flexDirection: "column", gap: "3px", minWidth: "0" }}>
                              <span style={{ font: "500 13px/1.2 var(--font-core)", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
                                {b.name}
                              </span>
                              <span style={{ font: "var(--type-chip)", color: "var(--text-secondary)", textTransform: "uppercase" }}>
                                {b.totalLabel} · {b.pctLabel}
                              </span>
                            </span>
                            <span style={{ display: "flex", flexWrap: "wrap", gap: "3px" }}>
                              {(b.dots || []).map((d, i1) => (
                                <Fragment key={d != null && typeof d === 'object' && (d.id ?? d.key) != null ? String(d.id ?? d.key) + ':' + i1 : i1}>
                                  <span style={{ width: "14px", height: "14px", borderRadius: "3px", background: d.c }} />
                                </Fragment>
                              ))}
                            </span>
                          </button>
                        </Fragment>
                      ))}
                    </div>
                    <div style={{ display: "flex", gap: "14px", paddingBottom: "18px", font: "400 11.5px/1 var(--font-core)", color: "var(--text-secondary)" }}>
                      <span style={{ display: "inline-flex", alignItems: "center", gap: "6px" }}>
                        <span style={{ width: "8px", height: "8px", borderRadius: "2px", background: "var(--state-success)" }} />
                        Done
                      </span>
                      <span style={{ display: "inline-flex", alignItems: "center", gap: "6px" }}>
                        <span style={{ width: "8px", height: "8px", borderRadius: "2px", background: "var(--state-info)" }} />
                        Open
                      </span>
                      <span style={{ display: "inline-flex", alignItems: "center", gap: "6px" }}>
                        <span style={{ width: "8px", height: "8px", borderRadius: "2px", background: "var(--state-danger)" }} />
                        Overdue
                      </span>
                      <span style={{ marginLeft: "auto" }}>
                        1 square = 1 task
                      </span>
                    </div>
                  </section>
                  <section style={{ display: "flex", flexDirection: "column", overflow: "hidden", padding: "18px 20px 0", borderRadius: "var(--radius-3xl)", background: "var(--surface-default)", border: "1px solid var(--border-subtle)", boxShadow: "var(--shadow-xs)" }}>
                    <div style={{ display: "flex", alignItems: "flex-start", gap: "10px", flexWrap: "wrap", marginBottom: "14px" }}>
                      <div style={{ flex: "1", minWidth: "160px" }}>
                        <h2 style={{ font: "var(--type-section)", textTransform: "uppercase", letterSpacing: "var(--tracking-section)", margin: "0" }}>
                          By person
                        </h2>
                        <p style={{ font: "var(--type-meta)", color: "var(--text-tertiary)", margin: "4px 0 0" }}>
                          {v.ov?.loadNote}
                        </p>
                      </div>
                    </div>
                    <div style={{ flex: "1", minHeight: "0", display: "flex", flexDirection: "column", width: "100%", paddingBottom: "20px" }}>
                      <div style={{ display: "grid", gridAutoFlow: "column", gridAutoColumns: "minmax(0, 1fr)", alignItems: "stretch", gap: "10px", flex: "1", minHeight: "186px", paddingBottom: "6px", borderBottom: "1px solid var(--border-subtle)" }}>
                        {(v.ov?.people || []).map((p, i0) => (
                          <Fragment key={p != null && typeof p === 'object' && (p.id ?? p.key) != null ? String(p.id ?? p.key) + ':' + i0 : i0}>
                            <div title={`${p.name ?? ''} · ${p.done ?? ''} done · ${p.open ?? ''} open · ${p.overdue ?? ''} overdue`} style={{ minWidth: "0", display: "flex", flexDirection: "column", alignItems: "stretch", gap: "2px" }}>
                              <span style={{ flex: p.fSpace, minHeight: "15px", display: "flex", alignItems: "flex-end", justifyContent: "center", paddingBottom: "4px", font: "400 11px/1 var(--font-core)" }}>
                                {p.total}
                              </span>
                              <span style={{ flex: p.fOver, borderRadius: "4px", background: "var(--state-danger)" }} />
                              <span style={{ flex: p.fOpen, borderRadius: "4px", background: "var(--state-info)" }} />
                              <span style={{ flex: p.fDone, borderRadius: "4px", background: "var(--state-success)" }} />
                            </div>
                          </Fragment>
                        ))}
                      </div>
                      <div style={{ display: "grid", gridAutoFlow: "column", gridAutoColumns: "minmax(0, 1fr)", gap: "10px", marginTop: "8px" }}>
                        {(v.ov?.people || []).map((p, i0) => (
                          <Fragment key={p != null && typeof p === 'object' && (p.id ?? p.key) != null ? String(p.id ?? p.key) + ':' + i0 : i0}>
                            <span style={{ minWidth: "0", display: "flex", flexDirection: "column", alignItems: "center", gap: "4px" }}>
                              <DS.Avatar name={p.name} src={p.src} color={p.color} size="sm" />
                              <span style={{ maxWidth: "100%", font: "400 11px/1 var(--font-core)", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
                                {p.first}
                              </span>
                            </span>
                          </Fragment>
                        ))}
                      </div>
                      <div style={{ display: "flex", gap: "14px", marginTop: "12px", font: "400 11.5px/1 var(--font-core)", color: "var(--text-secondary)" }}>
                        <span style={{ display: "inline-flex", alignItems: "center", gap: "6px" }}>
                          <span style={{ width: "8px", height: "8px", borderRadius: "2px", background: "var(--state-success)" }} />
                          Done
                        </span>
                        <span style={{ display: "inline-flex", alignItems: "center", gap: "6px" }}>
                          <span style={{ width: "8px", height: "8px", borderRadius: "2px", background: "var(--state-info)" }} />
                          Open
                        </span>
                        <span style={{ display: "inline-flex", alignItems: "center", gap: "6px" }}>
                          <span style={{ width: "8px", height: "8px", borderRadius: "2px", background: "var(--state-danger)" }} />
                          Overdue
                        </span>
                      </div>
                    </div>
                  </section>
                </div>
                <div style={{ display: "grid", gap: "16px", gridTemplateColumns: "repeat(auto-fit, minmax(340px, 1fr))" }}>
                  {(v.home?.sections || []).map((sec, i0) => (
                    <Fragment key={sec != null && typeof sec === 'object' && (sec.id ?? sec.key) != null ? String(sec.id ?? sec.key) + ':' + i0 : i0}>
                      <section style={{ display: "flex", flexDirection: "column", overflow: "hidden", padding: "18px 18px 0", borderRadius: "var(--radius-3xl)", background: "var(--surface-default)", border: "1px solid var(--border-subtle)", boxShadow: "var(--shadow-xs)" }}>
                        <div style={{ display: "flex", alignItems: "center", gap: "10px", marginBottom: "12px", minHeight: "30px" }}>
                          <h2 style={{ font: "var(--type-section)", textTransform: "uppercase", letterSpacing: "var(--tracking-section)", margin: "0" }}>
                            {sec.title}
                          </h2>
                          <span style={{ font: "var(--type-label-sm)", color: "var(--text-tertiary)" }}>
                            {sec.count}
                          </span>
                          <div style={{ flex: "1" }} />
                          {sec.hasMore ? (
                            <DS.Button variant="subtle" size="sm" iconRight="arrow-right" onClick={sec.onMore}>
                              {sec.moreLabel}
                            </DS.Button>
                          ) : null}
                        </div>
                        {sec.empty ? (
                          <div style={{ padding: "20px", borderRadius: "var(--radius-2xl)", background: "var(--surface-default)", border: "1px dashed var(--border-default)" }}>
                            <DS.EmptyState icon={sec.emptyIcon} title={sec.emptyTitle} description={sec.emptyBody} />
                          </div>
                        ) : null}
                        <div style={{ display: "flex", flexDirection: "column", gap: "8px", maxHeight: "292px", overflowY: "auto", paddingBottom: "30px" }} className={"tkscroll"}>
                          {(sec.boards || []).map((b, i1) => (
                            <Fragment key={b != null && typeof b === 'object' && (b.id ?? b.key) != null ? String(b.id ?? b.key) + ':' + i1 : i1}>
                              <button data-ctx={b.ctx} type="button" onClick={b.onOpen} style={{ position: "relative", overflow: "hidden", display: "flex", alignItems: "center", justifyContent: "space-between", gap: "12px", flex: "0 0 auto", padding: "14px", border: "none", borderRadius: "7px", background: "var(--surface-page)", color: "var(--text-primary)", cursor: "pointer", textAlign: "left" }} className={"tkhd"}>
                                <span style={{ position: "absolute", left: "0", top: "0", bottom: "0", width: b.pct, background: b.fill ? `light-dark(${b.fill}, color-mix(in srgb, ${b.fill} 28%, var(--surface-page)))` : undefined }} />
                                <span style={{ position: "relative", minWidth: "0", display: "flex", flexDirection: "column", gap: "4px" }}>
                                  <span style={{ font: "500 14px/1.2 var(--font-core)", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
                                    {b.name}
                                  </span>
                                  <span style={{ font: "400 10.5px/1.2 var(--font-core)", textTransform: "uppercase", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
                                    {b.meta}
                                  </span>
                                </span>
                                <span style={{ position: "relative", flex: "0 0 auto", font: "300 30px/1 var(--font-core)", letterSpacing: "-.04em" }}>
                                  {b.pct}
                                </span>
                              </button>
                            </Fragment>
                          ))}
                          {(sec.tasks || []).map((t, i1) => (
                            <Fragment key={t != null && typeof t === 'object' && (t.id ?? t.key) != null ? String(t.id ?? t.key) + ':' + i1 : i1}>
                              <DS.TaskListRow title={t.title} done={t.done} priority={t.priority} due={t.due} dueStatus={t.dueStatus} assignee={t.assignee} onToggle={t.onToggle} onClick={t.onOpen} {...v.rowProps} />
                            </Fragment>
                          ))}
                          {(sec.activity || []).map((a, i1) => (
                            <Fragment key={a != null && typeof a === 'object' && (a.id ?? a.key) != null ? String(a.id ?? a.key) + ':' + i1 : i1}>
                              <div data-ctx={a.ctx} style={{ display: "flex", gap: "12px", alignItems: "stretch", flex: "0 0 auto" }}>
                                <span style={{ flex: "0 0 28px", display: "flex", flexDirection: "column", alignItems: "center", gap: "4px" }}>
                                  <span style={{ flex: "0 0 28px", width: "28px", borderRadius: "7px", background: a.iconBg, display: "inline-flex", alignItems: "center", justifyContent: "center" }}>
                                    <DS.Icon name={a.icon} size={14} color="#1B1A14" />
                                  </span>
                                  <span style={{ flex: "1", width: "2px", minHeight: "8px", background: "var(--surface-muted)", borderRadius: "1px" }} />
                                </span>
                                <span style={{ flex: "1", minWidth: "0", display: "flex", flexDirection: "column", gap: "4px", padding: "3px 0 10px" }}>
                                  <span style={{ font: "400 13px/1.4 var(--font-core)", color: "var(--text-secondary)", textWrap: "pretty" }}>
                                    <strong style={{ fontWeight: "500", color: "var(--text-primary)" }}>
                                      {a.first}
                                    </strong>
                                    {" "}{a.text}{" "}
                                    <button type="button" onClick={a.onOpen} style={{ border: "none", background: "none", padding: "0", color: "var(--text-primary)", font: "500 13px/1.4 var(--font-core)", cursor: "pointer", textAlign: "left" }}>
                                      {a.target}
                                    </button>
                                  </span>
                                  <span style={{ font: "400 10.5px/1.2 var(--font-core)", textTransform: "uppercase", color: "var(--text-tertiary)" }}>
                                    {a.board} · {a.when}
                                  </span>
                                </span>
                              </div>
                            </Fragment>
                          ))}
                        </div>
                      </section>
                    </Fragment>
                  ))}
                </div>
              </div>
  );
}
