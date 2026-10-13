import React from 'react';
import { Icon } from '../icon/Icon.jsx';
import { Avatar } from '../people/Avatar.jsx';
import { AvatarGroup } from '../people/AvatarGroup.jsx';
import { Tag } from '../metadata/Tag.jsx';
import { PriorityBadge } from '../metadata/PriorityBadge.jsx';
import { DueDateBadge } from '../metadata/DueDateBadge.jsx';
import { RecurrenceIndicator } from '../metadata/RecurrenceIndicator.jsx';

/** Compact board card. Density matters — padding stays at --pad-card-compact. */
export function TaskCard({
  title, id, labels = [], priority, due, dueStatus = 'later', assignees = [],
  comments, attachments, checklist, recurrence, cover, dragging = false,
  selected = false, done = false, onClick, style = {},
}) {
  const [hover, setHover] = React.useState(false);
  const meta = [];
  if (comments) meta.push(['message-square', comments]);
  if (attachments) meta.push(['paperclip', attachments]);
  if (checklist) meta.push(['circle-check', checklist]);

  return (
    <article
      onClick={onClick}
      onMouseEnter={() => setHover(true)}
      onMouseLeave={() => setHover(false)}
      style={{
        background: 'var(--surface-default)',
        border: '1px solid ' + (selected ? 'var(--border-accent)' : 'var(--border-subtle)'),
        borderRadius: 'var(--radius-xl)',
        boxShadow: dragging ? 'var(--shadow-drag)' : hover ? 'var(--shadow-card)' : 'var(--shadow-xs)',
        transform: dragging ? 'rotate(-1.4deg)' : 'none',
        cursor: 'pointer', overflow: 'hidden',
        transition: 'var(--transition-surface), border-color var(--duration-fast) var(--ease-standard)',
        ...style,
      }}
    >
      {cover ? <div style={{ height: 76, background: cover, backgroundSize: 'cover', backgroundPosition: 'center' }} /> : null}
      <div style={{ padding: 'var(--pad-card-compact)' }}>
        {labels.length ? (
          <div style={{ display: 'flex', flexWrap: 'wrap', gap: 4, marginBottom: 8 }}>
            {labels.map((l) => <Tag key={l.label} tone={l.tone} size="sm">{l.label}</Tag>)}
          </div>
        ) : null}
        <div style={{
          font: 'var(--weight-regular) var(--text-sm)/1.42 var(--font-core)',
          color: done ? 'var(--text-tertiary)' : 'var(--text-primary)',
          textDecoration: done ? 'line-through' : 'none', textWrap: 'pretty',
        }}>{title}</div>
        {priority || due || recurrence ? (
          <div style={{ display: 'flex', flexWrap: 'wrap', alignItems: 'center', gap: 6, marginTop: 9 }}>
            {priority ? <PriorityBadge level={priority} variant="flag" size="sm" showLabel={false} /> : null}
            {due ? <DueDateBadge date={due} status={dueStatus} size="sm" /> : null}
            {recurrence ? <RecurrenceIndicator cadence={recurrence} size="sm" /> : null}
          </div>
        ) : null}
        <div style={{ display: 'flex', alignItems: 'center', gap: 10, marginTop: 10 }}>
          {id ? <span style={{ font: 'var(--type-mono)', color: 'var(--text-tertiary)' }}>{id}</span> : null}
          <div style={{ flex: 1 }} />
          {meta.map(([icon, n]) => (
            <span key={icon} style={{ display: 'inline-flex', alignItems: 'center', gap: 3, color: 'var(--text-tertiary)', font: 'var(--type-label-sm)' }}>
              <Icon name={icon} size={13} />{n}
            </span>
          ))}
          {assignees.length === 1
            ? <Avatar size="sm" name={assignees[0].name} src={assignees[0].src} color={assignees[0].color} />
            : assignees.length > 1
              ? <AvatarGroup members={assignees} size="sm" max={3} />
              : null}
        </div>
      </div>
    </article>
  );
}
