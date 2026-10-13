/* Generated from Taskeni Main App.dc.html by scripts/convert-dc.mjs. Edit the generator or regenerate rather than hand-editing structure. */
/* eslint-disable */
import { Fragment } from 'react';
import { DS } from '@/ds';

export default function ScrInbox({ v }) {
  return (
    <div style={{ padding: "92px var(--pad-page-x) 60px", maxWidth: "820px" }} className={"tkpage"}>
                <div style={{ display: "flex", alignItems: "flex-end", gap: "14px", flexWrap: "wrap", marginBottom: "20px" }}>
                  <h1 style={{ flex: "1", minWidth: "200px", font: "var(--type-title-lg)", letterSpacing: "var(--tracking-display)", margin: "0" }}>
                    Notifications
                  </h1>
                  <DS.Button variant="secondary" size="sm" iconLeft="check" disabled={v.inbox?.noUnread} onClick={v.inbox?.onMarkAll}>
                    Mark all read
                  </DS.Button>
                </div>
                {v.inbox?.empty ? (
                  <div style={{ padding: "40px 20px", borderRadius: "var(--radius-3xl)", background: "var(--surface-default)", border: "1px dashed var(--border-default)" }}>
                    <DS.EmptyState icon="inbox" title="Nothing new" description="Assignments, mentions, comments on tasks you follow, and deadlines land here." size="lg" />
                  </div>
                ) : null}
                <div style={{ display: "flex", flexDirection: "column", gap: "8px" }}>
                  {(v.inbox?.items || []).map((n, i0) => (
                    <Fragment key={n != null && typeof n === 'object' && (n.id ?? n.key) != null ? String(n.id ?? n.key) + ':' + i0 : i0}>
                      <button type="button" onClick={n.onOpen} style={{ display: "flex", alignItems: "flex-start", gap: "12px", padding: "14px", borderRadius: "var(--radius-2xl)", background: n.bg, border: "1px solid var(--border-subtle)", boxShadow: "var(--shadow-xs)", textAlign: "left", cursor: "pointer", transition: "var(--transition-surface)" }} className={"tkhj"}>
                        <DS.Icon name={n.icon} size={17} color={n.iconColor} />
                        <span style={{ flex: "1", minWidth: "0" }}>
                          <span style={{ display: "block", font: "var(--type-body-sm)", color: "var(--text-primary)", textWrap: "pretty" }}>
                            {n.text}
                          </span>
                          <span style={{ display: "block", font: "var(--type-meta)", color: "var(--text-tertiary)", marginTop: "4px" }}>
                            {n.context}
                          </span>
                        </span>
                        {n.unread ? (
                          <span style={{ width: "8px", height: "8px", borderRadius: "50%", background: "var(--accent-primary)", flex: "0 0 auto", marginTop: "5px" }} />
                        ) : null}
                        <span style={{ font: "var(--type-meta)", color: "var(--text-tertiary)", whiteSpace: "nowrap" }}>
                          {n.when}
                        </span>
                      </button>
                    </Fragment>
                  ))}
                </div>
              </div>
  );
}
