const { Icon, IconButton, Button, Tabs, Avatar, AvatarGroup, Tag, PriorityBadge, DueDateBadge, RecurrenceIndicator, PropertyRow, EditableDescription, Checklist, CommentThread, AttachmentTile, FilePreviewOverlay, Popover, DatePicker, MemberPicker, DropdownMenu, Dialog, Drawer, ProgressRing } = window.TaskeniDesignSystem_32148e;

const TASK = {
  id: 'TSK-214',
  title: 'Rework the onboarding empty state',
  description: 'New workspaces land on an empty board with no prompt, and 41% never create a first task. Add a first-run prompt in the leftmost column, one sample card that explains the drag interaction, and a dismissible tip in the page header.\n\nKeep the board density unchanged — the prompt replaces the empty column body, it does not push cards down.',
};

function TaskDetailScreen({ onBack }) {
  const [tab, setTab] = React.useState('overview');
  const [draft, setDraft] = React.useState('');
  const [preview, setPreview] = React.useState(false);
  const [confirm, setConfirm] = React.useState(false);
  const [items, setItems] = React.useState([
    { id: 1, label: 'Audit the three entry points', done: true },
    { id: 2, label: 'Draft copy for the first-run prompt', done: true },
    { id: 3, label: 'Design the sample column', done: true },
    { id: 4, label: 'Engineering review', done: false, assignee: 'Priya' },
    { id: 5, label: 'Ship behind a flag', done: false },
  ]);
  const toggle = (id) => setItems((s) => s.map((i) => (i.id === id ? { ...i, done: !i.done } : i)));

  return (
    <React.Fragment>
      <TopBar title="Mobile redesign" />
      <div style={{ flex: 1, minHeight: 0, display: 'flex', overflow: 'hidden' }}>

        <div style={{ flex: 1, minWidth: 0, overflowY: 'auto', padding: 'var(--pad-page-y) var(--pad-page-x) 48px' }}>
          <div style={{ maxWidth: 720 }}>
            <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginBottom: 18 }}>
              <Button variant="subtle" size="sm" iconLeft="arrow-left" onClick={onBack}>Board</Button>
              <span style={{ font: 'var(--type-mono)', color: 'var(--text-tertiary)' }}>{TASK.id}</span>
              <div style={{ flex: 1 }} />
              <Button variant="secondary" size="sm" iconLeft="link">Copy link</Button>
              <DropdownMenu align="end" trigger={<IconButton icon="ellipsis" label="Task actions" variant="secondary" size="sm" />} items={[
                { label: 'Rename', icon: 'pencil', shortcut: 'R' },
                { label: 'Duplicate', icon: 'copy', shortcut: '⌘D' },
                { separator: true },
                { label: 'Move to board', icon: 'arrow-right' },
                { separator: true },
                { label: 'Delete task', icon: 'trash', tone: 'danger', onSelect: () => setConfirm(true) },
              ]} />
            </div>

            <h1 style={{ font: 'var(--type-h1)', letterSpacing: 'var(--tracking-tight)', textWrap: 'pretty', marginBottom: 6 }}>{TASK.title}</h1>
            <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginBottom: 26, font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>
              <Avatar {...TEAM.dana} size="xs" /> Dana Fisk opened this on Sep 2 · updated 41 minutes ago
            </div>

            <Tabs value={tab} onChange={setTab} items={[{ id: 'overview', label: 'Overview' }, { id: 'activity', label: 'Activity', count: 12 }, { id: 'files', label: 'Files', count: 3 }]} style={{ marginBottom: 22 }} />

            {tab === 'overview' ? (
              <React.Fragment>
                <EditableDescription value={TASK.description} />

                <div style={{ marginTop: 32 }}>
                  <Checklist title="Acceptance criteria" items={items} onToggle={toggle} />
                </div>

                <div style={{ marginTop: 32 }}>
                  <div style={{ font: 'var(--type-label)', color: 'var(--text-secondary)', marginBottom: 10 }}>Files</div>
                  <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
                    <AttachmentTile kind="figma" name="Onboarding v4.fig" meta="Figma · Updated 2 hours ago" onOpen={() => setPreview(true)} onRemove={() => {}} />
                    <AttachmentTile kind="image" name="empty-state-final.png" meta="PNG · 1.2 MB · Dana Fisk" onOpen={() => setPreview(true)} />
                    <AttachmentTile kind="sheet" name="first-week-drop-off.csv" meta="CSV · 48 KB · Marco Ruiz" />
                  </div>
                </div>

                <div style={{ marginTop: 36, paddingTop: 26, borderTop: '1px solid var(--border-subtle)' }}>
                  <div style={{ font: 'var(--type-label)', color: 'var(--text-secondary)', marginBottom: 16 }}>Comments</div>
                  <CommentThread
                    currentUser={TEAM.priya}
                    value={draft}
                    onChange={setDraft}
                    onSubmit={() => setDraft('')}
                    comments={[
                      { id: 1, author: TEAM.dana, time: '2 hours ago', body: 'Draft is up in Figma. @Priya can you check the copy length at 360px? The second line wraps on the small Android frame.', mentions: ['@Priya'] },
                      { id: 2, author: TEAM.priya, time: '41 minutes ago', body: 'Confirmed — it wraps. I shortened it to "Drag a card here to start" and it holds at 320px.', edited: true },
                      { id: 3, author: TEAM.marco, time: '12 minutes ago', body: 'Once this ships I will add it to the Q4 changelog.' },
                    ]}
                  />
                </div>
              </React.Fragment>
            ) : tab === 'files' ? (
              <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
                <AttachmentTile kind="figma" name="Onboarding v4.fig" meta="Figma · Updated 2 hours ago" onOpen={() => setPreview(true)} />
                <AttachmentTile kind="image" name="empty-state-final.png" meta="PNG · 1.2 MB · Dana Fisk" onOpen={() => setPreview(true)} />
                <AttachmentTile kind="sheet" name="first-week-drop-off.csv" uploading={62} />
              </div>
            ) : (
              <div style={{ display: 'flex', flexDirection: 'column', gap: 16 }}>
                {[['moved this from To do to In progress', TEAM.dana, 'Sep 14'],
                  ['set the priority to High', TEAM.dana, 'Sep 14'],
                  ['added Priya Raman as an assignee', TEAM.marco, 'Sep 12'],
                  ['attached empty-state-final.png', TEAM.dana, 'Sep 11'],
                  ['created this task', TEAM.dana, 'Sep 2']].map(([what, who, when], i) => (
                  <div key={i} style={{ display: 'flex', alignItems: 'center', gap: 9, font: 'var(--type-body-sm)', color: 'var(--text-secondary)' }}>
                    <Avatar {...who} size="sm" />
                    <span><strong style={{ font: 'var(--weight-medium) var(--text-sm)/1.5 var(--font-core)', color: 'var(--text-primary)' }}>{who.name}</strong> {what}</span>
                    <div style={{ flex: 1 }} />
                    <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{when}</span>
                  </div>
                ))}
              </div>
            )}
          </div>
        </div>

        <aside style={{ width: 320, flex: '0 0 auto', overflowY: 'auto', padding: 'var(--pad-page-y) 24px 40px', background: 'var(--surface-default)', borderLeft: '1px solid var(--border-subtle)' }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 10, marginBottom: 20 }}>
            <ProgressRing value={3} max={5} size={34} />
            <div>
              <div style={{ font: 'var(--weight-medium) var(--text-sm)/1.3 var(--font-core)' }}>In progress</div>
              <div style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>3 of 5 criteria met</div>
            </div>
          </div>

          <PropertyRow icon="user" label="Assignee">
            <Avatar {...TEAM.dana} size="sm" /> Dana Fisk
          </PropertyRow>
          <PropertyRow icon="users" label="Reviewers">
            <Avatar {...TEAM.priya} size="sm" /> <Avatar {...TEAM.jonas} size="sm" />
            <span style={{ color: 'var(--text-tertiary)' }}>+ Add</span>
          </PropertyRow>
          <PropertyRow icon="flag" label="Priority"><PriorityBadge level="high" /></PropertyRow>
          <PropertyRow icon="calendar" label="Due">
            <Popover align="end" width={292} trigger={<DueDateBadge date="Sep 18, 2026" status="soon" />}>
              <DatePicker year={2026} month={8} selected={18} today={16} onSelect={() => {}} />
            </Popover>
          </PropertyRow>
          <PropertyRow icon="repeat" label="Repeats"><RecurrenceIndicator cadence="Does not repeat" showLabel /></PropertyRow>
          <PropertyRow icon="tag" label="Labels">
            <Tag tone="blue" dot>Design</Tag><Tag tone="blue" dot>Frontend</Tag>
            <span style={{ color: 'var(--text-tertiary)' }}>+ Add</span>
          </PropertyRow>
          <PropertyRow icon="columns-3" label="Board" interactive={false}>Mobile redesign</PropertyRow>
          <PropertyRow icon="clock" label="Created" interactive={false}>
            <span style={{ color: 'var(--text-tertiary)' }}>Sep 2, 2026</span>
          </PropertyRow>

          <div style={{ marginTop: 22, paddingTop: 18, borderTop: '1px solid var(--border-subtle)', display: 'flex', flexDirection: 'column', gap: 8 }}>
            <Button variant="primary" fullWidth iconLeft="circle-check">Mark complete</Button>
            <Button variant="subtle" fullWidth iconLeft="trash" onClick={() => setConfirm(true)}>Delete task</Button>
          </div>
        </aside>
      </div>

      <FilePreviewOverlay
        open={preview}
        name="empty-state-final.png"
        meta="PNG · 1.2 MB · Added by Dana Fisk"
        index={2} total={3}
        onClose={() => setPreview(false)}
      >
        <div style={{ padding: 40, textAlign: 'center' }}>Image preview placeholder — drop the real asset here.</div>
      </FilePreviewOverlay>

      <Dialog
        open={confirm}
        tone="danger"
        onClose={() => setConfirm(false)}
        title="Delete this task?"
        description="TSK-214 will be removed from Mobile redesign for everyone on the team. Comments and files go with it."
        footer={<React.Fragment>
          <Button variant="subtle" onClick={() => setConfirm(false)}>Cancel</Button>
          <Button variant="destructive" onClick={() => setConfirm(false)}>Delete task</Button>
        </React.Fragment>}
      />
    </React.Fragment>
  );
}

Object.assign(window, { TaskDetailScreen, TASK });
