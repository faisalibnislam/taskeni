/* Generated from Taskeni Main App.dc.html by scripts/convert-dc.mjs. Edit the generator or regenerate rather than hand-editing structure. */
/* eslint-disable */
import { Fragment } from 'react';
import { DS } from '@/ds';

export default function ScrActivity({ v }) {
  return (
    <div style={{ padding: "92px var(--pad-page-x) 60px", maxWidth: "880px" }} className={"tkpage"}>
                <div style={{ display: "flex", alignItems: "flex-end", gap: "12px", flexWrap: "wrap", marginBottom: "20px" }}>
                  <div style={{ flex: "1", minWidth: "200px" }}>
                    <h1 style={{ font: "var(--type-title-lg)", letterSpacing: "var(--tracking-display)", margin: "0" }}>
                      Team activity
                    </h1>
                    <p style={{ font: "var(--type-body-sm)", color: "var(--text-secondary)", margin: "6px 0 0" }}>
                      {v.act?.subtitle}
                    </p>
                  </div>
                  <div style={{ width: "180px" }}>
                    <DS.Select value={v.act?.person} options={v.act?.people} size="sm" onChange={v.act?.onPerson} />
                  </div>
                  <div style={{ width: "200px" }}>
                    <DS.Select value={v.act?.board} options={v.act?.boards} size="sm" onChange={v.act?.onBoard} />
                  </div>
                </div>
                {v.act?.empty ? (
                  <div style={{ padding: "40px 20px", borderRadius: "var(--radius-3xl)", background: "var(--surface-default)", border: "1px dashed var(--border-default)" }}>
                    <DS.EmptyState icon="inbox" title="No activity here" description="Comments, moves, and edits show up here as your team works." size="lg" />
                  </div>
                ) : null}
                <div style={{ display: "flex", flexDirection: "column", gap: "22px" }}>
                  {(v.act?.days || []).map((d, i0) => (
                    <Fragment key={d != null && typeof d === 'object' && (d.id ?? d.key) != null ? String(d.id ?? d.key) + ':' + i0 : i0}>
                      <section>
                        <div style={{ display: "flex", alignItems: "center", gap: "8px", marginBottom: "10px" }}>
                          <h2 style={{ font: "var(--type-label)", color: "var(--text-secondary)", margin: "0" }}>
                            {d.label}
                          </h2>
                          <span style={{ font: "var(--type-label-sm)", color: "var(--text-tertiary)" }}>
                            {d.count}
                          </span>
                        </div>
                        <div style={{ display: "flex", flexDirection: "column", gap: "8px" }}>
                          {(d.items || []).map((a, i1) => (
                            <Fragment key={a != null && typeof a === 'object' && (a.id ?? a.key) != null ? String(a.id ?? a.key) + ':' + i1 : i1}>
                              <div style={{ display: "flex", alignItems: "flex-start", gap: "10px", padding: "10px 14px", border: "1px solid var(--border-subtle)", borderRadius: "var(--radius-2xl)", background: "var(--surface-default)" }}>
                                <DS.Avatar name={a.name} src={a.src} color={a.color} size="sm" />
                                <span style={{ flex: "1", minWidth: "0", font: "var(--type-body-sm)", color: "var(--text-secondary)", textWrap: "pretty" }}>
                                  <strong style={{ font: "var(--weight-medium) var(--text-sm)/1.5 var(--font-core)", color: "var(--text-primary)" }}>
                                    {a.name}
                                  </strong>
                                  {" "}{a.text}{" "}
                                  <button type="button" onClick={a.onOpen} style={{ border: "none", background: "none", padding: "0", color: "var(--text-link)", font: "var(--type-body-sm)", cursor: "pointer", textAlign: "left" }}>
                                    {a.target}
                                  </button>
                                  <span style={{ display: "block", font: "var(--type-meta)", color: "var(--text-tertiary)", marginTop: "2px" }}>
                                    {a.context}
                                  </span>
                                </span>
                                <span style={{ font: "var(--type-meta)", color: "var(--text-tertiary)", whiteSpace: "nowrap" }}>
                                  {a.when}
                                </span>
                              </div>
                            </Fragment>
                          ))}
                        </div>
                      </section>
                    </Fragment>
                  ))}
                </div>
                {v.act?.hasMore ? (
                  <div style={{ display: "flex", justifyContent: "center", marginTop: "18px" }}>
                    <DS.Button variant="secondary" size="sm" onClick={v.act?.onMore}>
                      Show more
                    </DS.Button>
                  </div>
                ) : null}
              </div>
  );
}
