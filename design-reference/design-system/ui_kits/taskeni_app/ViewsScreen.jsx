const { Icon, IconButton, Button, DataTable, TaskListRow, CalendarCell, Avatar, Tag, PriorityBadge, DueDateBadge, ViewSwitcher, Tabs, EmptyState, PermissionMessage, CommandSearch } = window.TaskeniDesignSystem_32148e;

/** List, table and calendar views — the other three things ViewSwitcher switches to. */
function ViewsScreen({ view, onView }) {
  const rows = [
    { id: 'TSK-214', title: 'Rework the onboarding empty state', status: 'In progress', owner: TEAM.dana, priority: 'high', due: 'Sep 18', dueStatus: 'soon', points: 5 },
    { id: 'TSK-188', title: 'Ship the payments retry job', status: 'In progress', owner: TEAM.priya, priority: 'urgent', due: 'Sep 12', dueStatus: 'overdue', points: 8 },
    { id: 'TSK-206', title: 'Landing page hero copy, second pass', status: 'In review', owner: TEAM.marco, priority: 'high', due: 'Today', dueStatus: 'today', points: 2 },
    { id: 'TSK-231', title: 'Q4 launch email sequence', status: 'To do', owner: TEAM.marco, priority: 'medium', due: 'Oct 3', dueStatus: 'later', points: 3 },
    { id: 'TSK-176', title: 'Instrument the board drag events', status: 'Done', owner: TEAM.priya, priority: 'low', due: 'Sep 9', dueStatus: 'done', points: 3 },
  ];
  const cols = [
    { key: 'id', label: 'Key', width: 92, render: (r) => <span style={{ font: 'var(--type-mono)', color: 'var(--text-tertiary)' }}>{r.id}</span> },
    { key: 'title', label: 'Task', sortable: true },
    { key: 'status', label: 'Status', width: 120, render: (r) => <Tag size="sm" dot tone={r.status === 'Done' ? 'leaf' : r.status === 'To do' ? 'gray' : r.status === 'In review' ? 'amber' : 'blue'}>{r.status}</Tag> },
    { key: 'priority', label: 'Priority', width: 110, render: (r) => <PriorityBadge level={r.priority} size="sm" /> },
    { key: 'due', label: 'Due', width: 112, sortable: true, render: (r) => <DueDateBadge date={r.due} status={r.dueStatus} size="sm" /> },
    { key: 'points', label: 'Pts', width: 56, align: 'right' },
    { key: 'owner', label: 'Owner', width: 70, align: 'right', render: (r) => <Avatar {...r.owner} size="sm" /> },
  ];

  const week = [
    { day: 14, weekday: 'Mon', events: [{ title: 'Sprint planning', tone: 'blue', time: '9a' }, { title: 'Copy review', tone: 'melon' }] },
    { day: 15, weekday: 'Tue', events: [{ title: 'API freeze', tone: 'leaf' }] },
    { day: 16, weekday: 'Wed', today: true, events: [{ title: 'Hero copy due', tone: 'melon', time: '10a' }, { title: 'Design critique', tone: 'blue' }, { title: 'Standup notes', tone: 'gray', done: true }], overflow: 2 },
    { day: 17, weekday: 'Thu', events: [{ title: 'Q4 email draft', tone: 'melon' }] },
    { day: 18, weekday: 'Fri', selected: true, events: [{ title: 'Empty state handoff', tone: 'blue' }, { title: 'Retro', tone: 'blue', time: '4p' }] },
    { day: 19, weekday: 'Sat', outside: true, events: [] },
    { day: 20, weekday: 'Sun', outside: true, events: [] },
  ];

  return (
    <React.Fragment>
      <TopBar title="Mobile redesign" />
      <div style={{ flex: 1, minHeight: 0, overflowY: 'auto', padding: 'var(--pad-page-y) var(--pad-page-x) 48px' }}>
        <div style={{ display: 'flex', alignItems: 'flex-end', gap: 16, marginBottom: 24, flexWrap: 'wrap' }}>
          <h1 style={{ flex: 1, minWidth: 220, font: 'var(--type-title-lg)', letterSpacing: 'var(--tracking-display)' }}>Mobile redesign</h1>
          <ViewSwitcher value={view} onChange={onView} />
        </div>

        {view === 'list' ? (
          <div style={{ background: 'var(--surface-default)', border: '1px solid var(--border-subtle)', borderRadius: 'var(--radius-2xl)', overflow: 'hidden', boxShadow: 'var(--shadow-xs)' }}>
            <div style={{ padding: '10px 14px', background: 'var(--surface-subtle)', borderBottom: '1px solid var(--border-subtle)', font: 'var(--type-label)', color: 'var(--text-tertiary)' }}>In progress · 3</div>
            <TaskListRow id="TSK-214" title="Rework the onboarding empty state" priority="high" labels={[{ label: 'Design', tone: 'blue' }]} due="Sep 18" dueStatus="soon" assignee={TEAM.dana} subtasks="3/5" />
            <TaskListRow id="TSK-215" title="Draft copy for the first-run prompt" indent={1} priority="medium" assignee={TEAM.dana} />
            <TaskListRow id="TSK-216" title="Design the sample column" indent={1} done priority="low" assignee={TEAM.jonas} />
            <TaskListRow id="TSK-188" title="Ship the payments retry job" priority="urgent" labels={[{ label: 'Backend', tone: 'leaf' }]} due="Sep 12" dueStatus="overdue" assignee={TEAM.priya} />
            <TaskListRow id="TSK-263" title="Migrate the label picker to MultiSelect" priority="medium" labels={[{ label: 'Frontend', tone: 'blue' }]} due="Sep 21" dueStatus="later" assignee={TEAM.amara} />
            <div style={{ padding: '10px 14px', background: 'var(--surface-subtle)', borderTop: '1px solid var(--border-subtle)', borderBottom: '1px solid var(--border-subtle)', font: 'var(--type-label)', color: 'var(--text-tertiary)' }}>Done · 2</div>
            <TaskListRow id="TSK-176" title="Instrument the board drag events" done priority="low" due="Sep 9" dueStatus="done" assignee={TEAM.priya} />
            <TaskListRow id="TSK-170" title="Ship the new avatar tints" done due="Sep 8" dueStatus="done" assignee={TEAM.jonas} />
          </div>
        ) : view === 'table' ? (
          <DataTable columns={cols} rows={rows} sort={{ key: 'due', dir: 'asc' }} selectable selected={['TSK-188']} onRowClick={() => {}}
            empty={<EmptyState icon="table-2" title="Nothing matches those filters" />} />
        ) : (
          <div>
            <div style={{ display: 'grid', gridTemplateColumns: 'repeat(7,1fr)', gap: 8 }}>
              {week.map((d) => <CalendarCell key={d.day} {...d} style={{ minHeight: 150 }} />)}
            </div>
          </div>
        )}
      </div>
    </React.Fragment>
  );
}

Object.assign(window, { ViewsScreen });
