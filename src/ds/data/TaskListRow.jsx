import React from 'react';
import { Icon } from '../icon/Icon.jsx';
import { Checkbox } from '../forms/Checkbox.jsx';
import { Avatar } from '../people/Avatar.jsx';
import { Tag } from '../metadata/Tag.jsx';
import { PriorityBadge } from '../metadata/PriorityBadge.jsx';
import { DueDateBadge } from '../metadata/DueDateBadge.jsx';

/** A single row in the list view. Denser than a board card; one line, right-aligned metadata. Task keys aren't shown. */
export function TaskListRow({
  title, done = false, priority, labels = [], due, dueStatus = 'later',
  assignee, subtasks, parent, selected = false, indent = 0, vote = null, grip = false, onToggle, onClick, style = {},
}) {
  const [hover, setHover] = React.useState(false);
  return (
    <div
      className="tk-lrow"
      onClick={onClick}
      onMouseEnter={() => setHover(true)}
      onMouseLeave={() => setHover(false)}
      style={{
        display: 'flex', alignItems: 'center', gap: 12,
        padding: '0 12px 0 ' + ((grip ? 12 : 16) + indent * 22) + 'px', height: 'var(--tk-row-h, 44px)',
        background: selected ? 'var(--surface-accent-subtle)' : hover ? 'var(--surface-hover)' : 'transparent',
        borderBottom: '1px solid var(--border-subtle)', cursor: 'pointer',
        transition: 'background-color var(--duration-fast) var(--ease-standard)', ...style,
      }}
    >
      {/* Only where a row can really be dragged (a board's List view in list order). */}
      {grip ? (
        <span className="tk-lrow-grip" style={{ opacity: hover ? 1 : 0.4, transition: 'opacity var(--duration-fast) var(--ease-standard)', display: 'flex', margin: '0 -4px', cursor: 'grab' }}>
          <Icon name="grip-vertical" size={14} color="var(--sage-500)" />
        </span>
      ) : null}
      <Checkbox checked={done} onChange={onToggle} size="sm" ariaLabel={'Mark complete: ' + title} />
      {/* The dot keeps its place when there's no priority, so every title starts on the same line. */}
      <span style={{ display: 'inline-flex', justifyContent: 'center', width: 8, flex: '0 0 auto' }}>
        {priority ? <PriorityBadge level={priority} variant="dot" showLabel={false} /> : null}
      </span>
      <span style={{ flex: 1, minWidth: 0, display: 'flex', alignItems: 'baseline', gap: 8 }}>
        <span style={{
          flex: '0 1 auto', minWidth: 0, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap',
          font: 'var(--type-body-sm)',
          color: done ? 'var(--text-tertiary)' : 'var(--text-primary)',
          textDecoration: done ? 'line-through' : 'none',
        }}>{title}</span>
        {/* A subtask names its parent ("in Launch plan"); it gives way to the title first. */}
        {parent ? (
          <span style={{ flex: '0 3 auto', minWidth: 0, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap', font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{parent}</span>
        ) : null}
      </span>
      <span className="tk-lrow-tags">{subtasks ? (
        <span style={{ display: 'inline-flex', alignItems: 'center', gap: 3, font: 'var(--type-label-sm)', color: 'var(--text-tertiary)' }}>
          <Icon name="circle-check" size={13} />{subtasks}
        </span>
      ) : null}{labels.slice(0, 2).map((l) => <Tag key={l.label} tone={l.tone} size="sm">{l.label}</Tag>)}</span>
      {/* Boards with Votes on: { count, mine, label, onToggle }. */}
      {vote ? (
        <button
          type="button" aria-pressed={vote.mine} aria-label={vote.label} title={vote.label}
          onClick={(e) => { e.stopPropagation(); if (vote.onToggle) vote.onToggle(); }}
          style={{
            display: 'inline-flex', alignItems: 'center', gap: 4, height: 24, padding: '0 8px',
            border: '1px solid ' + (vote.mine ? 'var(--border-strong)' : 'transparent'), borderRadius: 'var(--radius-md)',
            background: vote.mine ? 'var(--surface-muted)' : 'transparent', cursor: 'pointer',
            color: vote.mine ? 'var(--text-primary)' : 'var(--text-tertiary)', font: 'var(--type-label-sm)',
          }}
        >
          <Icon name="thumbs-up" size={13} />{vote.count || ''}
        </button>
      ) : null}
      {/* On a wide row dates share a column (features.css), so they line up down the list. */}
      <span className="tk-lrow-due" data-empty={due ? undefined : ''}>{due ? <DueDateBadge date={due} status={dueStatus} size="sm" style={{ padding: '0 7px' }} /> : null}</span>
      {assignee ? <Avatar name={assignee.name} src={assignee.src} color={assignee.color} size="sm" /> : <span style={{ width: 24 }} />}
    </div>
  );
}
