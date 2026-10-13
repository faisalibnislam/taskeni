const { Icon, IconButton, Button, SearchField, Tabs, ViewSwitcher, SideNav, Avatar, AvatarGroup, Tag, DropdownMenu } = window.TaskeniDesignSystem_32148e;

const TEAM = {
  priya: { name: 'Priya Raman', color: 'leaf', role: 'Engineering' },
  dana: { name: 'Dana Fisk', color: 'melon', role: 'Design' },
  marco: { name: 'Marco Ruiz', color: 'blue', role: 'Marketing' },
  amara: { name: 'Amara Cole', color: 'blue', role: 'Engineering' },
  jonas: { name: 'Jonas Weber', color: 'amber', role: 'Design' },
};
const TEAM_LIST = Object.entries(TEAM).map(([id, m]) => ({ id, ...m }));

function Wordmark({ size = 17 }) {
  return (
    <span style={{ display: 'inline-flex', alignItems: 'center', gap: 8 }}>
      <span style={{
        display: 'inline-flex', alignItems: 'center', justifyContent: 'center', width: 24, height: 24,
        borderRadius: 'var(--radius-md)', background: 'var(--accent-primary)', color: '#fff',
        font: 'var(--weight-medium) 13px/1 var(--font-display)',
      }}>T</span>
      <span style={{ font: 'var(--weight-medium) ' + size + 'px/1 var(--font-display)', letterSpacing: '-0.025em' }}>Taskeni</span>
    </span>
  );
}

function TopBar({ title, children, onOpenSearch }) {
  return (
    <header style={{
      display: 'flex', alignItems: 'center', gap: 12, height: 'var(--topbar-h)', flex: '0 0 auto',
      padding: '0 var(--pad-page-x)', background: 'var(--surface-default)',
      borderBottom: '1px solid var(--border-subtle)',
    }}>
      <div style={{ flex: 1, minWidth: 0, display: 'flex', alignItems: 'center', gap: 10 }}>
        <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>Ravel Labs</span>
        <Icon name="chevron-right" size={13} color="var(--sage-400)" />
        <span style={{ font: 'var(--weight-medium) var(--text-sm)/1 var(--font-core)' }}>{title}</span>
      </div>
      <div style={{ width: 280 }}><SearchField placeholder="Search tasks, people, files" shortcut="⌘K" onChange={() => {}} /></div>
      {children}
      <IconButton icon="bell" label="Notifications" variant="secondary" badge={3} />
      <Avatar {...TEAM.priya} size="md" />
    </header>
  );
}

function AppShell({ active, onNavigate, children }) {
  return (
    <div style={{ display: 'flex', height: '100%', minHeight: 0, background: 'var(--surface-page)' }}>
      <SideNav
        active={active}
        onSelect={onNavigate}
        brand={<Wordmark />}
        sections={[
          { title: 'Workspace', items: [
            { id: 'home', label: 'Home', icon: 'house' },
            { id: 'inbox', label: 'Inbox', icon: 'inbox', count: 5 },
            { id: 'my', label: 'My tasks', icon: 'circle-check', count: 9 },
          ] },
          { title: 'Boards', items: [
            { id: 'board', label: 'Mobile redesign', icon: 'columns-3', count: 34 },
            { id: 'api', label: 'Platform API', icon: 'columns-3', count: 21 },
            { id: 'mkt', label: 'Marketing Q4', icon: 'columns-3', count: 12 },
          ] },
        ]}
        footer={
          <div style={{ padding: '10px 6px', borderTop: '1px solid var(--border-subtle)' }}>
            <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
              <Icon name="users" size={16} color="var(--text-tertiary)" />
              <span style={{ flex: 1, font: 'var(--type-body-sm)', color: 'var(--text-secondary)' }}>Invite teammates</span>
            </div>
          </div>
        }
      />
      <main style={{ flex: 1, minWidth: 0, display: 'flex', flexDirection: 'column' }}>{children}</main>
    </div>
  );
}

Object.assign(window, { TEAM, TEAM_LIST, Wordmark, TopBar, AppShell });
