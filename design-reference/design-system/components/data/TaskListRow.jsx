import React from 'react';
import { Icon } from '../icon/Icon.jsx';
import { Checkbox } from '../forms/Checkbox.jsx';
import { Avatar } from '../people/Avatar.jsx';
import { Tag } from '../metadata/Tag.jsx';
import { PriorityBadge } from '../metadata/PriorityBadge.jsx';
import { DueDateBadge } from '../metadata/DueDateBadge.jsx';

/** A single row in the list view. Denser than a board card; one line, right-aligned metadata. */
export function TaskListRow({
  title, id, done = false, priority, labels = [], due, dueStatus = 'later',
  assignee, subtasks, selected = false, indent = 0, onToggle, onClick, style = {},
}) {
  const [hover, setHover] = React.useState(false);
  return (
    <div
      onClick={onClick}
      onMouseEnter={() => setHover(true)}
      onMouseLeave={() => setHover(false)}
      style={{
        display: 'flex', alignItems: 'center', gap: 10,
        padding: '0 12px 0 ' + (12 + indent * 22) + 'px', height: 44,
        background: selected ? 'var(--surface-accent-subtle)' : hover ? 'var(--surface-hover)' : 'transparent',
        borderBottom: '1px solid var(--border-subtle)', cursor: 'pointer',
        transition: 'background-color var(--duration-fast) var(--ease-standard)', ...style,
      }}
    >
      <span style={{ opacity: hover ? 1 : 0.28, transition: 'opacity var(--duration-fast) var(--ease-standard)', display: 'flex' }}>
        <Icon name="grip-vertical" size={14} color="var(--sage-400)" />
      </span>
      <Checkbox checked={done} onChange={onToggle} size="sm" />
      {priority ? <PriorityBadge level={priority} variant="dot" showLabel={false} /> : null}
      <span style={{
        flex: 1, minWidth: 0, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap',
        font: 'var(--type-body-sm)',
        color: done ? 'var(--text-tertiary)' : 'var(--text-primary)',
        textDecoration: done ? 'line-through' : 'none',
      }}>{title}</span>
      {subtasks ? (
        <span style={{ display: 'inline-flex', alignItems: 'center', gap: 3, font: 'var(--type-label-sm)', color: 'var(--text-tertiary)' }}>
          <Icon name="circle-check" size={13} />{subtasks}
        </span>
      ) : null}
      {labels.slice(0, 2).map((l) => <Tag key={l.label} tone={l.tone} size="sm">{l.label}</Tag>)}
      {due ? <DueDateBadge date={due} status={dueStatus} size="sm" /> : null}
      {id ? <span style={{ font: 'var(--type-mono)', color: 'var(--text-tertiary)', width: 58, textAlign: 'right' }}>{id}</span> : null}
      {assignee ? <Avatar name={assignee.name} src={assignee.src} color={assignee.color} size="sm" /> : <span style={{ width: 24 }} />}
    </div>
  );
}
