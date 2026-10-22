/* Generated from Taskeni Main App.dc.html by scripts/convert-dc.mjs, and maintained by hand since. */
import { Fragment } from 'react';
import { DS } from '@/ds';
import { SettingsExtras } from '../features';

export default function ScrSettings({ v }) {
  return (
    <div style={{ paddingTop: "92px", paddingLeft: "var(--pad-page-x)", paddingRight: "var(--pad-page-x)" }} className={"tkpage"}>
                <h1 style={{ font: "var(--type-title-lg)", letterSpacing: "var(--tracking-display)", margin: "0" }}>
                  Settings
                </h1>
                <p style={{ font: "var(--type-body-sm)", color: "var(--text-secondary)", margin: "8px 0 0" }}>
                  {v.set?.subtitle}
                </p>
                <DS.Tabs value={v.set?.tab} items={v.set?.tabs} onChange={v.set?.onTab} {...v.set?.tabProps} />
                {v.set?.isAccount ? (
                  <div style={{ display: "flex", flexDirection: "column", gap: "16px" }}>
                    <section style={{ padding: "22px", borderRadius: "var(--radius-3xl)", background: "var(--surface-default)", border: "1px solid var(--border-subtle)", boxShadow: "var(--shadow-xs)" }}>
                      <h2 style={{ font: "var(--type-section)", textTransform: "uppercase", letterSpacing: "var(--tracking-section)", margin: "0" }}>
                        Profile
                      </h2>
                      <p style={{ font: "var(--type-body-sm)", color: "var(--text-secondary)", margin: "6px 0 18px" }}>
                        How you appear to your teammates on cards, comments, and mentions.
                      </p>
                      <div style={{ display: "flex", alignItems: "center", gap: "14px", flexWrap: "wrap", marginBottom: "18px" }}>
                        <DS.Avatar name={v.set?.meName} src={v.set?.meAvatar} color={v.set?.meColor} size="xl" />
                        <div style={{ minWidth: "0", flex: "1 1 160px" }}>
                          <div style={{ font: "var(--weight-medium) var(--text-md)/1.3 var(--font-core)" }}>
                            {v.set?.meName}
                          </div>
                          <div style={{ font: "var(--type-meta)", color: "var(--text-tertiary)", marginTop: "3px" }}>
                            {v.set?.roleLine}
                          </div>
                        </div>
                        <div style={{ display: "flex", gap: "8px", flexWrap: "wrap" }}>
                          <DS.Button variant="secondary" size="sm" iconLeft="upload" onClick={v.set?.onAvatar}>
                            {v.set?.avatarLabel}
                          </DS.Button>
                          {v.set?.hasAvatar ? (
                            <DS.Button variant="subtle" size="sm" onClick={v.set?.onAvatarRemove}>
                              Remove
                            </DS.Button>
                          ) : null}
                        </div>
                      </div>
                      <div style={{ display: "grid", gap: "14px", gridTemplateColumns: "repeat(auto-fit, minmax(220px, 1fr))" }}>
                        <DS.Input label="Full name" value={v.set?.nameValue} onChange={v.set?.onName} />
                        <DS.Input label="Job title" value={v.set?.titleValue} placeholder="Design lead" onChange={v.set?.onTitle} />
                        <DS.Input label="Email" value={v.set?.emailValue} type="email" onChange={v.set?.onEmail} hint="Used for sign-in, mentions, and invitations." />
                        <DS.Select label="Personal time zone" value={v.set?.tzValue} options={v.tzOptions} onChange={v.set?.onTz} />
                      </div>
                      <div style={{ display: "flex", alignItems: "center", gap: "12px", flexWrap: "wrap", marginTop: "18px", paddingTop: "16px", borderTop: "1px solid var(--border-subtle)" }}>
                        <DS.Button variant="primary" disabled={v.set?.accountClean} onClick={v.set?.onSaveAccount}>
                          Save profile
                        </DS.Button>
                        {v.set?.accountDirty ? (
                          <DS.Button variant="subtle" onClick={v.set?.onResetAccount}>
                            Discard changes
                          </DS.Button>
                        ) : null}
                        <div style={{ flex: "1" }} />
                        <span style={{ font: "var(--type-meta)", color: "var(--text-tertiary)" }}>
                          {v.set?.accountState}
                        </span>
                      </div>
                    </section>
                    <section style={{ padding: "22px", borderRadius: "var(--radius-3xl)", background: "var(--surface-default)", border: "1px solid var(--border-subtle)", boxShadow: "var(--shadow-xs)" }}>
                      <h2 style={{ font: "var(--type-section)", textTransform: "uppercase", letterSpacing: "var(--tracking-section)", margin: "0" }}>
                        Password
                      </h2>
                      <p style={{ font: "var(--type-body-sm)", color: "var(--text-secondary)", margin: "6px 0 16px", textWrap: "pretty" }}>
                        Use 8 or more characters. Changing it keeps you signed in on this device.
                      </p>
                      <DS.Button variant="secondary" size="sm" onClick={v.set?.onPassword}>
                        Change password
                      </DS.Button>
                    </section>
                    <section style={{ padding: "22px", borderRadius: "var(--radius-3xl)", background: "var(--surface-default)", border: "1px solid var(--border-subtle)", boxShadow: "var(--shadow-xs)" }}>
                      <div style={{ display: "flex", alignItems: "center", gap: "10px", flexWrap: "wrap" }}>
                        <h2 style={{ font: "var(--type-section)", textTransform: "uppercase", letterSpacing: "var(--tracking-section)", margin: "0" }}>
                          Two-step verification
                        </h2>
                        <DS.Tag tone={v.set?.tfaTone} size="sm">
                          {v.set?.tfaStatus}
                        </DS.Tag>
                      </div>
                      <p style={{ font: "var(--type-body-sm)", color: "var(--text-secondary)", margin: "6px 0 16px", textWrap: "pretty" }}>
                        {v.set?.tfaText}
                      </p>
                      <DS.Button variant={v.set?.tfaVariant} size="sm" iconLeft="lock" onClick={v.set?.onTfa}>
                        {v.set?.tfaAction}
                      </DS.Button>
                      {v.set?.tfaOnNow ? (
                        <DS.Button variant="subtle" size="sm" onClick={v.set?.onBackupCodes} style={{ marginLeft: "8px" }}>
                          New backup codes
                        </DS.Button>
                      ) : null}
                    </section>
                    <section style={{ padding: "22px", borderRadius: "var(--radius-3xl)", background: "var(--surface-default)", border: "1px solid var(--border-subtle)", boxShadow: "var(--shadow-xs)" }}>
                      <h2 style={{ font: "var(--type-section)", textTransform: "uppercase", letterSpacing: "var(--tracking-section)", margin: "0" }}>
                        Sessions
                      </h2>
                      <p style={{ font: "var(--type-body-sm)", color: "var(--text-secondary)", margin: "6px 0 16px", textWrap: "pretty" }}>
                        {v.set?.sessionText}
                      </p>
                      <DS.Button variant="secondary" size="sm" iconLeft="arrow-right" onClick={v.set?.onSignOutAll}>
                        Sign out everywhere
                      </DS.Button>
                    </section>
                    <section style={{ padding: "22px", borderRadius: "var(--radius-3xl)", background: "var(--surface-default)", border: "1px solid var(--border-subtle)", boxShadow: "var(--shadow-xs)" }}>
                      <h2 style={{ font: "var(--type-section)", textTransform: "uppercase", letterSpacing: "var(--tracking-section)", margin: "0" }}>
                        Your personal data
                      </h2>
                      <p style={{ font: "var(--type-body-sm)", color: "var(--text-secondary)", margin: "6px 0 16px", textWrap: "pretty" }}>
                        Download your profile, the tasks assigned to you, and the comments you wrote as a JSON file.
                      </p>
                      <DS.Button variant="secondary" size="sm" iconLeft="download" onClick={v.set?.onMyData}>
                        Download my data
                      </DS.Button>
                    </section>
                    <section style={{ padding: "22px", borderRadius: "var(--radius-3xl)", background: "var(--surface-danger-subtle)", border: "1px solid var(--border-subtle)" }}>
                      <h2 style={{ font: "var(--type-section)", textTransform: "uppercase", letterSpacing: "var(--tracking-section)", margin: "0", color: "var(--text-danger)" }}>
                        Delete your account
                      </h2>
                      <p style={{ font: "var(--type-body-sm)", color: "var(--text-secondary)", margin: "6px 0 16px", textWrap: "pretty" }}>
                        Removes your sign-in and takes you off every workspace and board. Your comments stay, credited to a deleted user. Workspaces where you are the only member are deleted too.
                      </p>
                      <DS.Button variant="destructive-subtle" size="sm" iconLeft="trash" onClick={v.set?.onDeleteAccount}>
                        Delete account
                      </DS.Button>
                    </section>
                    <section style={{ padding: "22px", borderRadius: "var(--radius-3xl)", background: "var(--surface-default)", border: "1px solid var(--border-subtle)", boxShadow: "var(--shadow-xs)" }}>
                      <h2 style={{ font: "var(--type-section)", textTransform: "uppercase", letterSpacing: "var(--tracking-section)", margin: "0" }}>
                        Working preferences
                      </h2>
                      <p style={{ font: "var(--type-body-sm)", color: "var(--text-secondary)", margin: "6px 0 18px" }}>
                        These apply to you only.
                      </p>
                      <div style={{ display: "grid", gap: "14px", gridTemplateColumns: "repeat(auto-fit, minmax(220px, 1fr))", marginBottom: "4px" }}>
                        <DS.Select label="Open Taskeni on" value={v.set?.startValue} options={v.set?.startOptions} onChange={v.set?.onStart} />
                        <DS.Select label="Task list density" value={v.set?.densityValue} options={v.set?.densityOptions} onChange={v.set?.onDensity} />
                      </div>
                      <div style={{ paddingTop: "8px" }}>
                        <DS.Switch checked={v.set?.railValue} label="Start with the sidebar collapsed" description="Keeps the rail narrow until you expand it." onChange={v.set?.onRail} />
                      </div>
                    </section>
                  </div>
                ) : null}
                {v.set?.isWorkspace ? (
                  <div style={{ display: "flex", flexDirection: "column", gap: "16px" }}>
                    {v.set?.wsReadOnly ? (
                      <DS.PermissionMessage title="You can view these settings but not change them" description={v.set?.wsReadOnlyNote} layout="card" />
                    ) : null}
                    <section style={{ padding: "22px", borderRadius: "var(--radius-3xl)", background: "var(--surface-default)", border: "1px solid var(--border-subtle)", boxShadow: "var(--shadow-xs)" }}>
                      <h2 style={{ font: "var(--type-section)", textTransform: "uppercase", letterSpacing: "var(--tracking-section)", margin: "0" }}>
                        Workspace
                      </h2>
                      <p style={{ font: "var(--type-body-sm)", color: "var(--text-secondary)", margin: "6px 0 18px" }}>
                        The picture, name, and the time zone dates are read in.
                      </p>
                      <div style={{ display: "flex", alignItems: "center", gap: "14px", flexWrap: "wrap", marginBottom: "18px" }}>
                        {" "}{v.set?.wsTile}{" "}
                        <div style={{ flex: "1", minWidth: "160px" }}>
                          <div style={{ font: "var(--weight-medium) var(--text-md)/1.3 var(--font-core)" }}>
                            {v.set?.wsNameValue}
                          </div>
                          <div style={{ font: "var(--type-meta)", color: "var(--text-tertiary)", marginTop: "3px" }}>
                            {v.set?.wsPicNote}
                          </div>
                        </div>
                        {v.set?.wsCanEditPic ? (
                          <div style={{ display: "flex", gap: "8px", flexWrap: "wrap" }}>
                            <DS.Button variant="secondary" size="sm" iconLeft="upload" onClick={v.set?.onWsAvatar}>
                              {v.set?.wsAvatarLabel}
                            </DS.Button>
                            {v.set?.wsHasAvatar ? (
                              <DS.Button variant="subtle" size="sm" onClick={v.set?.onWsAvatarRemove}>
                                Remove
                              </DS.Button>
                            ) : null}
                          </div>
                        ) : null}
                      </div>
                      <div style={{ display: "grid", gap: "14px", gridTemplateColumns: "repeat(auto-fit, minmax(220px, 1fr))" }}>
                        <DS.Input label="Workspace name" value={v.set?.wsNameValue} disabled={v.set?.wsReadOnly} onChange={v.set?.onWsName} />
                        <DS.Select label="Workspace time zone" value={v.set?.wsTzValue} options={v.tzOptions} disabled={v.set?.wsReadOnly} onChange={v.set?.onWsTz} />
                        <DS.Select label="Default board visibility" value={v.set?.wsVisValue} options={v.set?.visOptions} disabled={v.set?.wsReadOnly} onChange={v.set?.onWsVis} />
                      </div>
                      <div style={{ display: "flex", alignItems: "center", gap: "12px", flexWrap: "wrap", marginTop: "18px", paddingTop: "16px", borderTop: "1px solid var(--border-subtle)" }}>
                        <DS.Button variant="primary" disabled={v.set?.wsClean} onClick={v.set?.onSaveWs}>
                          Save workspace
                        </DS.Button>
                        {v.set?.wsDirty ? (
                          <DS.Button variant="subtle" onClick={v.set?.onResetWs}>
                            Discard changes
                          </DS.Button>
                        ) : null}
                      </div>
                    </section>
                    <section style={{ padding: "22px", borderRadius: "var(--radius-3xl)", background: "var(--surface-default)", border: "1px solid var(--border-subtle)", boxShadow: "var(--shadow-xs)" }}>
                      <div style={{ display: "flex", alignItems: "flex-start", gap: "12px", flexWrap: "wrap" }}>
                        <div style={{ flex: "1", minWidth: "200px" }}>
                          <h2 style={{ font: "var(--type-section)", textTransform: "uppercase", letterSpacing: "var(--tracking-section)", margin: "0" }}>
                            Team
                          </h2>
                          <p style={{ font: "var(--type-body-sm)", color: "var(--text-secondary)", margin: "6px 0 0" }}>
                            Roles and invitations are managed on the members page.
                          </p>
                        </div>
                        <DS.Button variant="secondary" size="sm" iconRight="arrow-right" onClick={v.set?.onOpenMembers}>
                          Members
                        </DS.Button>
                      </div>
                      <div style={{ display: "grid", gap: "10px", gridTemplateColumns: "repeat(auto-fit, minmax(140px, 1fr))", marginTop: "18px" }}>
                        {(v.set?.wsStats || []).map((st, i0) => (
                          <Fragment key={st != null && typeof st === 'object' && (st.id ?? st.key) != null ? String(st.id ?? st.key) + ':' + i0 : i0}>
                            <div style={{ padding: "12px 14px", borderRadius: "6px", background: "var(--surface-subtle)", border: "1px solid var(--border-subtle)" }}>
                              <div style={{ display: "flex", alignItems: "baseline", gap: "6px" }}>
                                <span style={{ font: "var(--type-metric-sm)", letterSpacing: "var(--tracking-display)" }}>
                                  {st.value}
                                </span>
                                <span style={{ font: "var(--type-label-sm)", color: "var(--text-tertiary)" }}>
                                  {st.unit}
                                </span>
                              </div>
                              <div style={{ font: "var(--type-label-sm)", color: "var(--text-secondary)", marginTop: "4px" }}>
                                {st.label}
                              </div>
                            </div>
                          </Fragment>
                        ))}
                      </div>
                    </section>
                    <section style={{ padding: "22px", borderRadius: "var(--radius-3xl)", background: "var(--surface-default)", border: "1px solid var(--border-subtle)", boxShadow: "var(--shadow-xs)" }}>
                      <h2 style={{ font: "var(--type-section)", textTransform: "uppercase", letterSpacing: "var(--tracking-section)", margin: "0" }}>
                        Ownership
                      </h2>
                      <p style={{ font: "var(--type-body-sm)", color: "var(--text-secondary)", margin: "6px 0 16px" }}>
                        Current owner: {v.set?.ownerName}. Transferring makes someone else the owner and leaves you an admin.
                      </p>
                      <div style={{ display: "flex", gap: "10px", flexWrap: "wrap", alignItems: "flex-end" }}>
                        <div style={{ width: "240px" }}>
                          <DS.Select label="Transfer to" value={v.set?.transferTo} options={v.set?.transferOptions} size="sm" onChange={v.set?.onTransferTo} />
                        </div>
                        <DS.Button variant="secondary" size="sm" disabled={v.set?.transferDisabled} onClick={v.set?.onTransfer}>
                          Transfer ownership
                        </DS.Button>
                      </div>
                    </section>
                    <section style={{ display: "flex", alignItems: "center", gap: "14px", flexWrap: "wrap", padding: "22px", borderRadius: "var(--radius-3xl)", background: "var(--surface-default)", border: "1px solid var(--border-subtle)", boxShadow: "var(--shadow-xs)" }}>
                      <div style={{ flex: "1", minWidth: "200px" }}>
                        <h2 style={{ font: "var(--type-section)", textTransform: "uppercase", letterSpacing: "var(--tracking-section)", margin: "0" }}>
                          Start another workspace
                        </h2>
                        <p style={{ font: "var(--type-body-sm)", color: "var(--text-secondary)", margin: "6px 0 0", textWrap: "pretty" }}>
                          A separate set of boards, members, and invitations. You become its owner.
                        </p>
                      </div>
                      <DS.Button variant="primary" iconLeft="plus" onClick={v.set?.onNewWs}>
                        New workspace
                      </DS.Button>
                    </section>
                    {v.set?.canLeaveWs ? (
                      <section style={{ padding: "22px", borderRadius: "var(--radius-3xl)", background: "var(--surface-default)", border: "1px solid var(--border-subtle)", boxShadow: "var(--shadow-xs)" }}>
                        <h2 style={{ font: "var(--type-section)", textTransform: "uppercase", letterSpacing: "var(--tracking-section)", margin: "0" }}>
                          Leave this workspace
                        </h2>
                        <p style={{ font: "var(--type-body-sm)", color: "var(--text-secondary)", margin: "6px 0 16px", textWrap: "pretty" }}>
                          You lose access to every board in {v.set?.wsNameValue}. An owner or admin can invite you back.
                        </p>
                        <DS.Button variant="destructive-subtle" size="sm" onClick={v.set?.onLeaveWs}>
                          Leave workspace
                        </DS.Button>
                      </section>
                    ) : null}
                    <section style={{ padding: "22px", borderRadius: "var(--radius-3xl)", background: "var(--surface-danger-subtle)", border: "1px solid var(--border-subtle)" }}>
                      <h2 style={{ font: "var(--type-section)", textTransform: "uppercase", letterSpacing: "var(--tracking-section)", margin: "0" }}>
                        Delete this workspace
                      </h2>
                      <p style={{ font: "var(--type-body-sm)", color: "var(--text-secondary)", margin: "6px 0 16px", textWrap: "pretty" }}>
                        Every board, list, task, comment, and uploaded file in {v.set?.wsNameValue} is removed. This cannot be undone.
                      </p>
                      <DS.Button variant="destructive-subtle" iconLeft="trash" disabled={v.set?.deleteDisabled} onClick={v.set?.onDeleteWs}>
                        Delete workspace
                      </DS.Button>
                      <p style={{ font: "var(--type-meta)", color: "var(--text-tertiary)", margin: "14px 0 0", textWrap: "pretty" }}>
                        {v.set?.permNote}
                      </p>
                    </section>
                  </div>
                ) : null}
                {v.set?.isWorkspaces ? (
                  <div style={{ display: "flex", flexDirection: "column", gap: "16px" }}>
                    <section style={{ padding: "22px", borderRadius: "var(--radius-3xl)", background: "var(--surface-default)", border: "1px solid var(--border-subtle)", boxShadow: "var(--shadow-xs)" }}>
                      <div style={{ display: "flex", alignItems: "flex-start", gap: "12px", flexWrap: "wrap", marginBottom: "18px" }}>
                        <div style={{ flex: "1", minWidth: "200px" }}>
                          <h2 style={{ font: "var(--type-section)", textTransform: "uppercase", letterSpacing: "var(--tracking-section)", margin: "0" }}>
                            Your workspaces
                          </h2>
                          <p style={{ font: "var(--type-body-sm)", color: "var(--text-secondary)", margin: "6px 0 0" }}>
                            {v.set?.wsCountLabel} · open one to change its settings or leave it
                          </p>
                        </div>
                      </div>
                      <div style={{ display: "flex", flexDirection: "column", gap: "10px" }}>
                        {(v.set?.myWorkspaces || []).map((w, i0) => (
                          <Fragment key={w != null && typeof w === 'object' && (w.id ?? w.key) != null ? String(w.id ?? w.key) + ':' + i0 : i0}>
                            <div data-ctx={'workspace:' + w.id} style={{ display: "flex", alignItems: "center", gap: "12px", flexWrap: "wrap", padding: "14px", borderRadius: "6px", background: w.bg, border: `1px solid ${w.border ?? ''}` }}>
                              <span style={{ display: "inline-flex", alignItems: "center", justifyContent: "center", width: "32px", height: "32px", flex: "0 0 auto", borderRadius: "5px", background: "var(--accent-primary)", color: "var(--tk-on-accent)", font: "var(--weight-medium) 15px/1 var(--font-display)" }}>
                                {w.initial}
                              </span>
                              <span style={{ flex: "1", minWidth: "140px" }}>
                                <span style={{ display: "block", font: "var(--weight-medium) var(--text-sm)/1.3 var(--font-core)" }}>
                                  {w.name}
                                </span>
                                <span style={{ display: "block", font: "var(--type-meta)", color: "var(--text-tertiary)", marginTop: "2px" }}>
                                  {w.meta}
                                </span>
                              </span>
                              <DS.Tag tone={w.roleTone} size="sm">
                                {w.roleLabel}
                              </DS.Tag>
                              <div style={{ display: "flex", gap: "8px" }}>
                                {w.isCurrent ? (
                                  <span style={{ font: "var(--type-label-sm)", color: "var(--text-tertiary)", alignSelf: "center" }}>
                                    Current
                                  </span>
                                ) : null}
                                {w.canOpen ? (
                                  <DS.Button variant="secondary" size="sm" iconRight="arrow-right" onClick={w.onOpen}>
                                    Open
                                  </DS.Button>
                                ) : null}
                              </div>
                            </div>
                          </Fragment>
                        ))}
                      </div>
                    </section>
                  </div>
                ) : null}
                {v.set?.isNotifications ? (
                  <section style={{ padding: "22px", borderRadius: "var(--radius-3xl)", background: "var(--surface-default)", border: "1px solid var(--border-subtle)", boxShadow: "var(--shadow-xs)" }}>
                    <h2 style={{ font: "var(--type-section)", textTransform: "uppercase", letterSpacing: "var(--tracking-section)", margin: "0" }}>
                      What you get told about
                    </h2>
                    <p style={{ font: "var(--type-body-sm)", color: "var(--text-secondary)", margin: "6px 0 12px" }}>
                      Turning one off hides that kind from your notification list.
                    </p>
                    <div style={{ display: "flex", flexDirection: "column" }}>
                      {(v.set?.prefs || []).map((p, i0) => (
                        <Fragment key={p != null && typeof p === 'object' && (p.id ?? p.key) != null ? String(p.id ?? p.key) + ':' + i0 : i0}>
                          <div style={{ padding: "12px 0", borderTop: "1px solid var(--border-subtle)" }}>
                            <DS.Switch checked={p.on} label={p.label} description={p.description} onChange={p.onChange} />
                          </div>
                        </Fragment>
                      ))}
                    </div>
                    <div style={{ display: "flex", alignItems: "center", gap: "12px", flexWrap: "wrap", marginTop: "16px", paddingTop: "16px", borderTop: "1px solid var(--border-subtle)" }}>
                      <DS.Button variant="secondary" size="sm" iconLeft="check" disabled={v.set?.noUnread} onClick={v.set?.onMarkAll}>
                        Mark all as read
                      </DS.Button>
                      <span style={{ font: "var(--type-meta)", color: "var(--text-tertiary)" }}>
                        {v.set?.unreadLabel}
                      </span>
                      <div style={{ flex: "1" }} />
                      <DS.Button variant="subtle" size="sm" iconRight="arrow-right" onClick={v.set?.onOpenInbox}>
                        Open notifications
                      </DS.Button>
                    </div>
                    <p style={{ font: "var(--type-meta)", color: "var(--text-tertiary)", margin: "14px 0 0", textWrap: "pretty" }}>
                      Mentions, assignments, and due dates you turn off here won’t appear in your inbox.
                    </p>
                  </section>
                ) : null}
                {v.set?.isData ? (
                  <div style={{ display: "flex", flexDirection: "column", gap: "16px" }}>
                    <section style={{ padding: "22px", borderRadius: "var(--radius-3xl)", background: "var(--surface-default)", border: "1px solid var(--border-subtle)", boxShadow: "var(--shadow-xs)" }}>
                      <h2 style={{ font: "var(--type-section)", textTransform: "uppercase", letterSpacing: "var(--tracking-section)", margin: "0" }}>
                        Your data
                      </h2>
                      <p style={{ font: "var(--type-body-sm)", color: "var(--text-secondary)", margin: "6px 0 18px", textWrap: "pretty" }}>
                        What this workspace holds right now. Export a copy any time, or import boards from a Taskeni export.
                      </p>
                      <div style={{ display: "grid", gap: "10px", gridTemplateColumns: "repeat(auto-fit, minmax(140px, 1fr))" }}>
                        {(v.set?.dataStats || []).map((st, i0) => (
                          <Fragment key={st != null && typeof st === 'object' && (st.id ?? st.key) != null ? String(st.id ?? st.key) + ':' + i0 : i0}>
                            <div style={{ padding: "12px 14px", borderRadius: "6px", background: "var(--surface-subtle)", border: "1px solid var(--border-subtle)" }}>
                              <div style={{ display: "flex", alignItems: "baseline", gap: "6px" }}>
                                <span style={{ font: "var(--type-metric-sm)", letterSpacing: "var(--tracking-display)" }}>
                                  {st.value}
                                </span>
                                <span style={{ font: "var(--type-label-sm)", color: "var(--text-tertiary)" }}>
                                  {st.unit}
                                </span>
                              </div>
                              <div style={{ font: "var(--type-label-sm)", color: "var(--text-secondary)", marginTop: "4px" }}>
                                {st.label}
                              </div>
                            </div>
                          </Fragment>
                        ))}
                      </div>
                      <div style={{ display: "flex", gap: "10px", flexWrap: "wrap", marginTop: "18px", paddingTop: "16px", borderTop: "1px solid var(--border-subtle)" }}>
                        <DS.Button variant="secondary" size="sm" iconLeft="download" onClick={v.set?.onExport}>
                          Export workspace as JSON
                        </DS.Button>
                        <DS.Button variant="secondary" size="sm" iconLeft="upload" onClick={v.set?.onImport}>
                          Import JSON
                        </DS.Button>
                        <span style={{ font: "var(--type-meta)", color: "var(--text-tertiary)", alignSelf: "center" }}>
                          Attachments aren’t included in exports.
                        </span>
                      </div>
                                        </section>
                  </div>
                ) : null}
                <SettingsExtras v={v} />
                <p style={{ font: "var(--type-meta)", color: "var(--text-tertiary)", margin: "28px 0 8px", textAlign: "center" }}>
                  Taskeni {process.env.NEXT_PUBLIC_TASKENI_VERSION}
                </p>
              </div>
  );
}
