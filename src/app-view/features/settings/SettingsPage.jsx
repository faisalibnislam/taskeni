/*
 * Settings: a side menu grouped into You / Workspace / Connections, one topic per page, a search
 * box that jumps to any setting, and status hints in the menu. Settings save as you change them
 * (text fields when you leave them); risky actions sit in a red "Danger zone" and still ask first.
 * On a phone the menu is its own screen (/settings) and each page has a way back.
 */
import { useEffect, useMemo, useRef, useState, useSyncExternalStore } from 'react';
import { useQuery } from 'convex/react';
import { api } from '../../../../convex/_generated/api';
import { DS } from '@/ds';
import { tint } from '@/ds/tints';
import { planOf } from '@/shared/plans';
import { versionLabel } from '@/shared/version';
import { getCurrentVersion } from '@/shared/appVersion';
import { COMPANY, copyright } from '@/shared/company';
import { nativeShell } from '../NativeBridge';
import { Section, Note } from '../ui';
import { FULL, Meta, SectionBoundary, SettingRow as Row, siteOrigin, useWs } from './shared';
import { AccountExtras } from './AccountExtras';
import { EmailSection, DesktopSection } from './NotificationsExtras';
import { AiSection, EmailToTaskSection } from './WorkspaceExtras';
import { BackupsSection, ImportSection, TrashSection } from './DataExtras';
import { BillingTab } from './BillingTab';
import { AuditTab } from './AuditTab';
import { SlackSection } from './SlackSection';
import { GitHubSection } from './GitHubSection';
import { WebhooksSection } from './WebhooksSection';
import { CalendarFeedSection } from './CalendarFeedSection';
import { McpSection } from './McpSection';
import { RestSection } from './RestSection';
import { useSlackResultToast } from './IntegrationsTab';

/* ───────── the menu ───────── */

const PAGES = [
  { group: 'You', id: 'profile', label: 'Profile', icon: 'user', tone: 'blue' },
  { group: 'You', id: 'preferences', label: 'Preferences', icon: 'sliders-horizontal', tone: 'green' },
  { group: 'You', id: 'notifications', label: 'Notifications', icon: 'bell', tone: 'peach' },
  { group: 'You', id: 'security', label: 'Security', icon: 'lock', tone: 'green' },
  { group: 'You', id: 'my-account', label: 'Your account', icon: 'folder', tone: 'lavender' },
  { group: 'Workspace', id: 'general', label: 'General', icon: 'settings', tone: 'gray' },
  { group: 'Workspace', id: 'members', label: 'Members', icon: 'users', tone: 'blue' },
  { group: 'Workspace', id: 'billing', label: 'Plan & billing', icon: 'star', tone: 'yellow' },
  { group: 'Workspace', id: 'ai', label: 'Keni AI', icon: 'keni-ai', tone: 'yellow' },
  { group: 'Workspace', id: 'data', label: 'Data & Trash', icon: 'table-2', tone: 'green' },
  { group: 'Workspace', id: 'audit', label: 'Audit log', icon: 'eye', tone: 'gray' },
  { group: 'Connections', id: 'integrations', label: 'Integrations', icon: 'link', tone: 'peach' },
  { group: 'Connections', id: 'api', label: 'API & agents', icon: 'zap', tone: 'lavender' },
];
const pageOf = (id) => PAGES.find((p) => p.id === id) || PAGES[0];

