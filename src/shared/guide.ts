/*
 * Board guide: one Markdown page per board (boards.guide) that says how the board works, with a
 * legend of its columns and labels worked out from the board itself (never stored).
 *
 * People see the guide once when they open a board whose guide they haven't read since it last
 * changed: users.prefs.guideSeen[boardId] holds the guideHash they last saw.
 */

export const GUIDE_MAX = 20000;
/** How much of a guide Keni AI reads for each board. */
export const GUIDE_AI_CHARS = 2000;

/** The guide as stored: a string, trimmed at the end, at most GUIDE_MAX characters. */
export function cleanGuide(x: unknown): string {
  return typeof x === "string" ? x.slice(0, GUIDE_MAX).replace(/\s+$/, "") : "";
}

/** A short fingerprint of a guide's text (FNV-1a), to tell whether someone has seen this version. */
export function guideHash(text: string | null | undefined): string {
  const s = (text || "").trim();
  if (!s) return "";
  let h = 0x811c9dc5;
  for (let i = 0; i < s.length; i++) {
    h ^= s.charCodeAt(i);
    h = Math.imul(h, 0x01000193) >>> 0;
  }
  return h.toString(36) + "." + s.length.toString(36);
}

/** Whether to show the guide on opening the board: it has one, and this version is unseen. */
export function shouldShowGuide(guide: string | null | undefined, seen: Record<string, string> | null | undefined, boardId: string) {
  const h = guideHash(guide);
  return !!h && (seen || {})[boardId] !== h;
}

/** A guide shortened for Keni AI's context, cut at a line break when one is near the limit. */
export function guideForAI(guide: string | null | undefined, max = GUIDE_AI_CHARS): string {
  const s = (guide || "").trim();
  if (s.length <= max) return s;
  const cut = s.slice(0, max);
  const nl = cut.lastIndexOf("\n");
  return (nl > max * 0.7 ? cut.slice(0, nl) : cut).trimEnd() + "\n… (the guide continues)";
}

type LegendList = { id: string; name: string; archived?: boolean; wipLimit?: number | null; staleDays?: number | null };
type LegendBoard = { listOrder: string[]; completionListId?: string | null; labels: { id: string; name: string; tone: string }[] };

/** Columns in board order (with their limits) and labels with their colours. */
export function guideLegend(board: LegendBoard, lists: Record<string, LegendList> | LegendList[]) {
  const byId = Array.isArray(lists) ? new Map(lists.map((l) => [l.id, l])) : new Map(Object.entries(lists));
  const columns = board.listOrder
    .map((id) => byId.get(id))
    .filter((l): l is LegendList => !!l && !l.archived)
    .map((l) => {
      const notes: string[] = [];
      if (l.id === board.completionListId) notes.push("tasks moved here are done");
      if (l.wipLimit) notes.push(`limit ${l.wipLimit} ${l.wipLimit === 1 ? "task" : "tasks"}`);
      if (l.staleDays) notes.push(`flags tasks idle for more than ${l.staleDays} ${l.staleDays === 1 ? "day" : "days"}`);
      return { id: l.id, name: l.name, notes };
    });
  const labels = board.labels.filter((l) => l.name.trim()).map((l) => ({ id: l.id, name: l.name, tone: l.tone }));
  return { columns, labels };
}
