/* Matching and recent searches for the search palette (Palette.jsx). */

/** True when `text` starts a word of `hay` (both lower case): "ask" matches "keni ai ask", "sk" doesn't. */
export function atWordStart(hay, text) {
  for (let i = hay.indexOf(text); i >= 0; i = hay.indexOf(text, i + 1)) if (i === 0 || /[\s\-_/]/.test(hay[i - 1])) return true;
  return false;
}

export const RECENT_MAX = 6;

/** The recent searches with `query` added at the front: no repeats (ignoring case), at most RECENT_MAX. */
export function pushRecent(list, query) {
  const k = query.toLowerCase();
  return [query].concat(list.filter((x) => x.toLowerCase() !== k)).slice(0, RECENT_MAX);
}
