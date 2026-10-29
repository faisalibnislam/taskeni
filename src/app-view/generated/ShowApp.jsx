/* Generated from Taskeni Main App.dc.html by scripts/convert-dc.mjs, and maintained by hand since. */
import { Fragment } from 'react';
import { DS } from '@/ds';
import { SyncStatus, Reports, TeamPage } from '../features';
import { keyLabel } from '../features/keys';
import ScrHome from './ScrHome';
import ScrBoards from './ScrBoards';
import ScrNoAccess from './ScrNoAccess';
import ScrBoard from './ScrBoard';
import ScrMy from './ScrMy';
import ScrActivity from './ScrActivity';
import ScrInbox from './ScrInbox';
import ScrSearch from './ScrSearch';
import ScrMembers from './ScrMembers';
import ScrSettings from './ScrSettings';
import { KeniDock } from '../features/assistant/AssistantPanel';
import { useKeniDock } from '../features/assistant/dock';
import { KeniLive } from '../features/assistant/motion';

export default function ShowApp({ v }) {
  // Keni AI docks as the row's third column; expanded, it takes the main area (the sidebar stays).
  const dock = useKeniDock();
  const keniFull = dock.open && dock.expanded && !v.app?.isMobile;
  return (
    <div data-tk-drag="self" style={{ position: "relative", isolation: "isolate", display: "flex", height: "100vh", minHeight: "0", background: "var(--surface-page)" }}>
        {v.app?.showSidebar ? (
          <div className="tk-sidebar-wrap" data-rail={v.app?.collapsed ? "collapsed" : "expanded"} data-tk-drag="self" style={{ flex: "0 0 auto", padding: "12px 0 12px 12px", height: "100%", display: "flex", flexDirection: "column", alignItems: "flex-start" }}>
            <div className="tk-sidebar" style={{ height: "auto", maxHeight: "100%", minHeight: "0", width: v.app?.railWidth, display: "flex", flexDirection: "column", borderRadius: "var(--radius-3xl)", boxShadow: "var(--shadow-card)", overflow: "hidden", background: "var(--surface-default)" }}>
              {/* Mac app only (src/styles/mac-shell.css): the window buttons' strip, drags the window. */}
              <div className="tk-mac-titlebar-space" data-tk-drag="" aria-hidden="true" />
              <DS.SideNav sections={v.app?.navSections} active={v.app?.navActive} collapsed={v.app?.collapsed} onSelect={v.app?.onNav} onMoveItem={v.app?.onNavMove} onMoveSection={v.app?.onNavMoveSection} brand={v.app?.brand} footer={v.app?.navFooter} {...v.app?.navProps} />
            </div>
          </div>
        ) : null}
        <main data-tk-drag="self" aria-hidden={keniFull ? true : undefined} style={{ position: "relative", flex: "1", minWidth: "0", display: keniFull ? "none" : "flex", flexDirection: "column" }}>
          {/* Mac app only: the gutter around the top bar drags the window (src/styles/mac-shell.css). */}
          <div className="tk-mac-topgutter" data-tk-drag="" aria-hidden="true" />
          <div data-tk-topbar="" data-tk-drag="" data-rail={v.app?.showSidebar ? (v.app?.collapsed ? "collapsed" : "expanded") : "none"} style={{ position: "absolute", top: "0", left: "0", right: "0", zIndex: "40", display: "flex", alignItems: "center", justifyContent: "flex-end", gap: "6px", minHeight: "52px", margin: "12px var(--pad-page-x) 0 var(--pad-page-x)", padding: "6px 8px", borderRadius: "8px", background: "var(--surface-default)", border: "1px solid var(--border-subtle)", boxShadow: "var(--shadow-card)" }}>
            {v.app?.isMobile ? (
              <span style={{ display: "inline-flex", alignItems: "center", gap: "8px", minWidth: "0", marginRight: "auto", paddingLeft: "2px" }}>
                <span aria-hidden="true" style={{ display: "inline-flex", alignItems: "center", justifyContent: "center", width: "28px", height: "28px", borderRadius: "var(--radius-md)", background: "var(--accent-primary)", color: "var(--tk-on-accent)", font: "var(--weight-medium) 15px/1 var(--font-display)", flex: "0 0 auto" }}>
                  {v.app?.wsInitial}
                </span>
                <span style={{ minWidth: "0", font: "var(--weight-medium) var(--text-sm)/1.2 var(--font-core)", color: "var(--text-primary)", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
                  {v.app?.wsName}
                </span>
              </span>
            ) : null}
            {v.app?.showSearchField ? (
              <div style={{ width: "300px", maxWidth: "100%", position: "relative", marginRight: "auto" }}>
                <DS.SearchField value={v.searchQ} size="sm" placeholder="Search boards and tasks" shortcut="⌘K" onChange={v.app?.onSearch} onClear={v.app?.onSearchClear} />
                {v.app?.searchOpen ? (
                  <div data-tk-nodrag="" style={{ position: "absolute", zIndex: "60", top: "46px", left: "0", width: "420px", maxWidth: "calc(100vw - 32px)", maxHeight: "420px", overflowY: "auto", padding: "8px", borderRadius: "var(--radius-3xl)", background: "var(--surface-default)", boxShadow: "var(--shadow-popover)", border: "1px solid var(--border-subtle)" }} className={"tkscroll"}>
                    {v.app?.searchEmpty ? (
                      <div style={{ padding: "18px 10px" }}>
                        <DS.EmptyState icon="search" title="No results" description="Nothing in the boards you can access matches that." />
                      </div>
                    ) : null}
                    {(v.app?.searchGroups || []).map((g, i0) => (
                      <Fragment key={g != null && typeof g === 'object' && (g.id ?? g.key) != null ? String(g.id ?? g.key) + ':' + i0 : i0}>
                        <div style={{ padding: "8px 10px 4px", font: "var(--type-eyebrow)", letterSpacing: "var(--tracking-caps)", textTransform: "uppercase", color: "var(--text-tertiary)" }}>
                          {g.title}
                        </div>
                        {(g.items || []).map((r, i1) => (
                          <Fragment key={r != null && typeof r === 'object' && (r.id ?? r.key) != null ? String(r.id ?? r.key) + ':' + i1 : i1}>
                            <button data-ctx={r.ctx} type="button" onClick={r.onOpen} style={{ display: "flex", width: "100%", alignItems: "center", gap: "10px", padding: "9px 10px", border: "none", borderRadius: "var(--radius-lg)", background: "transparent", textAlign: "left", cursor: "pointer", transition: "var(--transition-control)" }} className={"tkh3"}>
                              {r.board ? <DS.BoardIcon board={r.board} size="sm" /> : <DS.Icon name={r.icon} size={15} color="var(--text-tertiary)" />}
                              <span style={{ flex: "1", minWidth: "0" }}>
                                <span style={{ display: "block", font: "var(--type-body-sm)", color: "var(--text-primary)", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
                                  {r.title}
                                </span>
                                <span style={{ display: "block", font: "var(--type-meta)", color: "var(--text-tertiary)" }}>
                                  {r.context}
                                </span>
                              </span>
                            </button>
                          </Fragment>
                        ))}
                      </Fragment>
                    ))}
                    {!v.app?.searchEmpty ? (
                  <div style={{ padding: "8px 10px 4px", borderTop: "1px solid var(--border-subtle)", marginTop: "6px" }}>
                      <DS.Button variant="subtle" size="sm" iconRight="arrow-right" onClick={v.app?.onSearchAll}>
                        See all results
                      </DS.Button>
                    </div>
                ) : null}
                  </div>
                ) : null}
              </div>
            ) : null}
            <SyncStatus v={v} />
            {v.app?.isMobile ? (
              <KeniLive><DS.IconButton icon="keni-ai" size="lg" label="Ask Keni AI" variant="keni" onClick={v.app?.onAssistant} /></KeniLive>
            ) : (
              <KeniLive>
                <DS.Button iconLeft="keni-ai" iconSize={20} size="md" variant="keni" title={'Ask Keni AI (' + keyLabel('mod+j') + ')'} onClick={v.app?.onAssistant}>
                  Ask Keni AI
                </DS.Button>
              </KeniLive>
            )}
            <DS.Button iconLeft="plus" size="md" variant="secondary" onClick={v.app?.onQuickAdd} {...v.app?.darkBtn}>
              Add a task
            </DS.Button>
            <span style={{ display: "inline-flex", "--accent-primary": "var(--text-danger)" }}>
              <DS.IconButton icon="bell" size="lg" label="Notifications" variant="secondary" badge={v.app?.unread} onClick={v.app?.onInbox} {...v.app?.darkBtn} />
            </span>
            {v.app?.showSidebar ? (
            <DS.Popover align="end" side="bottom" width="250px" open={v.app?.profileOpen} onOpenChange={v.app?.onProfileOpen} trigger={v.app?.profileTrigger}>
              <div style={{ display: "flex", flexDirection: "column", gap: "1px", margin: "-4px" }}>
                {(v.app?.profileRows || []).map((m, i0) => (
                  <Fragment key={m != null && typeof m === 'object' && (m.id ?? m.key) != null ? String(m.id ?? m.key) + ':' + i0 : i0}>
                    {m.isSection ? (
                      <div style={{ padding: "7px 9px 3px", font: "var(--type-eyebrow)", letterSpacing: "var(--tracking-caps)", textTransform: "uppercase", color: "var(--text-tertiary)" }}>
                        {m.label}
                      </div>
                    ) : null}
                    {m.isSeparator ? (
                      <div style={{ height: "1px", margin: "4px 6px", background: "var(--border-subtle)" }} />
                    ) : null}
                    {m.isTheme ? (
                      <div style={{ padding: "4px 6px 6px" }}>
                        <DS.SegmentedControl
                          size="sm"
                          fullWidth
                          value={m.themeValue}
                          onChange={m.onTheme}
                          options={[{ value: "light", label: "Light", icon: "sun" }, { value: "dark", label: "Dark", icon: "moon" }, { value: "system", label: "System", icon: "monitor" }]}
                        />
                      </div>
                    ) : null}
                    {m.isItem ? (
                      <button type="button" onClick={m.onClick} disabled={m.disabled} style={{ display: "flex", alignItems: "center", gap: "9px", width: "100%", padding: "7px 9px", border: "none", borderRadius: "var(--radius-md)", background: "transparent", textAlign: "left", cursor: "pointer", font: "var(--type-body-sm)", color: m.color, transition: "var(--transition-control)" }} className={"tkh2"}>
                        <DS.Icon name={m.icon} size={15} color={m.iconColor} />
                        <span style={{ flex: "1" }}>
                          {m.label}
                        </span>
                      </button>
                    ) : null}
                  </Fragment>
                ))}
              </div>
            </DS.Popover>
            ) : null}
          </div>
          <div style={{ flex: "1", minHeight: "0", display: "flex", flexDirection: "column", overflowY: "auto", overflowX: "hidden" }} className={"tkscroll"}>
            {v.app?.needsVerify ? (
              <div role="status" style={{ flex: "0 0 auto", position: "relative", zIndex: "1", display: "flex", flexWrap: "wrap", alignItems: "center", gap: "10px", margin: "76px var(--pad-page-x) -76px", padding: "10px 14px", borderRadius: "6px", background: "var(--surface-warning-subtle)", border: "1px solid var(--border-subtle)" }}>
                <DS.Icon name="info" size={16} color="var(--text-warning)" />
                <span style={{ flex: "1 1 240px", font: "var(--type-body-sm)", color: "var(--text-primary)", textWrap: "pretty" }}>
                  Confirm your email address. We sent a link to{" "}
                  <strong>
                    {v.app?.meEmail}
                  </strong>
                  .
                </span>
                <DS.Button variant="secondary" size="sm" onClick={v.app?.onResendVerify}>
                  Resend link
                </DS.Button>
              </div>
            ) : null}
            {v.scr?.home ? <ScrHome v={v} /> : null}
            {v.scr?.boards ? <ScrBoards v={v} /> : null}
            {v.scr?.noAccess ? <ScrNoAccess v={v} /> : null}
            {v.scr?.board ? <ScrBoard v={v} /> : null}
            {v.scr?.my ? <ScrMy v={v} /> : null}
            {v.scr?.activity ? <ScrActivity v={v} /> : null}
            {v.scr?.inbox ? <ScrInbox v={v} /> : null}
            {v.scr?.search ? <ScrSearch v={v} /> : null}
            {v.scr?.members ? <ScrMembers v={v} /> : null}
            {v.scr?.reports ? <Reports v={v} /> : null}
            {v.scr?.team ? <TeamPage v={v} /> : null}
            {v.scr?.settings ? <ScrSettings v={v} /> : null}
          </div>
          {v.app?.isMobile ? (
            <div style={{ position: "fixed", left: "0", right: "0", bottom: "18px", display: "flex", justifyContent: "center", zIndex: "40", pointerEvents: "none" }}>
              <span style={{ pointerEvents: "auto" }}>
                <DS.MobileNav items={v.app?.mobileItems} active={v.app?.mobileActive} onSelect={v.app?.onMobileNav} />
              </span>
            </div>
          ) : null}
        </main>
        {v.ctrl ? <KeniDock app={v.ctrl} /> : null}
      </div>
  );
}
