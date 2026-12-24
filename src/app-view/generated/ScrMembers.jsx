/* Generated from Taskeni Main App.dc.html by scripts/convert-dc.mjs, and maintained by hand since. */
import { Fragment } from 'react';
import { DS } from '@/ds';
import { Workload } from '../features';

export default function ScrMembers({ v }) {
  return (
    <div style={{ paddingTop: "92px", paddingLeft: "var(--pad-page-x)", paddingRight: "var(--pad-page-x)" }} className={"tkpage"}>
                <div style={{ display: "flex", alignItems: "flex-start", gap: "16px", flexWrap: "wrap", marginBottom: "20px" }}>
                  <div style={{ flex: "1", minWidth: "220px" }}>
                    <h1 style={{ font: "var(--type-title-lg)", letterSpacing: "var(--tracking-display)", margin: "0" }}>
                      Members
                    </h1>
                    <p style={{ font: "var(--type-body-sm)", color: "var(--text-secondary)", margin: "8px 0 0" }}>
                      {v.team?.subtitle}
                    </p>
                  </div>
                  <DS.Button variant="primary" size="bar" iconLeft="user-plus" onClick={v.team?.onInvite}>
                    Invite people
                  </DS.Button>
                </div>
                <div className="tk-rows" style={{ background: "var(--surface-default)", border: "1px solid var(--border-subtle)", borderRadius: "var(--radius-2xl)", boxShadow: "var(--shadow-xs)", overflow: "hidden", marginBottom: "28px" }}>
                  {(v.team?.members || []).map((m, i0) => (
                    <Fragment key={m != null && typeof m === 'object' && (m.id ?? m.key) != null ? String(m.id ?? m.key) + ':' + i0 : i0}>
                      <div data-ctx={m.ctx} className="tk-hoverrow" style={{ display: "flex", alignItems: "center", gap: "12px", minHeight: "56px", boxSizing: "border-box", padding: "8px 12px 8px 16px", borderBottom: "1px solid var(--border-subtle)" }}>
                        <DS.Avatar name={m.name} src={m.src} color={m.color} size="md" />
                        <span style={{ flex: "1", minWidth: "0" }}>
                          <span style={{ display: "block", font: "var(--weight-medium) var(--text-sm)/1.3 var(--font-core)", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
                            {m.name}
                          </span>
                          <span style={{ display: "block", font: "var(--type-meta)", color: "var(--text-tertiary)", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
                            {m.email}
                          </span>
                        </span>
                        <span className="tk-hide-sm" style={{ flex: "0 0 120px", minWidth: "0", font: "var(--type-meta)", color: "var(--text-tertiary)", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
                          {m.title}
                        </span>
                        {m.canEditRole ? (
                          <div className="tk-shrink-sm" style={{ flex: "0 0 140px" }}>
                            <DS.Select value={m.role} options={v.team?.roleOptions} size="sm" onChange={m.onRole} />
                          </div>
                        ) : null}
                        {m.fixedRole ? (
                          <span className="tk-shrink-sm" style={{ display: "flex", flex: "0 0 140px", paddingLeft: "13px", boxSizing: "border-box" }}>
                            <DS.Tag tone={m.roleTone} size="sm">
                              {m.roleLabel}
                            </DS.Tag>
                          </span>
                        ) : null}
                        <DS.DropdownMenu onSelect={v.menuSelect} align="right" width="220px" items={m.menu} trigger={m.menuTrigger} />
                      </div>
                    </Fragment>
                  ))}
                </div>
                <h2 style={{ font: "var(--type-section)", textTransform: "uppercase", letterSpacing: "var(--tracking-section)", margin: "0 0 12px" }}>
                  Invitations
                </h2>
                {v.team?.noInvites ? (
                  <div style={{ padding: "20px", borderRadius: "var(--radius-3xl)", border: "1px dashed var(--border-default)", font: "var(--type-body-sm)", color: "var(--text-tertiary)" }}>
                    No invitations yet. Invite people by email and they show here until they join.
                  </div>
                ) : null}
                <div className="tk-rows" style={{ background: "var(--surface-default)", border: "1px solid var(--border-subtle)", borderRadius: "var(--radius-2xl)", boxShadow: "var(--shadow-xs)", overflow: "hidden" }}>
                  {(v.team?.invites || []).map((i, i0) => (
                    <Fragment key={i != null && typeof i === 'object' && (i.id ?? i.key) != null ? String(i.id ?? i.key) + ':' + i0 : i0}>
                      <div data-ctx={i.ctx} className="tk-wrap-sm" style={{ display: "flex", alignItems: "center", gap: "12px", padding: "12px 16px", borderBottom: "1px solid var(--border-subtle)" }}>
                        <DS.Icon name="user" size={16} color="var(--text-tertiary)" />
                        <span style={{ flex: "1 1 160px", minWidth: "0", font: "var(--type-body-sm)", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
                          {i.email}
                        </span>
                        <span style={{ flex: "0 0 80px", font: "var(--type-meta)", color: "var(--text-tertiary)" }}>
                          {i.role}
                        </span>
                        <span style={{ display: "flex", flex: "0 0 104px" }}>
                          <DS.Tag tone={i.tone} size="sm" dot={true}>
                            {i.status}
                          </DS.Tag>
                        </span>
                        <span className="tk-hide-sm" style={{ flex: "0 0 170px", font: "var(--type-meta)", color: "var(--text-tertiary)" }}>
                          {i.expiry}
                        </span>
                        <div className="tk-full-sm" style={{ display: "flex", flex: "0 0 150px", justifyContent: "flex-end", gap: "8px" }}>
                          {i.canResend ? (
                            <DS.Button variant="subtle" size="sm" onClick={i.onResend}>
                              Resend
                            </DS.Button>
                          ) : null}
                          {i.canRevoke ? (
                            <DS.Button variant="subtle" size="sm" onClick={i.onRevoke}>
                              Revoke
                            </DS.Button>
                          ) : null}
                          {i.canAccept ? (
                            <DS.Button variant="secondary" size="sm" iconLeft="link" onClick={i.onAccept}>
                              Copy invite link
                            </DS.Button>
                          ) : null}
                        </div>
                      </div>
                    </Fragment>
                  ))}
                </div>
                <Workload v={v} />
              </div>
  );
}
