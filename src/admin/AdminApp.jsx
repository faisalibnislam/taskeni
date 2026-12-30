/*
 * The admin panel at /admin: gate (ADMIN_EMAILS + two-step verification), sidebar, and a tiny
 * path router. Sections live in ./sections and register in SECTIONS below; each gets the path
 * segments after its own (e.g. /admin/users/<id> → Users with rest = ['<id>']).
 */
import { useCallback, useEffect, useMemo, useState } from 'react';
import Link from 'next/link';
import { useConvexAuth, useQuery } from 'convex/react';
import { useAuthActions } from '@convex-dev/auth/react';
import { api } from '../../convex/_generated/api';
import { DS } from '@/ds';
import { getCurrentVersion } from '@/shared/appVersion';
import { NavContext, ToastHost, Loading, AdminLink } from './ui';
import Dashboard from './sections/Dashboard';
import Users from './sections/Users';
import Workspaces from './sections/Workspaces';
import Catalog from './sections/Catalog';
import Subscriptions from './sections/Subscriptions';
import Orders from './sections/Orders';
import Discounts from './sections/Discounts';
import Customers from './sections/Customers';
import Support from './sections/Support';
import Emails from './sections/Emails';
import Webhooks from './sections/Webhooks';
import Jobs from './sections/Jobs';
import Switches from './sections/Switches';
import Audit from './sections/Audit';

const SECTIONS = [
  { group: null, items: [{ path: '', label: 'Dashboard', icon: 'chart-column', Component: Dashboard }] },
  { group: 'People', items: [
    { path: 'users', label: 'Users', icon: 'user', Component: Users },
    { path: 'workspaces', label: 'Workspaces', icon: 'folder', Component: Workspaces },
  ] },
  { group: 'Billing', items: [
    { path: 'catalog', label: 'Products & prices', icon: 'tag', Component: Catalog },
    { path: 'subscriptions', label: 'Subscriptions', icon: 'repeat', Component: Subscriptions },
    { path: 'orders', label: 'Orders & refunds', icon: 'file-text', Component: Orders },
    { path: 'discounts', label: 'Discount codes', icon: 'zap', Component: Discounts },
    { path: 'customers', label: 'Customers', icon: 'users', Component: Customers },
  ] },
  { group: 'Operations', items: [
    { path: 'support', label: 'Support inbox', icon: 'inbox', Component: Support },
    { path: 'emails', label: 'Email log', icon: 'mail', Component: Emails },
    { path: 'webhooks', label: 'Webhooks', icon: 'link', Component: Webhooks },
    { path: 'jobs', label: 'Background jobs', icon: 'clock', Component: Jobs },
    { path: 'switches', label: 'Switches & banner', icon: 'sliders-horizontal', Component: Switches },
    { path: 'audit', label: 'Audit log', icon: 'eye', Component: Audit },
  ] },
];
const ALL = SECTIONS.flatMap((g) => g.items);

function readPath() {
  const p = window.location.pathname.replace(/^\/admin\/?/, '').replace(/\/$/, '');
  return p ? p.split('/').map(decodeURIComponent) : [];
}

export default function AdminApp() {
  const { isLoading, isAuthenticated } = useConvexAuth();
  const access = useQuery(api.admin.core.access, isAuthenticated ? {} : 'skip');

  useEffect(() => {
    if (!isLoading && !isAuthenticated) window.location.replace('/signin?next=' + encodeURIComponent(window.location.pathname + window.location.search));
  }, [isLoading, isAuthenticated]);

  if (isLoading || !isAuthenticated || access === undefined) return <Center><Loading /></Center>;
  if (!access.ok) return <Gate reason={access.reason} />;
  return (
    <ToastHost>
      <Shell email={access.email} />
    </ToastHost>
  );
}

function Center({ children }) {
  return <div style={{ minHeight: '100vh', display: 'grid', placeItems: 'center', padding: 24, background: 'var(--surface-page, var(--surface-subtle))' }}>{children}</div>;
}

