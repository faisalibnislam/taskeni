/* Generated from Taskeni Main App.dc.html by scripts/convert-dc.mjs, and maintained by hand since. */
import { Fragment } from 'react';
import { DS } from '@/ds';
import { ServerSearch, SmartResults } from '../features';

export default function ScrSearch({ v }) {
  return (
    <div style={{ paddingTop: "92px", paddingLeft: "var(--pad-page-x)", paddingRight: "var(--pad-page-x)" }} className={"tkpage"}>
                <h1 style={{ font: "var(--type-title-lg)", letterSpacing: "var(--tracking-display)", margin: "0 0 20px" }}>
                  Search
                </h1>
                <DS.SearchField value={v.searchQ} size="lg" autoFocus style={{ maxWidth: "640px" }} placeholder="Search boards and tasks you can access" onChange={v.app?.onSearch} onClear={v.app?.onSearchClear} />
                <p style={{ font: "var(--type-meta)", color: "var(--text-tertiary)", margin: "12px 0 24px" }}>
                  Results only include boards you can open. Private boards you are not a member of never appear.
                </p>
                {v.find?.empty ? (
                  <DS.EmptyState icon="search" title={v.find?.emptyTitle} description={v.find?.emptyBody} size="lg" />
                ) : null}
                <div style={{ display: "flex", flexDirection: "column", gap: "24px" }}>
                  {(v.find?.groups || []).map((g, i0) => (
                    <Fragment key={g != null && typeof g === 'object' && (g.id ?? g.key) != null ? String(g.id ?? g.key) + ':' + i0 : i0}>
                      <section>
                        <div style={{ display: "flex", alignItems: "center", gap: "12px", marginBottom: "12px" }}>
                          <h2 style={{ font: "var(--type-label)", color: "var(--text-secondary)", margin: "0" }}>
                            {g.title}
                          </h2>
                          <span style={{ font: "var(--type-label-sm)", color: "var(--text-tertiary)" }}>
                            {g.count}
                          </span>
                        </div>
                        <div style={{ display: "flex", flexDirection: "column", gap: "8px" }}>
                          {(g.items || []).map((r, i1) => (
                            <Fragment key={r != null && typeof r === 'object' && (r.id ?? r.key) != null ? String(r.id ?? r.key) + ':' + i1 : i1}>
                              <button data-ctx={r.ctx} type="button" onClick={r.onOpen} style={{ display: "flex", alignItems: "center", gap: "12px", padding: "12px 16px", borderRadius: "var(--radius-2xl)", background: "var(--surface-default)", border: "1px solid var(--border-subtle)", boxShadow: "var(--shadow-xs)", textAlign: "left", cursor: "pointer", transition: "var(--transition-surface)" }} className={"tkhk"}>
                                {r.board ? <DS.BoardIcon board={r.board} size="md" /> : <DS.Icon name={r.icon} size={16} color="var(--text-tertiary)" />}
                                <span style={{ flex: "1", minWidth: "0" }}>
                                  <span style={{ display: "block", font: "var(--weight-medium) var(--text-sm)/1.35 var(--font-core)" }}>
                                    {r.title}
                                  </span>
                                  <span style={{ display: "block", font: "var(--type-meta)", color: "var(--text-tertiary)", marginTop: "3px" }}>
                                    {r.context}
                                  </span>
                                </span>
                                <DS.Icon name="arrow-right" size={15} color="var(--sage-400)" />
                              </button>
                            </Fragment>
                          ))}
                        </div>
                      </section>
                    </Fragment>
                  ))}
                </div>
                <ServerSearch v={v} />
                <SmartResults v={v} />
              </div>
  );
}
