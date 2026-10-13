const { Icon, IconButton, Button, Avatar, AvatarGroup, Tag, PriorityBadge, DueDateBadge, MobileNav, TaskCard, SegmentedControl, ProgressBar, SearchField } = window.TaskeniDesignSystem_32148e;

/** Mobile "My day" screen. 390×844 frame, floating translucent nav pinned to the bottom. */
function MobileScreen() {
  const [nav, setNav] = React.useState('home');
  const [filter, setFilter] = React.useState('today');

  const tasks = [
    { id: 'TSK-188', title: 'Ship the payments retry job', labels: [{ label: 'Backend', tone: 'leaf' }], priority: 'urgent', due: 'Sep 12', dueStatus: 'overdue', attachments: 2, assignees: [TEAM.priya] },
    { id: 'TSK-214', title: 'Rework the onboarding empty state', labels: [{ label: 'Design', tone: 'blue' }], priority: 'high', due: 'Today', dueStatus: 'today', comments: 4, checklist: '3/5', assignees: [TEAM.dana] },
    { id: 'TSK-199', title: 'Drag-and-drop accessibility fallbacks', labels: [{ label: 'Frontend', tone: 'blue' }], priority: 'high', checklist: '4/4', assignees: [TEAM.priya] },
    { id: 'TSK-231', title: 'Q4 launch email sequence', labels: [{ label: 'Growth', tone: 'amber' }], priority: 'medium', recurrence: 'Weekly', assignees: [TEAM.marco] },
  ];

  return (
    <div style={{
      position: 'relative', width: 390, height: 844, flex: '0 0 auto', overflow: 'hidden',
      background: 'var(--surface-page)', borderRadius: 36, boxShadow: 'var(--shadow-dialog)',
      border: '1px solid var(--border-subtle)',
    }}>
      {/* status bar */}
      <div style={{ display: 'flex', alignItems: 'center', height: 44, padding: '0 26px', font: 'var(--weight-medium) var(--text-sm)/1 var(--font-core)' }}>
        <span>9:41</span><div style={{ flex: 1 }} />
        <span style={{ display: 'flex', gap: 5, color: 'var(--text-primary)' }}>
          <Icon name="arrow-up-right" size={13} /><Icon name="circle-check" size={13} />
        </span>
      </div>

      <div style={{ height: 'calc(100% - 44px)', overflowY: 'auto', padding: '4px var(--pad-page-x-mobile) 110px' }}>
        <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginBottom: 22 }}>
          <span style={{
            display: 'inline-flex', alignItems: 'center', justifyContent: 'center', width: 34, height: 34,
            borderRadius: 'var(--radius-lg)', background: 'var(--accent-primary)', color: '#fff',
            font: 'var(--weight-medium) 16px/1 var(--font-display)',
          }}>T</span>
          <div style={{ flex: 1 }} />
          <IconButton icon="search" label="Search" variant="secondary" size="lg" />
          <IconButton icon="bell" label="Notifications" variant="secondary" size="lg" badge={3} />
          <Avatar {...TEAM.priya} size="lg" />
        </div>

        <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginBottom: 4 }}>
          <div style={{ flex: 1 }} />
          <IconButton icon="star" label="Favorite" size="sm" />
          <IconButton icon="ellipsis" label="More" size="sm" />
        </div>
        <h1 style={{ font: 'var(--type-title-xl)', letterSpacing: 'var(--tracking-display)', marginBottom: 20 }}>My day</h1>

        <div style={{ display: 'flex', gap: 22, marginBottom: 22 }}>
          <Stat value="9" unit="Assigned" />
          <Stat value="3" unit="Due today" />
          <Stat value="1" unit="Overdue" tone="var(--state-danger)" />
        </div>

        <div style={{
          padding: 'var(--pad-card-roomy)', borderRadius: 'var(--radius-3xl)',
          background: 'var(--gradient-featured)', color: '#fff', marginBottom: 20,
        }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginBottom: 14 }}>
            <span style={{ font: 'var(--type-label)', color: 'rgba(255,255,255,.82)' }}>Sprint 24</span>
            <div style={{ flex: 1 }} />
            <Icon name="calendar" size={15} color="rgba(255,255,255,.82)" />
            <Icon name="maximize-2" size={15} color="rgba(255,255,255,.82)" />
          </div>
          <div style={{ display: 'flex', alignItems: 'baseline', gap: 8, marginBottom: 14 }}>
            <span style={{ font: 'var(--type-metric)', letterSpacing: 'var(--tracking-display)' }}>18</span>
            <span style={{ font: 'var(--type-label)', color: 'rgba(255,255,255,.82)' }}>of 34 done</span>
          </div>
          <div style={{ height: 5, borderRadius: 'var(--radius-pill)', background: 'rgba(255,255,255,.28)' }}>
            <div style={{ width: '53%', height: '100%', borderRadius: 'var(--radius-pill)', background: '#fff' }} />
          </div>
          <div style={{ display: 'flex', justifyContent: 'space-between', marginTop: 10, font: 'var(--type-label-sm)', color: 'rgba(255,255,255,.82)' }}>
            <span>Sep 8</span><span>4 days left</span><span>Sep 19</span>
          </div>
        </div>

        <SegmentedControl value={filter} onChange={setFilter} fullWidth
          options={[{ value: 'today', label: 'Today' }, { value: 'week', label: 'This week' }, { value: 'all', label: 'All' }]}
          style={{ marginBottom: 16 }} />

        <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
          {tasks.map((t) => <TaskCard key={t.id} {...t} />)}
        </div>
      </div>

      <div style={{ position: 'absolute', left: 0, right: 0, bottom: 20, display: 'flex', justifyContent: 'center' }}>
        <MobileNav active={nav} onSelect={setNav} items={[
          { id: 'home', label: 'My day', icon: 'house' },
          { id: 'board', label: 'Boards', icon: 'columns-3' },
          { id: 'cal', label: 'Calendar', icon: 'calendar' },
          { id: 'inbox', label: 'Inbox', icon: 'inbox', badge: true },
          { id: 'me', label: 'Profile', icon: 'user' },
        ]} />
      </div>
    </div>
  );
}

function Stat({ value, unit, tone }) {
  return (
    <div style={{ display: 'flex', alignItems: 'baseline', gap: 6 }}>
      <span style={{ font: 'var(--type-metric-sm)', letterSpacing: 'var(--tracking-display)', color: tone || 'var(--text-primary)' }}>{value}</span>
      <span style={{ font: 'var(--type-label-sm)', color: 'var(--text-tertiary)' }}>{unit}</span>
    </div>
  );
}

Object.assign(window, { MobileScreen });
