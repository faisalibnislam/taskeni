/*
 * The rows of the Board labels dialog: a colour, a name and a remove button for each label, and a
 * line to add another. Everything is a draft until Save (controller openLabelEditor).
 */
import { useState } from 'react';
import { DS } from '@/ds';
import { tint } from '@/ds/tints';

// Stored tone names (src/shared/core LABEL_TONES, plus pink), with the colour people see.
const TONES = [['blue', 'Blue'], ['teal', 'Green'], ['amber', 'Yellow'], ['orange', 'Orange'], ['danger', 'Red'], ['pink', 'Pink'], ['lavender', 'Purple'], ['gray', 'Grey']];

function ToneButton({ tone, name, onPick }) {
  const [open, setOpen] = useState(false);
  const [bg, , dot] = tint(tone);
  const now = (TONES.find(([id]) => tint(id)[0] === bg) || TONES[7])[1];
  return (
    <DS.Popover open={open} onOpenChange={setOpen} width={184} trigger={(
      <button type="button" className="tkh1" aria-label={'Colour of ' + (name || 'the new label') + ': ' + now} title="Change colour"
        style={{ display: 'grid', placeItems: 'center', width: 36, height: 36, flex: '0 0 auto', padding: 0, border: '1px solid var(--border-default)', borderRadius: 'var(--radius-lg)', background: 'var(--surface-default)', cursor: 'pointer' }}>
        <span style={{ width: 18, height: 18, borderRadius: 'var(--radius-md)', background: bg, boxShadow: `inset 0 0 0 1.5px ${dot}` }} />
      </button>
    )}>
      <div role="radiogroup" aria-label="Colour" style={{ display: 'grid', gridTemplateColumns: 'repeat(4, 1fr)', gap: 8 }}>
        {TONES.map(([id, label]) => {
          const [fill, , mark] = tint(id);
          const on = fill === bg;
          return (
            <button key={id} type="button" role="radio" aria-checked={on} aria-label={label} title={label} onClick={() => { onPick(id); setOpen(false); }} className="tk-tonepick"
              style={{ display: 'grid', placeItems: 'center', height: 34, padding: 0, border: `1.5px solid ${on ? 'var(--text-primary)' : mark}`, borderRadius: 'var(--radius-lg)', background: fill, cursor: 'pointer' }}>
              {on ? <DS.Icon name="check" size={14} strokeWidth={2} /> : null}
            </button>
          );
        })}
      </div>
    </DS.Popover>
  );
}

export function LabelRows({ rows, onName, onTone, onRemove, onRestore, onAdd }) {
  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
      {rows.map((l, i) => (l.gone ? (
        <div key={l.id} style={{ display: 'flex', alignItems: 'center', gap: 8, minHeight: 36, padding: '0 0 0 12px', borderRadius: 'var(--radius-lg)', border: '1px dashed var(--border-default)', font: 'var(--type-body-sm)', color: 'var(--text-tertiary)' }}>
          <span style={{ flex: 1, minWidth: 0, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}><span style={{ textDecoration: 'line-through' }}>{l.old}</span>{l.used ? ' comes off ' + l.used + (l.used === 1 ? ' task' : ' tasks') : ''}</span>
          <DS.Button variant="subtle" size="sm" onClick={() => onRestore(l.id)}>Keep it</DS.Button>
        </div>
      ) : (
        <div key={l.id} style={{ display: 'flex', alignItems: 'flex-start', gap: 8 }}>
          <ToneButton tone={l.tone} name={l.name} onPick={(tone) => onTone(l.id, tone)} />
          <DS.Input value={l.name} error={l.error} placeholder="Label name" aria-label={'Label ' + (i + 1)} autoFocus={l.fresh && !l.name}
            onChange={(e) => onName(l.id, e.target.value)}
            onKeyDown={(e) => { if (e.key === 'Enter' && i === rows.length - 1 && l.name.trim()) { e.preventDefault(); onAdd(); } }} />
          <DS.IconButton icon="trash" label={'Remove ' + (l.name || 'this label')} variant="subtle" size="bar" onClick={() => onRemove(l.id)} />
        </div>
      )))}
      <div><DS.Button variant="secondary" size="sm" iconLeft="plus" onClick={onAdd}>Add a label</DS.Button></div>
    </div>
  );
}
