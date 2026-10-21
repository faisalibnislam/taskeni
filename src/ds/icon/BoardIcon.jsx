import React from 'react';
import { Icon } from './Icon.jsx';
import { BOARD_TILE_INK, DEFAULT_BOARD_ICON, boardColor, boardColorOf } from '@/shared/boardColors';

/* Tile sizes: [tile px, icon px, corner radius px]. */
const SIZES = {
  xs: [16, 10, 4],
  sm: [20, 12, 5],
  md: [24, 14, 6],
  lg: [32, 17, 7],
  xl: [36, 19, 8],
};

/**
 * A board's icon on its pastel colour tile (src/shared/boardColors.ts), the same everywhere a
 * board is drawn: sidebar, board header, All boards, Home, pickers, search.
 *
 * Pass a `board` ({ id, icon, color }) or `icon` + `color` (+ `id` for the fallback colour of a
 * board that has none stored). The icon is near-black ink on every tile, in both themes; a faint
 * inset ink ring keeps the tile's edge on white and on the light active-row fill in dark mode.
 * Decorative by default (the board's name sits next to it); pass `title` to name it instead.
 */
export function BoardIcon({ board, icon, color, id, size = 'md', title, style = {}, className, ...rest }) {
  const [px, iconPx, radius] = SIZES[size] || SIZES.md;
  const b = board || {};
  const name = icon || b.icon || DEFAULT_BOARD_ICON;
  const c = boardColor(color) || boardColorOf({ id: id || b.id || b.cid, color: b.color });
  return (
    <span
      className={className}
      role={title ? 'img' : undefined}
      aria-label={title || undefined}
      aria-hidden={title ? undefined : true}
      title={title}
      data-board-color={c.key}
      style={{
        display: 'inline-flex', alignItems: 'center', justifyContent: 'center', flex: '0 0 auto',
        width: px, height: px, borderRadius: radius, background: c.hex, color: BOARD_TILE_INK,
        boxShadow: 'inset 0 0 0 1px rgba(30, 33, 32, .10)', ...style,
      }}
      {...rest}
    >
      <Icon name={name} size={iconPx} color={BOARD_TILE_INK} strokeWidth={size === 'xs' || size === 'sm' ? 1.75 : 1.6} />
    </span>
  );
}
