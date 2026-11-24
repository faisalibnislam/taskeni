import React from 'react';
import { Icon } from '../icon/Icon.jsx';
import { IconButton } from '../buttons/IconButton.jsx';

const kindMap = {
  image: { icon: 'eye', tint: 'var(--blue-50)', fg: 'var(--blue-700)' },
  figma: { icon: 'layout-grid', tint: 'var(--blue-50)', fg: 'var(--blue-700)' },
  doc: { icon: 'folder', tint: 'var(--sage-150)', fg: 'var(--text-secondary)' },
  pdf: { icon: 'folder', tint: 'var(--red-50)', fg: 'var(--text-danger)' },
  sheet: { icon: 'table-2', tint: 'var(--leaf-50)', fg: 'var(--leaf-700)' },
  link: { icon: 'link', tint: 'var(--melon-50)', fg: 'var(--melon-700)' },
};

/** File attachment tile. `uploading` shows a determinate strip instead of the actions. */
export function AttachmentTile({ name, meta, kind = 'doc', thumb, uploading, onOpen, onRemove, style = {} }) {
  const [hover, setHover] = React.useState(false);
  const k = kindMap[kind] || kindMap.doc;
  return (
    <div
      onClick={onOpen}
      onMouseEnter={() => setHover(true)}
      onMouseLeave={() => setHover(false)}
      style={{
        display: 'flex', alignItems: 'center', gap: 12, padding: 8,
        background: 'var(--surface-default)', border: '1px solid var(--border-subtle)',
        borderRadius: 'var(--radius-lg)', cursor: 'pointer',
        boxShadow: hover ? 'var(--shadow-sm)' : 'none',
        transition: 'var(--transition-control)', ...style,
      }}
    >
      <span style={{
        display: 'flex', alignItems: 'center', justifyContent: 'center',
        width: 38, height: 38, flex: '0 0 auto', borderRadius: 'var(--radius-md)',
        background: thumb ? 'var(--surface-muted)' : k.tint, color: k.fg, overflow: 'hidden',
      }}>
        {thumb ? <img src={thumb} alt="" style={{ width: '100%', height: '100%', objectFit: 'cover' }} /> : <Icon name={k.icon} size={17} />}
      </span>
      <span style={{ flex: 1, minWidth: 0 }}>
        <span style={{ display: 'block', font: 'var(--weight-medium) var(--text-sm)/1.35 var(--font-core)', color: 'var(--text-primary)', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{name}</span>
        {uploading != null ? (
          <span style={{ display: 'block', marginTop: 4, height: 3, borderRadius: 'var(--radius-pill)', background: 'var(--surface-muted)' }}>
            <span style={{ display: 'block', width: uploading + '%', height: '100%', borderRadius: 'var(--radius-pill)', background: 'var(--accent-primary)', transition: 'width var(--duration-slow) var(--ease-standard)' }} />
          </span>
        ) : meta ? (
          <span style={{ display: 'block', font: 'var(--type-label-sm)', color: 'var(--text-tertiary)' }}>{meta}</span>
        ) : null}
      </span>
      {uploading == null ? (
        <span data-tk-reveal="" style={{ display: 'flex', gap: 2, opacity: hover ? 1 : 0, transition: 'opacity var(--duration-fast) var(--ease-standard)' }}>
          <IconButton icon="download" label="Download" size="sm" />
          {onRemove ? <IconButton icon="trash" label="Remove" size="sm" variant="destructive" onClick={(e) => { e.stopPropagation(); onRemove(); }} /> : null}
        </span>
      ) : null}
    </div>
  );
}
