const { Icon, IconButton, Button, Tabs, ViewSwitcher, BoardColumn, TaskCard, AvatarGroup, Avatar, Tag, ProgressBar, EmptyState, SkeletonCard, Popover, Checkbox, Toast, ToastStack } = window.TaskeniDesignSystem_32148e;

const BOARD = [
  { id: 'backlog', title: 'Backlog', accent: 'var(--sage-400)', tasks: [
    { id: 'TSK-301', title: 'Audit color contrast across the task detail pane', labels: [{ label: 'Design', tone: 'blue' }], priority: 'low', comments: 1 },
    { id: 'TSK-297', title: 'Spike: offline queue for mobile task edits', labels: [{ label: 'Backend', tone: 'leaf' }], priority: 'medium', assignees: [TEAM.amara] },
    { id: 'TSK-288', title: 'Write the changelog entry for board filters', labels: [{ label: 'Growth', tone: 'amber' }], assignees: [TEAM.marco] },
  ] },
  { id: 'todo', title: 'To do', accent: 'var(--data-4)', tasks: [
    { id: 'TSK-231', title: 'Q4 launch email sequence', labels: [{ label: 'Growth', tone: 'amber' }], priority: 'medium', due: 'Oct 3', dueStatus: 'later', recurrence: 'Weekly', assignees: [TEAM.marco] },
    { id: 'TSK-244', title: 'Add keyboard shortcuts to the board view', labels: [{ label: 'Frontend', tone: 'blue' }], priority: 'medium', checklist: '0/4', assignees: [TEAM.amara, TEAM.priya] },
    { id: 'TSK-252', title: 'Component audit: which chips are still hand-rolled?', labels: [{ label: 'Design', tone: 'blue' }], priority: 'low', comments: 2, assignees: [TEAM.jonas] },
  ] },
  { id: 'doing', title: 'In progress', accent: 'var(--data-2)', limit: 5, tasks: [
    { id: 'TSK-214', title: 'Rework the onboarding empty state', labels: [{ label: 'Design', tone: 'blue' }, { label: 'Frontend', tone: 'blue' }], priority: 'high', due: 'Sep 18', dueStatus: 'soon', comments: 4, checklist: '3/5', assignees: [TEAM.dana] },
    { id: 'TSK-188', title: 'Ship the payments retry job', labels: [{ label: 'Backend', tone: 'leaf' }], priority: 'urgent', due: 'Sep 12', dueStatus: 'overdue', attachments: 2, assignees: [TEAM.priya, TEAM.amara] },
    { id: 'TSK-263', title: 'Migrate the label picker to MultiSelect', labels: [{ label: 'Frontend', tone: 'blue' }], priority: 'medium', due: 'Sep 21', dueStatus: 'later', assignees: [TEAM.amara] },
  ] },
  { id: 'review', title: 'In review', accent: 'var(--data-5)', tasks: [
    { id: 'TSK-206', title: 'Landing page hero copy, second pass', labels: [{ label: 'Growth', tone: 'amber' }], priority: 'high', due: 'Today', dueStatus: 'today', comments: 7, assignees: [TEAM.marco, TEAM.dana] },
    { id: 'TSK-199', title: 'Drag-and-drop accessibility fallbacks', labels: [{ label: 'Frontend', tone: 'blue' }], priority: 'high', checklist: '4/4', assignees: [TEAM.priya] },
  ] },
  { id: 'done', title: 'Done', accent: 'var(--data-1)', tasks: [
    { id: 'TSK-176', title: 'Instrument the board drag events', labels: [{ label: 'Backend', tone: 'leaf' }], due: 'Sep 9', dueStatus: 'done', done: true, assignees: [TEAM.priya] },
    { id: 'TSK-170', title: 'Ship the new avatar tints', labels: [{ label: 'Design', tone: 'blue' }], due: 'Sep 8', dueStatus: 'done', done: true, assignees: [TEAM.jonas] },
  ] },
];