// Every setting the search box can find: the page it lives on, an anchor to scroll to, and other words people use for it.
const SEARCH = [
  ['profile', 'set-profile', 'Name and photo', 'avatar picture full name job title'],
  ['profile', 'set-profile', 'Email address', 'sign-in login'],
  ['profile', 'set-profile', 'Time zone', 'timezone clock hours'],
  ['preferences', 'set-appearance', 'Theme', 'dark mode light mode appearance colors'],
  ['preferences', 'set-start', 'Start page', 'open home default page'],
  ['preferences', 'set-start', 'Task list density', 'compact roomy spacing'],
  ['preferences', 'set-start', 'Collapsed sidebar', 'rail menu narrow'],
  ['notifications', 'set-inapp', 'In-app notifications', 'mentions assignments deadlines comments inbox'],
  ['notifications', 'set-email', 'Email digest', 'daily email inbox'],
  ['notifications', 'set-desktop', 'Desktop notifications', 'push browser alerts'],
  ['security', 'set-password', 'Password', 'change password'],
  ['preferences', 'set-start', 'Week starts on', 'monday sunday calendar first day'],
  ['security', 'set-tfa', 'Two-step verification', '2fa authenticator otp backup codes mfa'],
  ['security', 'set-sessions', 'Signed-in devices', 'sessions sign out everywhere logout'],
  ['my-account', 'set-workspaces', 'Your workspaces', 'switch new workspace invitations'],
  ['my-account', 'set-mydata', 'Download my data', 'export gdpr personal data'],
  ['my-account', 'set-danger', 'Delete account', 'close account remove me'],
  ['general', 'set-ws', 'Workspace name and picture', 'logo rename'],
  ['general', 'set-ws', 'Workspace time zone', 'timezone'],
  ['general', 'set-ws', 'Default board visibility', 'private boards'],
  ['general', 'set-danger', 'Leave or delete workspace', 'remove workspace'],
  ['members', 'set-team', 'Members and invitations', 'people invite roles admin guest'],
  ['members', 'set-owner', 'Transfer ownership', 'owner'],
  ['billing', null, 'Plan and billing', 'upgrade pro business invoice seats subscription payment card'],
  ['billing', null, 'Keni AI credits', 'top up ai usage'],
  ['ai', null, 'Keni AI', 'artificial intelligence gemini summaries assistant'],
  ['data', 'set-data', 'Export or import the workspace', 'json backup copy'],
  ['data', null, 'Import from Trello', 'trello migrate'],
  ['data', null, 'Spreadsheets (CSV)', 'csv excel sheets import export'],
  ['data', null, 'Trash', 'deleted tasks restore undo'],
  ['audit', null, 'Audit log', 'history who changed security log'],
  ['integrations', null, 'Slack', 'chat channel'],
  ['integrations', null, 'GitHub', 'pull requests code pr'],
  ['integrations', null, 'Email to task', 'forward email inbox'],
  ['integrations', null, 'Calendar feed', 'ical google calendar outlook subscribe'],
  ['api', null, 'AI assistants (MCP)', 'claude chatgpt cursor claude code mcp agents'],
  ['api', null, 'REST API tokens', 'api key token developer'],
  ['api', null, 'Webhooks', 'events http post developer'],
].map(([page, anchor, label, words]) => ({ page, anchor, label, words }));

function Tile({ icon, tone, size = 26 }) {
  // Keni AI is its own logo, which already sits on a tile.
  if (icon === 'keni-ai') return <img src="/brand/keni-ai-mark.svg" alt="" aria-hidden="true" width={size} height={size} style={{ display: 'block', flex: '0 0 auto' }} />;
  const [bg, fg] = tint(tone);
  return (
    <span aria-hidden="true" style={{ display: 'inline-flex', alignItems: 'center', justifyContent: 'center', width: size, height: size, flex: '0 0 auto', borderRadius: Math.round(size * 0.28), background: bg, color: fg }}>
      <DS.Icon name={icon} size={Math.round(size * 0.56)} color={fg} />
    </span>
  );
}

/** Small hints in the menu: plan name, member count, whether two-step and the integrations are on. */
function useBadges(v) {
  const s = v.set || {};
  const { wsId } = useWs(v);
  const slack = useQuery(api.slack.status, wsId ? { wsId } : 'skip');
  const [now] = useState(() => Math.floor(Date.now() / 60e3) * 60e3);
  const ai = useQuery(api.ai.status, wsId ? { wsId, now } : 'skip');
  const plan = planOf(s.planId);
  const linked = slack ? [slack.slack ? 'Slack' : null, slack.github ? 'GitHub' : null].filter(Boolean).length : 0;
  return {
    security: s.tfaOnNow ? null : { text: '2FA off', tone: 'peach' },
    members: { text: String(s.memberCount || 0) },
    billing: { text: plan.name },
    ai: ai ? (ai.configured ? (ai.enabled ? { text: 'On', tone: 'green' } : { text: 'Off' }) : null) : null,
    audit: plan.features.auditLog ? null : { text: 'Business' },
    integrations: linked ? { text: linked + ' on', tone: 'green' } : null,
  };
}

