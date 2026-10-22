/*
 * The sidebar's board sections, from the local store:
 *   Starred     my own shortcuts (S.stars: { [boardId]: { id, order } }), in my order. A starred
 *               board still shows in its category or in Boards.
 *   categories  the workspace's shared groups (S.categories, by `order`); each holds the boards
 *               whose `categoryId` is it. Everyone sees every category, but only the boards in it
 *               they can see.
 *   Boards      every other board.
 * Archived boards stay out of all three. Board order inside a category or Boards is the shared
 * `sidebarOrder`; boards nobody has placed yet follow the placed ones, by name.
 */
import { visibleBoards } from '../store';

const byName = (a, b) => String(a.name || '').localeCompare(String(b.name || ''));
const placed = (b) => typeof b.sidebarOrder === 'number' && Number.isFinite(b.sidebarOrder);

/** Boards in their sidebar order: placed ones by `sidebarOrder`, then the rest by name. */
export function sortSection(boards) {
  return boards.slice().sort((a, b) => {
    const pa = placed(a); const pb = placed(b);
    if (pa && pb) return a.sidebarOrder - b.sidebarOrder || byName(a, b);
    if (pa !== pb) return pa ? -1 : 1;
    return byName(a, b);
  });
}

export function categoriesOf(S) {
  return Object.values(S.categories || {})
    .filter((c) => c.wsId === S.currentWorkspaceId)
    .sort((a, b) => (a.order ?? 0) - (b.order ?? 0) || byName(a, b));
}

export function sidebarModel(S, meId) {
  const boards = visibleBoards(S, meId).filter((b) => !b.archived);
  const cats = categoriesOf(S);
  const known = new Set(cats.map((c) => c.id));
  const stars = S.stars || {};
  const starred = boards.filter((b) => stars[b.id]).sort((a, b) => stars[a.id].order - stars[b.id].order || byName(a, b));
  return {
    starred,
    categories: cats.map((c) => ({ category: c, boards: sortSection(boards.filter((b) => b.categoryId === c.id)) })),
    boards: sortSection(boards.filter((b) => !b.categoryId || !known.has(b.categoryId))),
  };
}

const GAP = 1024;

/**
 * Where an item goes when dropped into an ordered list (the dragged item already left out),
 * before `beforeId` (null = at the end). `keyOf` reads an item's order (a number, or null when
 * it has none). Returns the dropped item's new order, plus fresh orders for the list's items when
 * they had to be renumbered (some had no order yet, or the gap ran out): [[id, order], …].
 */
export function placeAt(list, beforeId, keyOf) {
  // Not in the list (null, or a row that isn't a board, like "All boards"): at the end.
  const at = beforeId == null ? -1 : list.findIndex((x) => x.id === beforeId);
  const index = at < 0 ? list.length : at;
  const keys = list.map(keyOf);
  const ok = keys.every((k) => typeof k === 'number' && Number.isFinite(k));
  if (ok) {
    const prev = index > 0 ? keys[index - 1] : null;
    const next = index < keys.length ? keys[index] : null;
    if (prev == null && next == null) return { order: GAP, renumber: [] };
    if (prev == null) return { order: next - GAP, renumber: [] };
    if (next == null) return { order: prev + GAP, renumber: [] };
    if (next - prev > 1e-6) return { order: (prev + next) / 2, renumber: [] };
  }
  // Renumber everything in steps of GAP, leaving the slot for the dropped item.
  const renumber = [];
  let n = 1;
  let order = 0;
  for (let i = 0; i <= list.length; i++) {
    if (i === index) { order = n * GAP; n += 1; }
    if (i < list.length) { renumber.push([list[i].id, n * GAP]); n += 1; }
  }
  return { order, renumber };
}
