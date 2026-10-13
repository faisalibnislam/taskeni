import React from 'react';
import { Avatar } from '../people/Avatar.jsx';
import { Button } from '../buttons/Button.jsx';
import { IconButton } from '../buttons/IconButton.jsx';

/** One comment. Body may contain @mention spans rendered via `mentions`. */
export function Comment({ author, time, body, mentions = [], edited = false, style = {} }) {
  const [hover, setHover] = React.useState(false);
  let rendered = [body];
  mentions.forEach((m) => {
    rendered = rendered.flatMap((chunk) => typeof chunk !== 'string' ? [chunk]
      : chunk.split(m).flatMap((part, i) => i === 0 ? [part] : [
        <span key={m + i} style={{ color: 'var(--text-accent)', background: 'var(--melon-50)', borderRadius: 'var(--radius-xs)', padding: '0 3px' }}>{m}</span>,
        part,
      ]));
  });
  return (
    <div
      onMouseEnter={() => setHover(true)} onMouseLeave={() => setHover(false)}
      style={{ display: 'flex', gap: 10, ...style }}
    >
      <Avatar name={author.name} src={author.src} color={author.color} size="md" />
      <div style={{ flex: 1, minWidth: 0 }}>
        <div style={{ display: 'flex', alignItems: 'baseline', gap: 8 }}>
          <span style={{ font: 'var(--weight-medium) var(--text-sm)/1.4 var(--font-core)', color: 'var(--text-primary)' }}>{author.name}</span>
          <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{time}{edited ? ' · edited' : ''}</span>
          <div style={{ flex: 1 }} />
          <div style={{ display: 'flex', gap: 2, opacity: hover ? 1 : 0, transition: 'opacity var(--duration-fast) var(--ease-standard)' }}>
            <IconButton icon="pencil" label="Edit comment" size="sm" />
            <IconButton icon="ellipsis" label="More" size="sm" />
          </div>
        </div>
        <div style={{ marginTop: 3, font: 'var(--type-body-sm)', color: 'var(--text-secondary)', textWrap: 'pretty' }}>{rendered}</div>
      </div>
    </div>
  );
}

/** Stack of comments plus a composer. */
export function CommentThread({ comments = [], currentUser, value = '', onChange, onSubmit, placeholder = 'Write a comment…', style = {} }) {
  const [focused, setFocused] = React.useState(false);
  return (
    <div style={{ ...style }}>
      <div style={{ display: 'flex', flexDirection: 'column', gap: 18 }}>
        {comments.map((c, i) => <Comment key={c.id || i} {...c} />)}
      </div>
      <div style={{ display: 'flex', gap: 10, marginTop: 18 }}>
        {currentUser ? <Avatar name={currentUser.name} src={currentUser.src} color={currentUser.color} size="md" /> : null}
        <div style={{ flex: 1 }}>
          <textarea
            value={value}
            placeholder={placeholder}
            onChange={(e) => onChange && onChange(e.target.value)}
            onFocus={() => setFocused(true)}
            onBlur={() => setFocused(false)}
            rows={focused || value ? 3 : 1}
            style={{
              display: 'block', width: '100%', padding: '9px 12px', resize: 'none',
              background: 'var(--surface-default)',
              border: '1px solid ' + (focused ? 'var(--border-accent)' : 'var(--border-default)'),
              boxShadow: focused ? 'var(--focus-ring)' : 'var(--shadow-xs)',
              borderRadius: 'var(--radius-lg)', font: 'var(--type-body-sm)',
              color: 'var(--text-primary)', outline: 'none',
              transition: 'var(--transition-control)',
            }}
          />
          {focused || value ? (
            <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginTop: 8 }}>
              <Button variant="primary" size="sm" onMouseDown={(e) => e.preventDefault()} onClick={onSubmit}>Comment</Button>
              <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>Type @ to mention a teammate</span>
            </div>
          ) : null}
        </div>
      </div>
    </div>
  );
}
