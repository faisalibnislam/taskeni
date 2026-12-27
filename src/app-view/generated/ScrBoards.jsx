/* Generated from Taskeni Main App.dc.html by scripts/convert-dc.mjs, and maintained by hand since. */
import { Fragment } from 'react';
import { DS } from '@/ds';

export default function ScrBoards({ v }) {
  return (
    <div style={{ flex: "0 0 auto", paddingTop: "92px", paddingLeft: "var(--pad-page-x)", paddingRight: "var(--pad-page-x)" }} className={"tkpage"}>
                <div style={{ display: "flex", alignItems: "center", gap: "8px", flexWrap: "wrap", minHeight: "36px", marginBottom: "20px" }}>
                  <h1 style={{ flex: "1", minWidth: "200px", font: "var(--type-title-lg)", letterSpacing: "var(--tracking-display)", margin: "0" }}>
                    All boards
                  </h1>
                  <DS.SegmentedControl value={v.ui?.boardsFilter} options={v.dir?.filters} onChange={v.dir?.onFilter} />
                  <DS.Button variant="secondary" size="bar" iconLeft="upload" onClick={() => v.ctrl?.importTrello()}>
                    Import from Trello
                  </DS.Button>
                  <DS.Button variant="primary" size="bar" iconLeft="plus" onClick={v.dir?.onNew}>
                    New board
                  </DS.Button>
                </div>
                {v.dir?.empty ? (
                  <div style={{ padding: "44px 20px", borderRadius: "var(--radius-3xl)", background: "var(--surface-default)", border: "1px dashed var(--border-default)" }}>
                    <DS.EmptyState icon="columns-3" title={v.dir?.emptyTitle} description={v.dir?.emptyBody} size="lg" action={v.dir?.emptyAction} />
                  </div>
                ) : null}
                <div style={{ display: "grid", gap: "16px", gridTemplateColumns: "repeat(auto-fill, minmax(280px, 1fr))" }}>
                  {(v.dir?.boards || []).map((b, i0) => (
                    <Fragment key={b != null && typeof b === 'object' && (b.id ?? b.key) != null ? String(b.id ?? b.key) + ':' + i0 : i0}>
                      <div data-ctx={b.ctx} style={{ position: "relative", padding: "20px", borderRadius: "var(--radius-3xl)", background: "var(--surface-default)", border: "1px solid var(--border-subtle)", boxShadow: "var(--shadow-xs)", display: "flex", flexDirection: "column" }} className={"tkhe tk-linkcard"}>
                        <div className="tk-linkcard-tools" style={{ display: "flex", alignItems: "center", gap: "8px", margin: "0 -8px 12px 0", pointerEvents: "none" }}>
                          <DS.BoardIcon board={b.look} size="lg" />
                          {b.isPrivate ? (
                            <DS.Tag tone="gray" size="sm" icon="lock">
                              Private
                            </DS.Tag>
                          ) : null}
                          {b.archived ? (
                            <DS.Tag tone="amber" size="sm">
                              Archived
                            </DS.Tag>
                          ) : null}
                          {b.category ? (
                            <DS.Tag tone="gray" size="sm" icon="folder">
                              {b.category}
                            </DS.Tag>
                          ) : null}
                          <div style={{ flex: "1" }} />
                            <span style={{ display: "inline-flex", alignItems: "center", gap: "4px", pointerEvents: "auto" }}>
                            {b.archived ? null : (
                            <button type="button" onClick={b.onStar} aria-pressed={!!b.starred} aria-label={b.starLabel} title={b.starLabel} className="tk-star-btn" style={{ display: "inline-flex", alignItems: "center", justifyContent: "center", width: "var(--control-height-sm)", height: "var(--control-height-sm)", padding: "0", border: "none", borderRadius: "var(--radius-md)", background: "none", cursor: "pointer", color: b.starred ? "var(--text-warning)" : "var(--text-tertiary)", transition: "var(--transition-control)" }}>
                              <DS.Icon name="star" size={16} strokeWidth={1.75} fill={b.starred ? "currentColor" : "none"} />
                            </button>
                          )}
                            <DS.DropdownMenu onSelect={v.menuSelect} align="right" width="210px" items={b.menu} trigger={b.menuTrigger} />
                            </span>
                        </div>
                        <button type="button" className="tk-linkcard-main" onClick={b.onOpen} style={{ display: "block", flex: "1 1 auto", width: "100%", textAlign: "left", border: "none", background: "none", padding: "0", cursor: "pointer" }}>
                          <span style={{ display: "block", font: "var(--weight-medium) var(--text-md)/1.35 var(--font-core)", color: "var(--text-primary)", marginBottom: "8px" }}>
                            {b.name}
                          </span>
                          <span style={{ display: "block", font: "var(--type-body-sm)", color: "var(--text-secondary)", textWrap: "pretty", minHeight: "40px" }}>
                            {b.description}
                          </span>
                        </button>
                        <DS.ProgressBar ariaLabel={"Tasks done in " + b.name} value={b.doneN} max={b.totalN || 1} size="sm" tone="success" style={{ marginTop: "16px" }} />
                        <div style={{ display: "flex", alignItems: "center", gap: "12px", minHeight: "24px", marginTop: "12px" }}>
                          <span style={{ font: "var(--type-meta)", color: "var(--text-tertiary)" }}>
                            {b.meta}
                          </span>
                          <div style={{ flex: "1" }} />
                          <DS.AvatarGroup members={b.members} size="sm" max={4} />
                        </div>
                      </div>
                    </Fragment>
                  ))}
                </div>
              </div>
  );
}
