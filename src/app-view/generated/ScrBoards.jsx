/* Generated from Taskeni Main App.dc.html by scripts/convert-dc.mjs, and maintained by hand since. */
import { Fragment } from 'react';
import { DS } from '@/ds';

export default function ScrBoards({ v }) {
  return (
    <div style={{ flex: "1", minHeight: "0", overflowY: "auto", paddingTop: "92px", paddingLeft: "var(--pad-page-x)", paddingRight: "var(--pad-page-x)" }} className={"tkscroll tkpage"}>
                <div style={{ display: "flex", alignItems: "flex-end", gap: "14px", flexWrap: "wrap", marginBottom: "20px" }}>
                  <h1 style={{ flex: "1", minWidth: "200px", font: "var(--type-title-lg)", letterSpacing: "var(--tracking-display)", margin: "0" }}>
                    All boards
                  </h1>
                  <DS.SegmentedControl value={v.ui?.boardsFilter} options={v.dir?.filters} onChange={v.dir?.onFilter} />
                  <DS.Button variant="secondary" iconLeft="upload" onClick={() => v.ctrl?.importTrello()}>
                    Import from Trello
                  </DS.Button>
                  <DS.Button variant="primary" iconLeft="plus" onClick={v.dir?.onNew}>
                    New board
                  </DS.Button>
                </div>
                {v.dir?.empty ? (
                  <div style={{ padding: "44px 20px", borderRadius: "var(--radius-3xl)", background: "var(--surface-default)", border: "1px dashed var(--border-default)" }}>
                    <DS.EmptyState icon="columns-3" title={v.dir?.emptyTitle} description={v.dir?.emptyBody} size="lg" action={v.dir?.emptyAction} />
                  </div>
                ) : null}
                <div style={{ display: "grid", gap: "14px", gridTemplateColumns: "repeat(auto-fill, minmax(280px, 1fr))" }}>
                  {(v.dir?.boards || []).map((b, i0) => (
                    <Fragment key={b != null && typeof b === 'object' && (b.id ?? b.key) != null ? String(b.id ?? b.key) + ':' + i0 : i0}>
                      <div data-ctx={b.ctx} style={{ position: "relative", padding: "18px", borderRadius: "var(--radius-2xl)", background: "var(--surface-default)", border: "1px solid var(--border-subtle)", boxShadow: "var(--shadow-xs)", transition: "var(--transition-surface)" }} className={"tkhe"}>
                        <div style={{ display: "flex", alignItems: "center", gap: "8px", marginBottom: "12px" }}>
                          <span style={{ display: "inline-flex", alignItems: "center", justifyContent: "center", flex: "0 0 auto", width: "32px", height: "32px", borderRadius: "5px", background: "var(--surface-muted)", color: "var(--text-primary)" }}>
                            <DS.Icon name={b.icon} size={16} />
                          </span>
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
                          <div style={{ flex: "1" }} />
                          <DS.DropdownMenu onSelect={v.menuSelect} align="right" width="210px" items={b.menu} trigger={b.menuTrigger} />
                        </div>
                        <button type="button" onClick={b.onOpen} style={{ display: "block", width: "100%", textAlign: "left", border: "none", background: "none", padding: "0", cursor: "pointer" }}>
                          <span style={{ display: "block", font: "var(--weight-medium) var(--text-md)/1.35 var(--font-core)", color: "var(--text-primary)", marginBottom: "6px" }}>
                            {b.name}
                          </span>
                          <span style={{ display: "block", font: "var(--type-body-sm)", color: "var(--text-secondary)", textWrap: "pretty", minHeight: "40px" }}>
                            {b.description}
                          </span>
                        </button>
                        <div style={{ display: "flex", alignItems: "center", gap: "10px", marginTop: "14px", paddingTop: "12px", borderTop: "1px solid var(--border-subtle)" }}>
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