function Gate({ reason }) {
  const msg = reason === 'needs-2fa'
    ? { title: 'Turn on two-step verification', body: 'The admin panel needs two-step verification on your account. Turn it on in Settings → Security, then come back.', link: '/settings/security', cta: 'Open account settings' }
    : reason === 'needs-2fa-code'
      ? { title: 'Enter your code', body: 'Finish signing in with the code from your authenticator app.', link: '/home', cta: 'Continue' }
      : { title: 'Page not found', body: 'There’s nothing here.', link: '/home', cta: 'Go to Taskeni' };
  return (
    <Center>
      <div style={{ maxWidth: 420, textAlign: 'center' }}>
        <h1 style={{ font: 'var(--weight-semibold) var(--text-xl)/1.2 var(--font-core)', margin: 0 }}>{msg.title}</h1>
        <p style={{ font: 'var(--type-body-sm)', color: 'var(--text-secondary)' }}>{msg.body}</p>
        <a href={msg.link} style={{ color: 'var(--text-primary)', font: 'var(--type-body-sm)', fontWeight: 500 }}>{msg.cta}</a>
      </div>
    </Center>
  );
}

function Shell({ email }) {
  const [path, setPath] = useState(readPath);
  const [menuOpen, setMenuOpen] = useState(false);
  const { signOut } = useAuthActions();

  useEffect(() => {
    const onPop = () => setPath(readPath());
    window.addEventListener('popstate', onPop);
    return () => window.removeEventListener('popstate', onPop);
  }, []);

  const go = useCallback((href) => {
    if (!href.startsWith('/admin')) { window.location.assign(href); return; }
    if (href !== window.location.pathname + window.location.search) window.history.pushState(null, '', href);
    setPath(readPath());
    setMenuOpen(false);
    window.scrollTo(0, 0);
  }, []);

  const nav = useMemo(() => ({ path, go }), [path, go]);
  const section = ALL.find((s) => s.path === (path[0] || '')) || null;
  const Component = section ? section.Component : NotFound;

  useEffect(() => {
    document.title = `${section ? section.label : 'Not found'} · Admin · Taskeni`;
  }, [section]);

  const say = (title) => { const el = document.createElement('div'); el.setAttribute('role', 'status'); el.className = 'tk-sr-only'; el.textContent = title; document.body.appendChild(el); setTimeout(() => el.remove(), 2000); };
  const copy = (text, title) => { if (navigator.clipboard) navigator.clipboard.writeText(text).then(() => say(title), () => {}); };

  return (
    <NavContext.Provider value={nav}>
      <DS.ContextMenuHost
        go={go}
        notify={say}
        resolve={(kind, id, el) => (kind === 'row' ? [
          el.hasAttribute('data-openable') ? { label: 'Open', icon: 'arrow-right', onSelect: () => el.click() } : null,
          { label: 'Copy ID', icon: 'copy', onSelect: () => copy(id, 'ID copied') },
          { label: 'Copy row', icon: 'copy', onSelect: () => copy([...el.children].map((td) => td.innerText.trim()).join('\t'), 'Row copied') },
        ].filter(Boolean) : null)}
        page={() => [
          { label: 'Dashboard', icon: 'house', onSelect: () => go('/admin') },
          { label: 'Back to Taskeni', icon: 'arrow-left', onSelect: () => window.location.assign('/home') },
        ]}
      />
      <div style={{ minHeight: '100vh', display: 'flex', background: 'var(--surface-page, var(--surface-subtle))', color: 'var(--text-primary)' }}>
        <aside
          className="tk-admin-side"
          style={{ width: 232, flexShrink: 0, borderRight: '1px solid var(--border-subtle)', background: 'var(--surface-default)', padding: '16px 10px', display: 'flex', flexDirection: 'column', gap: 14, position: 'sticky', top: 0, height: '100vh', overflowY: 'auto' }}
          data-open={menuOpen ? '' : undefined}
        >
          <div style={{ display: 'flex', alignItems: 'center', gap: 8, padding: '0 8px' }}>
            <img src="/brand/taskeni-mark.svg" alt="" width={22} height={22} />
            <span style={{ font: 'var(--weight-semibold) var(--text-md)/1 var(--font-core)' }}>Taskeni</span>
            <DS.Tag size="sm" tone="lavender">Admin</DS.Tag>
          </div>
          <nav aria-label="Admin" style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
            {SECTIONS.map((g) => (
              <div key={g.group || 'top'} style={{ display: 'flex', flexDirection: 'column', gap: 2 }}>
                {g.group ? <div style={{ padding: '0 10px 4px', font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{g.group}</div> : null}
                {g.items.map((s) => {
                  const active = section === s;
                  return (
                    <a
                      key={s.path}
                      href={'/admin' + (s.path ? '/' + s.path : '')}
                      onClick={(e) => { if (e.metaKey || e.ctrlKey) return; e.preventDefault(); go('/admin' + (s.path ? '/' + s.path : '')); }}
                      aria-current={active ? 'page' : undefined}
                      style={{ display: 'flex', alignItems: 'center', gap: 10, padding: '7px 10px', borderRadius: 'var(--radius-lg)', textDecoration: 'none', font: 'var(--type-body-sm)', fontWeight: active ? 600 : 400, color: 'var(--text-primary)', background: active ? 'var(--surface-subtle)' : 'transparent' }}
                    >
                      <DS.Icon name={s.icon} size={16} />
                      {s.label}
                    </a>
                  );
                })}
              </div>
            ))}
          </nav>
          <div style={{ marginTop: 'auto', padding: '10px 8px 0', borderTop: '1px solid var(--border-subtle)', display: 'flex', flexDirection: 'column', gap: 6 }}>
            <div style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)', overflowWrap: 'anywhere' }}>{email}</div>
            <div style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>Taskeni · Version {getCurrentVersion()}</div>
            <div style={{ display: 'flex', gap: 10 }}>
              <Link href="/home" style={{ font: 'var(--type-meta)', color: 'var(--text-secondary)' }}>Open app</Link>
              <button type="button" onClick={() => signOut().then(() => window.location.assign('/signin'))} style={{ padding: 0, border: 0, background: 'none', font: 'var(--type-meta)', color: 'var(--text-secondary)', cursor: 'pointer', textDecoration: 'underline' }}>Sign out</button>
            </div>
          </div>
        </aside>
        <main style={{ flex: 1, minWidth: 0, padding: '24px clamp(16px, 3vw, 36px) 48px' }}>
          <div className="tk-admin-top">
            <DS.Button variant="secondary" size="sm" iconLeft="list" aria-expanded={menuOpen} onClick={() => setMenuOpen((x) => !x)}>Menu</DS.Button>
          </div>
          <div style={{ maxWidth: 1180, margin: '0 auto' }}>
            <Component rest={path.slice(1)} />
          </div>
        </main>
      </div>
      <style>{`
        .tk-admin-top { display: none; margin-bottom: 12px; }
        @media (max-width: 860px) {
          .tk-admin-top { display: block; }
          .tk-admin-side { position: fixed !important; z-index: 50; left: 0; top: 0; transform: translateX(-100%); visibility: hidden; transition: transform .2s ease, visibility .2s; box-shadow: var(--shadow-lg); }
          .tk-admin-side[data-open] { transform: none; visibility: visible; }
        }
        /* On a phone the columns keep a readable width and the table scrolls sideways, instead of breaking names and emails every few letters. */
        @media (max-width: 640px) { .tk-admin-table { min-width: calc(var(--cols) * 136px); } .tk-admin-table td { overflow-wrap: normal !important; } }
      `}</style>
    </NavContext.Provider>
  );
}

function NotFound() {
  return (
    <div style={{ padding: 24 }}>
      <h1 style={{ font: 'var(--weight-semibold) var(--text-xl)/1.2 var(--font-core)' }}>Not found</h1>
      <AdminLink to="/admin">Back to the dashboard</AdminLink>
    </div>
  );
}
