/* Generated from Taskeni Main App.dc.html by scripts/convert-dc.mjs, and maintained by hand since. */
import { Fragment } from 'react';
import { DS } from '@/ds';
import { CatchUpButton, MyHome, HomeInbox } from '../features';

export default function ScrHome({ v }) {
  return (
    <div style={{ flex: "0 0 auto", paddingTop: "92px", paddingLeft: "var(--pad-page-x)", paddingRight: "var(--pad-page-x)" }} className={"tkpage"}>
                <div style={{ display: "flex", flexDirection: "column", gap: "16px", marginBottom: "16px" }}>
                  {/* The top row is always 460px tall: Your tasks and Inbox keep that height whatever they
                      show (longer content scrolls inside them), so switching views never moves the page. */}
                  <div style={{ display: "flex", flexWrap: "wrap", gap: "16px", alignItems: "stretch" }}>
                    <div style={{ flex: "1 1 270px", minWidth: "0", display: "flex", flexDirection: "column", gap: "8px", padding: "12px 12px 12px", borderRadius: "8px", background: "var(--tk-hero)", border: "1px solid var(--tk-hero)" }}>
                      <div style={{ display: "flex", alignItems: "center", gap: "8px", minHeight: "28px", paddingLeft: "2px" }}>
                        <span style={{ flex: "1", font: "var(--type-section)", textTransform: "uppercase", letterSpacing: "var(--tracking-section)" }}>
                          At a glance
                        </span>
                        <CatchUpButton v={v} />
                      </div>
                      <button type="button" onClick={v.charts?.gauge?.onOpen} style={{ position: "relative", display: "flex", flexDirection: "column", alignItems: "center", padding: "12px 12px 12px", border: "none", borderRadius: "7px", background: "transparent", color: "var(--text-primary)", cursor: "pointer", textAlign: "center" }}>
                        <span style={{ font: "var(--type-chip)", textTransform: "uppercase", background: "color-mix(in srgb, var(--surface-default) 40%, transparent)", borderRadius: "4px", padding: "4px 8px" }}>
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
                        <span style={{ width: "100%", display: "flex", justifyContent: "space-between", marginTop: "-8px", padding: "0 4px", font: "400 13px/1 var(--font-core)" }}>
                          <span style={{ whiteSpace: "nowrap" }}>
                            ▾ {v.charts?.gauge?.value} done
                          </span>
                          <span style={{ whiteSpace: "nowrap" }}>
                            ▴ {v.charts?.gauge?.openMine} open
                          </span>
                        </span>
                      </button>
                      <div style={{ display: "flex", flexDirection: "column", gap: "8px", marginTop: "auto" }}>
                        {(v.home?.stats || []).map((st, i0) => (
                          <Fragment key={st != null && typeof st === 'object' && (st.id ?? st.key) != null ? String(st.id ?? st.key) + ':' + i0 : i0}>
                            <button type="button" onClick={st.onOpen} title={st.hint} style={{ minWidth: "0", display: "flex", alignItems: "center", justifyContent: "space-between", gap: "12px", padding: "12px", border: "none", borderRadius: "7px", background: "color-mix(in srgb, var(--surface-default) 40%, transparent)", color: "var(--text-primary)", textAlign: "left", cursor: "pointer" }} className={"tkh4"}>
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
                    <div style={{ display: "flex", flexDirection: "column", flex: "2 1 340px", minWidth: "0", height: "460px", overflow: "hidden", padding: "16px 20px 0", borderRadius: "8px", background: "var(--surface-default)", border: "1px solid var(--border-subtle)" }}>
                      <div style={{ display: "flex", alignItems: "center", gap: "4px", marginBottom: "16px", minHeight: "30px" }}>
                        <span style={{ display: "block", font: "var(--type-section)", textTransform: "uppercase", letterSpacing: "var(--tracking-section)", whiteSpace: "nowrap" }}>
                          Your tasks
                        </span>
                        <div style={{ flex: "1" }} />
                        <div role="tablist" aria-label="Task view" style={{ display: "flex", gap: "2px", padding: "2px", borderRadius: "6px", background: "var(--surface-page)" }}>
                          {(v.due?.views || []).map((v, i0) => (
                            <Fragment key={v != null && typeof v === 'object' && (v.id ?? v.key) != null ? String(v.id ?? v.key) + ':' + i0 : i0}>
                              <button type="button" role="tab" aria-selected={v.on} onClick={v.onClick} title={v.label} style={{ height: "26px", display: "inline-flex", alignItems: "center", gap: "8px", padding: "0 8px", border: "none", borderRadius: "5px", background: v.bg, color: v.fg, cursor: "pointer", font: "var(--type-chip)", textTransform: "uppercase" }}>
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
                        <DS.SegmentedControl value={v.due?.tab} options={v.due?.tabs} size="sm" fullWidth onChange={v.due?.onTab} />
                      </div>
                      {v.due?.empty ? (
                        <DS.EmptyState icon="calendar" title={v.due?.emptyTitle} description={v.due?.emptyBody} />
                      ) : null}
                      {v.due?.showFocus ? (
                        <div style={{ display: "flex", flexDirection: "column", gap: "8px", flex: "1", minHeight: "0", paddingBottom: "16px" }}>
                          {/* Breathing room above the stack and below the front card. */}
                          <div style={{ position: "relative", flex: "0 0 auto", height: "228px", perspective: "900px", marginTop: "8px", marginBottom: "12px" }}>
                            {v.due?.focus?.back2 ? (
                              <div style={{ position: "absolute", left: "28px", right: "28px", top: "0", height: "200px", borderRadius: "10px", background: v.due?.focus?.back2, opacity: ".7" }} />
                            ) : null}
                            {v.due?.focus?.back1 ? (
                              <div style={{ position: "absolute", left: "14px", right: "14px", top: "12px", height: "200px", borderRadius: "10px", background: v.due?.focus?.back1 }} />
                            ) : null}
                            <div data-ctx={v.due?.focus?.ctx} className={v.due?.focus?.anim} style={{ position: "absolute", left: "0", right: "0", top: "24px", bottom: "0", boxSizing: "border-box", display: "flex", flexDirection: "column", padding: "16px 16px 16px 16px", borderRadius: "10px", background: v.due?.focus?.fill, color: "#1B1A14", boxShadow: "0 10px 24px rgba(27,26,20,.1)" }}>
                              <div style={{ display: "flex", alignItems: "center", gap: "8px" }}>
                                <span style={{ font: "var(--type-chip)", textTransform: "uppercase", background: "rgba(255,255,255,.55)", padding: "4px 8px", borderRadius: "4px" }}>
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
                              <span style={{ marginTop: "8px", font: "400 13px/1.2 var(--font-core)", color: "#3A392D", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
                                {v.due?.focus?.meta}
                              </span>
                              <div style={{ display: "flex", gap: "8px", marginTop: "12px" }}>
                                <button type="button" onClick={v.due?.focus?.onDone} style={{ flex: "1", height: "36px", display: "inline-flex", alignItems: "center", justifyContent: "center", gap: "8px", border: "none", borderRadius: "6px", background: "#1B1A14", color: "#FFFFFF", cursor: "pointer", font: "500 12px/1 var(--font-core)", textTransform: "uppercase" }} className={"tkh7"}>
                                  <DS.Icon name="check" size={14} color="#FFFFFF" />
                                  Mark done
                                </button>
                                <button type="button" onClick={v.due?.focus?.onOpen} style={{ flex: "0 0 auto", height: "36px", padding: "0 16px", border: "none", borderRadius: "6px", background: "rgba(255,255,255,.55)", color: "#1B1A14", cursor: "pointer", font: "500 12px/1 var(--font-core)", textTransform: "uppercase" }} className={"tkh8"}>
                                  Open
                                </button>
                              </div>
                            </div>
                          </div>
                          {/* The next tasks sit at the bottom of the card (the card's height is fixed). */}
                          <div style={{ display: "flex", flexDirection: "column", gap: "8px", marginTop: "auto", paddingTop: "4px" }}>
                            {(v.due?.focus?.upNext || []).map((t, i0) => (
                              <Fragment key={t != null && typeof t === 'object' && (t.id ?? t.key) != null ? String(t.id ?? t.key) + ':' + i0 : i0}>
                                <button data-ctx={t.ctx} type="button" onClick={t.onJump} style={{ display: "flex", alignItems: "center", gap: "12px", padding: "8px 12px", border: "none", borderRadius: "6px", background: "var(--tk-row)", color: "var(--text-primary)", cursor: "pointer", textAlign: "left" }} className={"tkh9"}>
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
                        <div data-cut-lines="top" style={{ display: "flex", flexDirection: "column", gap: "8px", flex: "1", minHeight: "0", overflowY: "auto", margin: "0 -20px 0 -20px", padding: "0 20px 20px 20px" }} className={"tkscroll"}>
                          {(v.due?.tickets || []).map((t, i0) => (
                            <Fragment key={t != null && typeof t === 'object' && (t.id ?? t.key) != null ? String(t.id ?? t.key) + ':' + i0 : i0}>
                              <div data-ctx={t.ctx} style={{ flex: "0 0 auto", display: "flex", alignItems: "stretch", borderRadius: "7px", background: "var(--tk-row)", overflow: "hidden" }}>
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
                                <div style={{ flex: "0 0 auto", display: "flex", alignItems: "center", gap: "8px", paddingRight: "12px" }}>
                                  <button type="button" onClick={t.onToggle} aria-label="Mark done" title="Mark done" style={{ width: "26px", height: "26px", display: "inline-flex", alignItems: "center", justifyContent: "center", border: "1px solid color-mix(in srgb, var(--text-primary) 20%, transparent)", borderRadius: "6px", background: "var(--surface-default)", color: "var(--text-primary)", cursor: "pointer" }} className={"tkha"}>
                                    <DS.Icon name="check" size={13} color="currentColor" />
                                  </button>
                                  {t.assignee ? (
                                    <DS.Avatar name={t.assignee.name} src={t.assignee.src} color={t.assignee.color} size="sm" style={{ width: "26px", height: "26px" }} />
                                  ) : (
                                    <span title="No one assigned" style={{ width: "26px", height: "26px", borderRadius: "50%", background: "var(--surface-muted)", display: "inline-flex", alignItems: "center", justifyContent: "center", font: "500 10px/1 var(--font-core)" }}>
                                      {t.initials}
                                    </span>
                                  )}
                                </div>
                              </div>
                            </Fragment>
                          ))}
                        </div>
                      ) : null}
                    </div>
                    <HomeInbox v={v} />
                  </div>
                </div>
                <MyHome v={v} />
              </div>
  );
}
