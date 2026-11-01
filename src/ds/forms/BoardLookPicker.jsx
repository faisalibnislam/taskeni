import React from 'react';
import { Icon } from '../icon/Icon.jsx';
import { BOARD_COLORS, BOARD_TILE_INK, boardColor } from '@/shared/boardColors';

/* The options are real radio buttons (a native input over each tile), so arrow keys move through
   a group, Space picks, and screen readers announce "Coral, radio button, 5 of 20, selected".
   Focus and hover rings come from .tk-look-opt in src/styles/hover.css. */
const hidden = { position: 'absolute', inset: 0, width: '100%', height: '100%', margin: 0, opacity: 0, cursor: 'pointer' };
const legend = { padding: 0, marginBottom: 8, font: 'var(--type-label)', color: 'var(--text-secondary)', display: 'flex', alignItems: 'baseline', gap: 8, width: '100%' };
const ringOn = '0 0 0 2px var(--surface-default), 0 0 0 4px var(--text-primary)';

/**
 * Board colour + icon picker: the 20 palette swatches, then the icon grid drawn on the chosen
 * colour. The selected swatch and icon carry a check mark and an ink ring, so the choice never
 * depends on colour alone.
 */
export function BoardLookPicker({ color, icon, icons = [], onColor, onIcon, colorLabel = 'Colour', iconLabel = 'Icon' }) {
  const uid = React.useId();
  const current = boardColor(color) || BOARD_COLORS[0];
  const iconName = (icons.find(([n]) => n === icon) || [])[1];
  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 16 }}>
      <fieldset style={{ margin: 0, padding: 0, border: 'none', minWidth: 0 }}>
        <legend style={legend}>
          {colorLabel}
          <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{current.name}</span>
        </legend>
        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(10, minmax(0, 1fr))', gap: 8 }}>
          {BOARD_COLORS.map((c) => {
            const on = c.key === current.key;
            return (
              <label key={c.key} className="tk-look-opt" title={c.name}
                style={{ position: 'relative', display: 'block', aspectRatio: '1 / 1', borderRadius: 7, cursor: 'pointer' }}>
                <input type="radio" name={uid + 'c'} value={c.key} checked={on} aria-label={c.name}
                  onChange={() => onColor && onColor(c.key)} style={hidden} />
                <span aria-hidden="true" style={{
                  display: 'flex', alignItems: 'center', justifyContent: 'center', width: '100%', height: '100%', borderRadius: 7,
                  background: c.hex, pointerEvents: 'none', transition: 'var(--transition-control)',
                  boxShadow: on ? ringOn + ', inset 0 0 0 1px rgba(30, 33, 32, .10)' : 'inset 0 0 0 1px rgba(30, 33, 32, .10)',
                }}>
                  {on ? <Icon name="check" size={16} strokeWidth={2.4} color={BOARD_TILE_INK} /> : null}
                </span>
              </label>
            );
          })}
        </div>
      </fieldset>
      <fieldset style={{ margin: 0, padding: 0, border: 'none', minWidth: 0 }}>
        <legend style={legend}>
          {iconLabel}
          {iconName ? <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>{iconName}</span> : null}
        </legend>
        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(8, minmax(0, 1fr))', gap: 8 }}>
          {icons.map(([name, label]) => {
            const on = name === icon;
            return (
              <label key={name} className="tk-look-opt" title={label}
                style={{ position: 'relative', display: 'block', aspectRatio: '1 / 1', borderRadius: 7, cursor: 'pointer' }}>
                <input type="radio" name={uid + 'i'} value={name} checked={on} aria-label={label}
                  onChange={() => onIcon && onIcon(name)} style={hidden} />
                <span aria-hidden="true" style={{
                  position: 'relative', display: 'flex', alignItems: 'center', justifyContent: 'center', width: '100%', height: '100%', borderRadius: 7,
                  background: current.hex, pointerEvents: 'none', transition: 'var(--transition-control)',
                  boxShadow: on ? ringOn + ', inset 0 0 0 1px rgba(30, 33, 32, .10)' : 'inset 0 0 0 1px rgba(30, 33, 32, .10)',
                }}>
                  <Icon name={name} size={19} strokeWidth={1.6} color={BOARD_TILE_INK} />
                  {on ? (
                    <span style={{ position: 'absolute', top: -6, right: -6, display: 'flex', alignItems: 'center', justifyContent: 'center', width: 16, height: 16, borderRadius: '50%', background: 'var(--text-primary)', boxShadow: '0 0 0 2px var(--surface-default)' }}>
                      <Icon name="check" size={11} strokeWidth={2.6} color="var(--surface-default)" />
                    </span>
                  ) : null}
                </span>
              </label>
            );
          })}
        </div>
      </fieldset>
    </div>
  );
}