function MenuItem({ page, active, badge, onGo, chevron }) {
  return (
    <button
      type="button"
      onClick={() => onGo(page.id)}
      aria-current={active ? 'page' : undefined}
      className={active ? undefined : 'tkho'}
      style={{
        display: 'flex', alignItems: 'center', gap: '12px', width: '100%', minHeight: '36px', padding: '4px 8px', border: 'none', borderRadius: 'var(--radius-lg)', cursor: 'pointer', textAlign: 'left',
        background: active ? 'var(--surface-default)' : 'transparent', boxShadow: active ? 'var(--shadow-xs), inset 0 0 0 1px var(--border-subtle)' : 'none',
        font: 'var(--weight-medium) var(--text-sm)/1.3 var(--font-core)', color: 'var(--text-primary)',
      }}
    >
      <Tile icon={page.icon} tone={page.tone} size={24} />
      <span style={{ flex: 1, minWidth: 0, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{page.label}</span>
      {badge ? <DS.Tag size="sm" tone={badge.tone || 'gray'}>{badge.text}</DS.Tag> : null}
      {chevron ? <DS.Icon name="chevron-right" size={15} color="var(--text-tertiary)" /> : null}
    </button>
  );
}
function SettingsMenu({ v, current, onGo }) {
  const [q, setQ] = useState('');
  const badges = useBadges(v);
  const query = q.trim().toLowerCase();
  const hits = useMemo(() => (query ? SEARCH.filter((e) => (e.label + ' ' + e.words + ' ' + pageOf(e.page).label).toLowerCase().includes(query)).slice(0, 12) : []), [query]);
  const jump = (e) => {
    setQ('');
    onGo(e.page, e.anchor);
  };
  return (
    <nav aria-label="Settings" style={{ display: 'flex', flexDirection: 'column', gap: '16px' }}>
      <DS.Input
        size="sm"
        iconLeft="search"
        placeholder="Search settings"
        aria-label="Search settings"
        value={q}
        onChange={(e) => setQ(e.target.value)}
        onKeyDown={(e) => { if (e.key === 'Enter' && hits[0]) jump(hits[0]); if (e.key === 'Escape') setQ(''); }}
      />
      {query ? (
        <div role="listbox" aria-label="Matching settings" style={{ display: 'flex', flexDirection: 'column', gap: '2px' }}>
          {hits.length ? hits.map((e, i) => {
            const p = pageOf(e.page);
            return (
              <button key={i} type="button" role="option" aria-selected={i === 0} className="tkho" onClick={() => jump(e)}
                style={{ display: 'flex', alignItems: 'center', gap: '12px', padding: '8px 8px', border: 'none', borderRadius: 'var(--radius-lg)', background: 'transparent', cursor: 'pointer', textAlign: 'left' }}>
                <Tile icon={p.icon} tone={p.tone} size={22} />
                <span style={{ minWidth: 0 }}>
                  <span style={{ display: 'block', font: 'var(--weight-medium) var(--text-sm)/1.3 var(--font-core)', color: 'var(--text-primary)' }}>{e.label}</span>
                  <span style={{ display: 'block', font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{p.group} · {p.label}</span>
                </span>
              </button>
            );
          }) : <Meta style={{ padding: '8px 8px' }}>No settings match “{q.trim()}”.</Meta>}
        </div>
      ) : ['You', 'Workspace', 'Connections'].map((g) => (
        <div key={g} style={{ display: 'flex', flexDirection: 'column', gap: '2px' }}>
          <div style={{ font: 'var(--type-eyebrow)', textTransform: 'uppercase', letterSpacing: 'var(--tracking-section)', color: 'var(--text-tertiary)', padding: '0 8px 4px' }}>{g === 'Workspace' ? (v.ctrl.S.workspaces[v.ctrl.S.currentWorkspaceId] || {}).name || g : g}</div>
          {PAGES.filter((p) => p.group === g && (p.id !== 'audit' || v.set?.canManageWs)).map((p) => (
            <MenuItem key={p.id} page={p} active={p.id === current} badge={badges[p.id]} onGo={onGo} chevron={!!v.set?.isMobile} />
          ))}
        </div>
      ))}
    </nav>
  );
}

/* ───────── building blocks for the pages ───────── */

function PageHeader({ page, onBack }) {
  return (
    <header style={{ display: 'flex', flexDirection: 'column', gap: '12px', marginBottom: '20px' }}>
      {onBack ? (
        <button className="tk-textlink" type="button" onClick={onBack} style={{ alignSelf: 'flex-start', display: 'inline-flex', alignItems: 'center', gap: '4px', border: 'none', background: 'none', padding: '4px 0', cursor: 'pointer', font: 'var(--weight-medium) var(--text-sm)/1 var(--font-core)', color: 'var(--text-secondary)' }}>
          <DS.Icon name="chevron-left" size={15} /> Settings
        </button>
      ) : null}
      <div style={{ display: 'flex', alignItems: 'center', gap: '16px' }}>
        <Tile icon={page.icon} tone={page.tone} size={40} />
        <div style={{ minWidth: 0 }}>
          <h2 style={{ font: 'var(--type-h3)', fontWeight: 'var(--weight-medium)', letterSpacing: 'var(--tracking-tight)', margin: 0 }}>{page.label}</h2>
        </div>
      </div>
    </header>
  );
}

/** A brief "Saved" tick after an automatic save. */
function useSaved() {
  const [at, setAt] = useState(0);
  useEffect(() => {
    if (!at) return undefined;
    const t = setTimeout(() => setAt(0), 1800);
    return () => clearTimeout(t);
  }, [at]);
  const tick = at ? (
    <span role="status" style={{ display: 'inline-flex', alignItems: 'center', gap: '4px', font: 'var(--type-meta)', color: 'var(--text-success, var(--text-secondary))' }}>
      <DS.Icon name="check" size={13} /> Saved
    </span>
  ) : null;
  return [() => setAt(Date.now()), tick];
}

/** A text field that saves when you leave it (or press Enter); Escape puts the old value back. */
function AutoText({ value, onSave, disabled, placeholder, ariaLabel, onSaved }) {
  const [draft, setDraft] = useState(value || '');
  const focused = useRef(false);
  useEffect(() => { if (!focused.current) setDraft(value || ''); }, [value]);
  const commit = () => {
    focused.current = false;
    if ((draft || '') === (value || '')) return;
    if (onSave(draft) === false) setDraft(value || '');
    else onSaved();
  };
  return (
    <div style={{ width: '100%' }}>
      <DS.Input
        size="sm"
        value={draft}
        disabled={disabled}
        placeholder={placeholder}
        aria-label={ariaLabel}
        onFocus={() => { focused.current = true; }}
        onChange={(e) => setDraft(e.target.value)}
        onBlur={commit}
        onKeyDown={(e) => {
          if (e.key === 'Enter') e.currentTarget.blur();
          if (e.key === 'Escape') { setDraft(value || ''); focused.current = false; e.currentTarget.blur(); }
        }}
      />
    </div>
  );
}

const Stack = ({ children }) => <div style={{ display: 'flex', flexDirection: 'column', gap: '16px', minWidth: 0 }}>{children}</div>;

/** Explains a technical feature in one or two plain sentences. */
function WhatIsThis({ children }) {
  return (
    <div style={{ display: 'flex', gap: '12px', alignItems: 'flex-start', padding: '12px 16px', borderRadius: 'var(--radius-lg)', background: 'var(--surface-subtle)', border: '1px solid var(--border-subtle)', font: 'var(--type-body-sm)', color: 'var(--text-secondary)', textWrap: 'pretty' }}>
      <DS.Icon name="info" size={15} color="var(--text-tertiary)" style={{ marginTop: '2px', flex: '0 0 auto' }} />
      <div>{children}</div>
    </div>
  );
}

/* ───────── the pages ───────── */

function ProfilePage({ v }) {
  const s = v.set;
  const [saved, tick] = useSaved();
  return (
    <Stack>
      <Section id="set-profile" title="Your profile" actions={tick}>
        <div style={{ display: 'flex', alignItems: 'center', gap: '16px', flexWrap: 'wrap', paddingBottom: '16px' }}>
          {/* Your own picture is a rounded square, like the top bar's account button; other people stay round. */}
          <DS.Avatar name={s.meName} src={s.meAvatar} color={s.meColor} size="xl" style={{ borderRadius: 'var(--radius-xl)' }} />
          <div style={{ flex: '1 1 160px', minWidth: 0 }}>
            <div style={{ font: 'var(--weight-medium) var(--text-md)/1.3 var(--font-core)' }}>{s.meName}</div>
            <div style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)', marginTop: '3px' }}>{s.roleLine}</div>
          </div>
          <div style={{ display: 'flex', gap: '8px', flexWrap: 'wrap' }}>
            <DS.Button variant="secondary" size="sm" iconLeft="upload" onClick={s.onAvatar}>{s.avatarLabel}</DS.Button>
            {s.hasAvatar ? <DS.Button variant="subtle" size="sm" flush="end" onClick={s.onAvatarRemove}>Remove</DS.Button> : null}
          </div>
        </div>
        <Row label="Full name">
          <AutoText ariaLabel="Full name" value={v.ctrl.me.name} onSave={(name) => s.saveProfile({ name })} onSaved={saved} />
        </Row>
        <Row label="Job title" help="Optional.">
          <AutoText ariaLabel="Job title" value={v.ctrl.me.title || ''} placeholder="Design lead" onSave={(title) => s.saveProfile({ title })} onSaved={saved} />
        </Row>
        <Row label="Email" help="Contact support to change it.">
          <span style={{ width: '100%', padding: '0 13px', boxSizing: 'border-box', font: 'var(--type-body-sm)', color: 'var(--text-secondary)', overflowWrap: 'anywhere' }}>{s.emailValue}</span>
        </Row>
        <Row label="Time zone" help="For due dates and reminders.">
          <div style={{ width: '100%' }}><DS.Select style={FULL} value={s.tzValue} options={v.tzOptions} searchable searchPlaceholder="Search time zones" onChange={(timezone) => { if (s.saveProfile({ timezone })) saved(); }} /></div>
        </Row>
      </Section>
    </Stack>
  );
}

function PreferencesPage({ v }) {
  const s = v.set;
  return (
    <Stack>
      <div id="set-appearance"><AccountExtras v={v} /></div>
      <Section id="set-start" title="Working in Taskeni" description="Just for you.">
        <Row first label="Open Taskeni on">
          <div style={{ width: '100%' }}><DS.Select style={FULL} value={s.startValue} options={s.startOptions} onChange={s.onStart} /></div>
        </Row>
        <Row label="Week starts on" help="In calendars and date pickers.">
          <div style={{ width: '100%' }}><DS.Select style={FULL} value={s.weekStartValue} options={s.weekStartOptions} onChange={s.onWeekStart} /></div>
        </Row>
        <Row label="Task list density" help="Row height in lists and tables.">
          <div style={{ width: '100%' }}><DS.Select style={FULL} value={s.densityValue} options={s.densityOptions} onChange={s.onDensity} /></div>
        </Row>
        <Row label="Start with the sidebar collapsed">
          <DS.Switch ariaLabel="Start with the sidebar collapsed" checked={s.railValue} onChange={s.onRail} />
        </Row>
      </Section>
    </Stack>
  );
}

function NotificationsPage({ v }) {
  const s = v.set;
  return (
    <Stack>
      <Section id="set-inapp" title="In Taskeni">
        {(s.prefs || []).map((p, i) => (
          <Row key={p.label} first={i === 0} label={p.label} help={p.description}>
            <DS.Switch ariaLabel={p.label} checked={p.on} onChange={p.onChange} />
          </Row>
        ))}
        <div style={{ display: 'flex', alignItems: 'center', gap: '12px', flexWrap: 'wrap', paddingTop: '16px', borderTop: '1px solid var(--border-subtle)' }}>
          <DS.Button variant="secondary" size="sm" iconLeft="check" disabled={s.noUnread} onClick={s.onMarkAll}>Mark all as read</DS.Button>
          <Meta>{s.unreadLabel}</Meta>
          <div style={{ flex: 1 }} />
          <DS.Button variant="subtle" size="sm" flush="end" iconRight="arrow-right" onClick={s.onOpenInbox}>Open notifications</DS.Button>
        </div>
      </Section>
      <div id="set-email"><EmailSection v={v} /></div>
      <div id="set-desktop"><DesktopSection v={v} /></div>
    </Stack>
  );
}

function SecurityPage({ v }) {
  const s = v.set;
  return (
    <Stack>
      {!s.tfaOnNow ? (
        <Note tone="warning">Two-step verification is off. Turning it on means a stolen password alone can’t get into your account.</Note>
      ) : null}
      <Section id="set-password" title="Password" actions={<DS.Button variant="secondary" size="sm" onClick={s.onPassword}>Change password</DS.Button>} />
      <Section
        id="set-tfa"
        title="Two-step verification"
        description={s.tfaText}
        actions={<DS.Tag tone={s.tfaOnNow ? 'green' : 'gray'} size="sm">{s.tfaStatus}</DS.Tag>}
      >
        <div style={{ display: 'flex', gap: '8px', flexWrap: 'wrap' }}>
          <DS.Button variant={s.tfaVariant} size="sm" iconLeft="lock" onClick={s.onTfa}>{s.tfaAction}</DS.Button>
          {s.tfaOnNow ? <DS.Button variant="subtle" size="sm" onClick={s.onBackupCodes}>New backup codes</DS.Button> : null}
        </div>
      </Section>
      <Section id="set-sessions" title="Signed-in devices" description={s.sessionText} actions={<DS.Button variant="secondary" size="sm" iconLeft="arrow-right" onClick={s.onSignOutAll}>Sign out everywhere</DS.Button>} />
    </Stack>
  );
}

function AccountPage({ v }) {
  const s = v.set;
  return (
    <Stack>
      <Section id="set-workspaces" title="Your workspaces" description={s.wsCountLabel + '. Open one to change its settings.'} actions={<DS.Button variant="secondary" size="sm" iconLeft="plus" onClick={s.onNewWs}>New workspace</DS.Button>}>
        <div style={{ display: 'flex', flexDirection: 'column', gap: '8px' }}>
          {(s.myWorkspaces || []).map((w) => (
            <div key={w.id} data-ctx={'workspace:' + w.id} style={{ display: 'flex', alignItems: 'center', gap: '12px', flexWrap: 'wrap', padding: '12px 16px', borderRadius: 'var(--radius-xl)', background: w.bg, border: '1px solid ' + w.border }}>
              {w.tile}
              <span style={{ flex: '1 1 140px', minWidth: 0 }}>
                <span style={{ display: 'block', font: 'var(--weight-medium) var(--text-sm)/1.3 var(--font-core)' }}>{w.name}</span>
                <span style={{ display: 'block', font: 'var(--type-meta)', color: 'var(--text-tertiary)', marginTop: '2px' }}>{w.meta}</span>
              </span>
              <DS.Tag tone={w.roleTone} size="sm">{w.roleLabel}</DS.Tag>
              {w.isCurrent ? <Meta>Current</Meta> : <DS.Button variant="secondary" size="sm" iconRight="arrow-right" onClick={w.onOpen}>Open</DS.Button>}
            </div>
          ))}
        </div>
        {(s.myInvites || []).length ? (
          <div style={{ marginTop: '16px' }}>
            <div style={{ font: 'var(--weight-medium) var(--text-sm)/1.3 var(--font-core)', marginBottom: '8px' }}>Invitations for you</div>
            {s.myInvites.map((i, k) => (
              <Row key={i.id} first={k === 0} label={i.wsName} help={i.meta}>
                <DS.Button variant="subtle" size="sm" onClick={i.onDecline}>Decline</DS.Button>
                <DS.Button variant="primary" size="sm" onClick={i.onAccept}>Join</DS.Button>
              </Row>
            ))}
          </div>
        ) : null}
      </Section>
      <Section id="set-mydata" title="Download my data" description="Your profile, tasks and comments, as JSON." actions={<DS.Button variant="secondary" size="sm" iconLeft="download" onClick={s.onMyData}>Download</DS.Button>} />
      <Section id="set-danger" tone="danger" title="Danger zone" description="This can’t be undone.">
        <Row first label="Delete your account" help="Removes you from every workspace.">
          <DS.Button variant="destructive-subtle" size="sm" iconLeft="trash" onClick={s.onDeleteAccount}>Delete account</DS.Button>
        </Row>
      </Section>
    </Stack>
  );
}

function GeneralPage({ v }) {
  const s = v.set;
  const ws = v.ctrl.S.workspaces[v.ctrl.S.currentWorkspaceId];
  const [saved, tick] = useSaved();
  const ro = !s.canManageWs;
  return (
    <Stack>
      {ro ? <DS.PermissionMessage title="You can see these settings but not change them" description={s.wsReadOnlyNote} layout="card" /> : null}
      <Section id="set-ws" title="Workspace details" actions={tick}>
        <div style={{ display: 'flex', alignItems: 'center', gap: '16px', flexWrap: 'wrap', paddingBottom: '16px' }}>
          {s.wsTile}
          <div style={{ flex: '1 1 160px', minWidth: 0 }}>
            <div style={{ font: 'var(--weight-medium) var(--text-md)/1.3 var(--font-core)' }}>{ws.name}</div>
            <div style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)', marginTop: '3px' }}>{s.wsPicNote}</div>
          </div>
          {s.wsCanEditPic ? (
            <div style={{ display: 'flex', gap: '8px', flexWrap: 'wrap' }}>
              <DS.Button variant="secondary" size="sm" iconLeft="upload" onClick={s.onWsAvatar}>{s.wsAvatarLabel}</DS.Button>
              {s.wsHasAvatar ? <DS.Button variant="subtle" size="sm" onClick={s.onWsAvatarRemove}>Remove</DS.Button> : null}
            </div>
          ) : null}
        </div>
        <Row label="Workspace name">
          <AutoText ariaLabel="Workspace name" value={ws.name} disabled={ro} onSave={(name) => s.saveWs({ name })} onSaved={saved} />
        </Row>
        <Row label="Time zone" help="For due dates, repeats and reports.">
          <div style={{ width: '100%' }}><DS.Select style={FULL} value={ws.timezone || 'UTC'} options={v.tzOptions} searchable searchPlaceholder="Search time zones" disabled={ro} onChange={(timezone) => { if (s.saveWs({ timezone })) saved(); }} /></div>
        </Row>
        <Row label="New boards are visible to">
          <div style={{ width: '100%' }}><DS.Select style={FULL} value={ws.defaultVisibility || 'workspace'} options={s.visOptions} disabled={ro} onChange={(defaultVisibility) => { if (s.saveWs({ defaultVisibility })) saved(); }} /></div>
        </Row>
      </Section>
      <Section id="set-danger" tone="danger" title="Danger zone" description={s.permNote}>
        {s.canLeaveWs ? (
          <Row first label="Leave this workspace" help={'You lose access to its boards.'}>
            <DS.Button variant="destructive-subtle" size="sm" onClick={s.onLeaveWs}>Leave workspace</DS.Button>
          </Row>
        ) : null}
        <Row first={!s.canLeaveWs} label="Delete this workspace" help="Deleted for everyone, for good.">
          <DS.Button variant="destructive-subtle" size="sm" iconLeft="trash" disabled={s.deleteDisabled} onClick={s.onDeleteWs}>Delete workspace</DS.Button>
        </Row>
      </Section>
    </Stack>
  );
}

function MembersPage({ v }) {
  const s = v.set;
  return (
    <Stack>
      <Section id="set-team" title="People" actions={<DS.Button variant="primary" size="sm" iconRight="arrow-right" onClick={s.onOpenMembers}>Manage members</DS.Button>}>
        <div style={{ display: 'grid', gap: '12px', gridTemplateColumns: 'repeat(auto-fit, minmax(140px, 1fr))' }}>
          {(s.wsStats || []).map((st) => (
            <div key={st.label} style={{ padding: '12px 16px', borderRadius: 'var(--radius-xl)', background: 'var(--surface-subtle)', border: '1px solid var(--border-subtle)' }}>
              <div style={{ font: 'var(--type-metric-sm)', letterSpacing: 'var(--tracking-display)' }}>{st.value}</div>
              <div style={{ font: 'var(--type-label-sm)', color: 'var(--text-secondary)', marginTop: '4px' }}>{st.label}</div>
            </div>
          ))}
        </div>
      </Section>
      <Section id="set-owner" title="Ownership" description={'Owned by ' + s.ownerName + '.'}>
        {s.isOwner ? (
          <Row first label="Transfer ownership" help="You stay on as an admin.">
            <div style={{ width: '200px', maxWidth: '100%' }}><DS.Select value={s.transferTo} placeholder="Choose a member" options={s.transferOptions} onChange={s.onTransferTo} /></div>
            <DS.Button variant="secondary" size="bar" disabled={s.transferDisabled} onClick={s.onTransfer}>Transfer</DS.Button>
          </Row>
        ) : <Meta>Ask {s.ownerName} if the workspace needs a new owner.</Meta>}
      </Section>
    </Stack>
  );
}

function DataPage({ v }) {
  const s = v.set;
  return (
    <Stack>
      <Section id="set-data" title="Workspace copy">
        <div style={{ display: 'grid', gap: '12px', gridTemplateColumns: 'repeat(auto-fit, minmax(130px, 1fr))' }}>
          {(s.dataStats || []).map((st) => (
            <div key={st.label} style={{ padding: '12px 16px', borderRadius: 'var(--radius-xl)', background: 'var(--surface-subtle)', border: '1px solid var(--border-subtle)' }}>
              <div style={{ font: 'var(--type-metric-sm)', letterSpacing: 'var(--tracking-display)' }}>{st.value}</div>
              <div style={{ font: 'var(--type-label-sm)', color: 'var(--text-secondary)', marginTop: '4px' }}>{st.label}</div>
            </div>
          ))}
        </div>
        <div style={{ display: 'flex', gap: '8px', flexWrap: 'wrap', alignItems: 'center', marginTop: '16px' }}>
          {s.canExportWs ? <DS.Button variant="secondary" size="sm" iconLeft="download" onClick={s.onExport}>Export workspace (JSON)</DS.Button> : null}
          <DS.Button variant="secondary" size="sm" iconLeft="upload" onClick={s.onImport}>Import a Taskeni export</DS.Button>
        </div>
        <Meta style={{ marginTop: '8px' }}>
          {s.canExportWs
            ? 'Every board you can see, with comments, custom fields and history in each column. Files are listed with download links. Importing adds boards as new; nothing already here changes.'
            : 'Owners and admins can export the whole workspace. You can export any board you can see from its board menu.'}
        </Meta>
      </Section>
      <BackupsSection v={v} />
      <ImportSection v={v} />
      <TrashSection v={v} />
    </Stack>
  );
}

function IntegrationsPage({ v }) {
  const { wsId, canManage } = useWs(v);
  const status = useQuery(api.slack.status, wsId ? { wsId } : 'skip');
  useSlackResultToast(v);
  return (
    <Stack>
      <SectionBoundary title="Slack"><SlackSection v={v} wsId={wsId} canManage={canManage} status={status} /></SectionBoundary>
      <SectionBoundary title="GitHub"><GitHubSection v={v} wsId={wsId} canManage={canManage} status={status} /></SectionBoundary>
      <EmailToTaskSection />
      <SectionBoundary title="Calendar feed"><CalendarFeedSection v={v} /></SectionBoundary>
    </Stack>
  );
}

function ApiPage({ v }) {
  const { wsId, canManage } = useWs(v);
  const status = useQuery(api.slack.status, wsId ? { wsId } : 'skip');
  const site = siteOrigin(status?.siteUrl);
  return (
    <Stack>
      <WhatIsThis>
        <strong>What is this?</strong> These let other software use Taskeni on your behalf. AI assistants like Claude or ChatGPT can read and update your tasks (MCP); your own scripts can use the REST API; webhooks tell another service when something changes. If you’re not sure you need them, you can ignore this page.
      </WhatIsThis>
      <SectionBoundary title="Agents"><McpSection v={v} site={site} /></SectionBoundary>
      <SectionBoundary title="REST API"><RestSection v={v} site={site} /></SectionBoundary>
      <SectionBoundary title="Webhooks"><WebhooksSection v={v} wsId={wsId} canManage={canManage} /></SectionBoundary>
    </Stack>
  );
}

const BODIES = {
  profile: ProfilePage,
  preferences: PreferencesPage,
  notifications: NotificationsPage,
  security: SecurityPage,
  'my-account': AccountPage,
  general: GeneralPage,
  members: MembersPage,
  billing: BillingTab,
  ai: AiSection,
  data: DataPage,
  audit: AuditTab,
  integrations: IntegrationsPage,
  api: ApiPage,
};

/* ───────── the screen ───────── */

const noSubscribe = () => () => {};

export function SettingsPage({ v }) {
  const s = v.set || {};
  const tab = s.tab || 'profile';
  const go = (page, anchor) => {
    v.ctrl.go('/settings/' + page);
    if (anchor) setTimeout(() => document.getElementById(anchor)?.scrollIntoView({ block: 'start', behavior: 'smooth' }), 120);
    else if (s.isMobile) window.scrollTo?.(0, 0);
  };
  const page = pageOf(tab);
  const Body = BODIES[page.id] || ProfilePage;
  // The Mac or iPhone app's own version (window.TaskeniNative) is only known in the browser.
  const shell = useSyncExternalStore(noSubscribe, nativeShell, () => null);
  const footer = (
    <div style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)', margin: '28px 0 8px', textAlign: 'center' }}>
      <p style={{ margin: 0 }}>Taskeni · {versionLabel(getCurrentVersion(), shell)}</p>
      <p style={{ margin: '4px 0 0' }}>
        <a href={COMPANY.website} target="_blank" rel="noopener noreferrer" style={{ color: 'inherit' }}>{copyright(2026)}</a>
      </p>
    </div>
  );

  const content = (
    <div style={{ flex: '1 1 0', minWidth: 0, maxWidth: '760px' }}>
      <PageHeader page={page} onBack={s.isMobile ? () => v.ctrl.go('/settings') : null} />
      <SectionBoundary key={page.id} title={page.label}>
        <Stack><Body v={v} /></Stack>
      </SectionBoundary>
      {footer}
    </div>
  );

  return (
    <div style={{ paddingTop: '92px', paddingLeft: 'var(--pad-page-x)', paddingRight: 'var(--pad-page-x)' }} className="tkpage">
      {s.isMobile && tab === 'menu' ? (
        <>
          <h1 style={{ font: 'var(--type-title-lg)', letterSpacing: 'var(--tracking-display)', margin: '0 0 20px' }}>Settings</h1>
          <SettingsMenu v={v} current={null} onGo={go} />
          {footer}
        </>
      ) : s.isMobile ? content : (
        <>
          <h1 style={{ font: 'var(--type-title-lg)', letterSpacing: 'var(--tracking-display)', margin: '0 0 24px' }}>Settings</h1>
          <div style={{ display: 'flex', alignItems: 'flex-start', gap: '32px' }}>
            <aside data-cut-lines="" style={{ flex: '0 0 236px', position: 'sticky', top: '92px', maxHeight: 'calc(100vh - 110px)', overflowY: 'auto', paddingBottom: '16px' }}>
              <SettingsMenu v={v} current={tab} onGo={go} />
            </aside>
            {content}
          </div>
        </>
      )}
    </div>
  );
}
