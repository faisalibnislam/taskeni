import React from 'react';
import { Icon } from '../icon/Icon.jsx';
import { Avatar } from '../people/Avatar.jsx';
import { AvatarGroup } from '../people/AvatarGroup.jsx';
import { Tag } from '../metadata/Tag.jsx';
import { PriorityBadge } from '../metadata/PriorityBadge.jsx';
import { DueDateBadge } from '../metadata/DueDateBadge.jsx';
import { RecurrenceIndicator } from '../metadata/RecurrenceIndicator.jsx';

/**
 * Compact board card. Density matters — padding stays at --pad-card-compact. Task keys (TSK-12) aren't shown on cards.
 * `chips`: quiet status notes ({ icon, text, title }), such as "9d in Review". `faded`: nobody has
 * touched the task for a while, so the card steps back (a muted surface and secondary text, still AA).
 * `vote`: boards with Votes on show a vote button and count ({ count, mine, label, onToggle }).
 */
export function TaskCard({
  title, labels = [], priority, due, dueStatus = 'later', assignees = [],
  comments, attachments, checklist, recurrence, cover, dragging = false,
  selected = false, done = false, chips = [], faded = false, vote = null, onClick, style = {},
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
      data-faded={faded ? '' : undefined}
      style={{
        background: faded ? 'var(--surface-subtle)' : 'var(--surface-default)',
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
          color: done ? 'var(--text-tertiary)' : faded ? 'var(--text-secondary)' : 'var(--text-primary)',
          textDecoration: done ? 'line-through' : 'none', textWrap: 'pretty',
        }}>{title}</div>
        {/* One line: status on the left, counts and people on the right. It wraps when it has to. */}
        {priority || due || recurrence || chips.length || meta.length || assignees.length || vote ? (
          <div style={{ display: 'flex', flexWrap: 'wrap', alignItems: 'center', gap: 8, minHeight: 24, marginTop: 10 }}>
            {vote ? (
              <button
                type="button" aria-pressed={vote.mine} aria-label={vote.label} title={vote.label}
                onPointerDown={(e) => e.stopPropagation()}
                onClick={(e) => { e.stopPropagation(); if (vote.onToggle) vote.onToggle(); }}
                style={{
                  display: 'inline-flex', alignItems: 'center', gap: 4, height: 24, padding: '0 8px', marginLeft: vote.mine ? 0 : -8,
                  border: '1px solid ' + (vote.mine ? 'var(--border-strong)' : 'transparent'), borderRadius: 'var(--radius-md)',
                  background: vote.mine ? 'var(--surface-muted)' : 'transparent', cursor: 'pointer',
                  color: vote.mine ? 'var(--text-primary)' : 'var(--text-tertiary)', font: 'var(--type-label-sm)',
                }}
              >
                <Icon name="thumbs-up" size={13} />{vote.count || ''}
              </button>
            ) : null}
            {priority ? <PriorityBadge level={priority} variant="flag" size="sm" showLabel={false} /> : null}
            {due ? <DueDateBadge date={due} status={dueStatus} size="sm" /> : null}
            {recurrence ? <RecurrenceIndicator cadence={recurrence} size="sm" /> : null}
            {chips.map((c) => (
              <span key={c.text} title={c.title || c.text} style={{
                display: 'inline-flex', alignItems: 'center', gap: 4, height: 18, padding: '0 6px',
                borderRadius: 'var(--radius-md)', background: 'var(--surface-muted)', color: 'var(--text-secondary)',
                font: 'var(--weight-medium) var(--text-xs)/1 var(--font-core)', whiteSpace: 'nowrap',
              }}>
                {c.icon ? <Icon name={c.icon} size={12} /> : null}{c.text}
              </span>
            ))}
            {meta.length || assignees.length ? (
              <span style={{ display: 'inline-flex', alignItems: 'center', gap: 10, marginLeft: 'auto' }}>
                {meta.map(([icon, n]) => (
                  <span key={icon} style={{ display: 'inline-flex', alignItems: 'center', gap: 3, color: 'var(--text-tertiary)', font: 'var(--type-label-sm)', fontVariantNumeric: 'tabular-nums' }}>
                    <Icon name={icon} size={13} />{n}
                  </span>
                ))}
                {assignees.length === 1
                  ? <Avatar size="sm" name={assignees[0].name} src={assignees[0].src} color={assignees[0].color} />
                  : assignees.length > 1
                    ? <AvatarGroup members={assignees} size="sm" max={3} />
                    : null}
              </span>
            ) : null}
          </div>
        ) : null}
      </div>
    </article>
  );
}