function BoardScreen({ onOpenTask, loading = false }) {
  const [view, setView] = React.useState('board');
  const [tab, setTab] = React.useState('all');
  const [toast, setToast] = React.useState(null);
  const [over] = React.useState(null);

  return (
    <React.Fragment>
      <TopBar title="Mobile redesign">
        <IconButton icon="sliders-horizontal" label="Board settings" variant="secondary" />
      </TopBar>

      <div style={{ padding: 'var(--pad-page-y) var(--pad-page-x) 0', flex: '0 0 auto' }}>
        <div style={{ display: 'flex', alignItems: 'flex-end', gap: 16, flexWrap: 'wrap' }}>
          <div style={{ flex: 1, minWidth: 260 }}>
            <div style={{ font: 'var(--type-eyebrow)', letterSpacing: 'var(--tracking-caps)', textTransform: 'uppercase', color: 'var(--text-tertiary)', marginBottom: 8 }}>Sprint 24 · Sep 8 – Sep 19</div>
            <h1 style={{ font: 'var(--type-title-lg)', letterSpacing: 'var(--tracking-display)' }}>Mobile redesign</h1>
          </div>
          <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
            <AvatarGroup members={Object.values(TEAM)} max={4} size="md" />
            <ViewSwitcher value={view} onChange={setView} />
            <Button variant="primary" iconLeft="plus" onClick={() => setToast({ tone: 'success', title: 'Task created in Backlog' })}>New task</Button>
          </div>
        </div>

        <div style={{ display: 'flex', gap: 28, margin: '24px 0 4px', flexWrap: 'wrap' }}>
          <Metric value="34" unit="Tasks" />
          <Metric value="18" unit="Done" />
          <Metric value="3" unit="Overdue" tone="var(--state-danger)" />
          <div style={{ minWidth: 220, alignSelf: 'flex-end', paddingBottom: 4 }}>
            <ProgressBar label="Sprint progress" value={18} max={34} showValue />
          </div>
        </div>

        <div style={{ display: 'flex', alignItems: 'center', gap: 14, marginTop: 14, borderBottom: '1px solid var(--border-subtle)' }}>
          <Tabs value={tab} onChange={setTab} items={[{ id: 'all', label: 'All tasks', count: 34 }, { id: 'mine', label: 'Assigned to me', count: 9 }, { id: 'due', label: 'Due this week', count: 6 }]} style={{ borderBottom: 'none' }} />
          <div style={{ flex: 1 }} />
          <div style={{ paddingBottom: 8, display: 'flex', gap: 6 }}>
            <Popover width={220} title="Filter" trigger={<Button variant="secondary" size="sm" iconLeft="funnel">Filter</Button>}>
              <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
                <Checkbox label="Only my tasks" size="sm" />
                <Checkbox label="Overdue" size="sm" />
                <Checkbox label="Has attachments" size="sm" />
              </div>
            </Popover>
            <Button variant="subtle" size="sm" iconRight="chevron-down">Group: Status</Button>
          </div>
        </div>
      </div>

      <div style={{ flex: 1, minHeight: 0, display: 'flex', gap: 'var(--gap-board-column)', padding: '16px var(--pad-page-x) 20px', overflowX: 'auto' }}>
        {BOARD.map((col) => (
          <BoardColumn
            key={col.id}
            title={col.title}
            count={col.tasks.length}
            limit={col.limit}
            accent={col.accent}
            isOver={over === col.id}
            onAdd={() => setToast({ tone: 'success', title: 'Task added to ' + col.title })}
          >
            {loading ? <React.Fragment><SkeletonCard /><SkeletonCard /></React.Fragment>
              : col.tasks.length === 0
                ? <EmptyState icon="columns-3" title="Nothing here yet" description="Drag a card over to get started." />
                : col.tasks.map((t) => (
                  <TaskCard key={t.id} {...t}
                    dragging={t.id === 'TSK-263'}
                    onClick={() => onOpenTask(t.id)} />
                ))}
          </BoardColumn>
        ))}
      </div>

      {toast ? (
        <ToastStack>
          <Toast tone={toast.tone} title={toast.title} onDismiss={() => setToast(null)}
            action={<Button variant="subtle" size="sm" onClick={() => setToast(null)}>Undo</Button>} />
        </ToastStack>
      ) : null}
    </React.Fragment>
  );
}

function Metric({ value, unit, tone }) {
  return (
    <div style={{ display: 'flex', alignItems: 'baseline', gap: 7 }}>
      <span style={{ font: 'var(--type-metric-sm)', letterSpacing: 'var(--tracking-display)', color: tone || 'var(--text-primary)' }}>{value}</span>
      <span style={{ font: 'var(--type-label)', color: 'var(--text-tertiary)' }}>{unit}</span>
    </div>
  );
}

Object.assign(window, { BoardScreen, BOARD, Metric });
