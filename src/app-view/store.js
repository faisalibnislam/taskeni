/* The `T` helper namespace the app logic calls (dates, recurrence, access, templates).
   Pure logic comes from src/shared/core.ts, shared with the Convex backend. */
import { canSeeBoardWith } from '@/shared/core';

export * from '@/shared/core';
export * from '@/shared/boardColors';

/** Can this person see the board, given the workspace roles in the local store? */
export function canSeeBoard(state, board, userId) {
  // A stand-in for a private home board (sync.js stubBoard) is never "seen".
  if (!board || board.stub) return false;
  const ws = state.workspaces[board.wsId];
  const role = ws && ws.roles ? ws.roles[userId] : null;
  return canSeeBoardWith(board, role, userId);
}
export function visibleBoards(state, userId) {
  return Object.values(state.boards)
    .filter((b) => b.wsId === state.currentWorkspaceId && canSeeBoard(state, b, userId))
    .sort((a, b) => a.name.localeCompare(b.name));
}
/** Tasks on boards I can see, plus those placed on them ("Also show on…"); each task once. */
export function visibleTasks(state, userId) {
  const ok = new Set(visibleBoards(state, userId).filter((b) => !b.archived).map((b) => b.id));
  const placed = new Set(Object.values(state.placements || {}).filter((p) => ok.has(p.boardId)).map((p) => p.taskId));
  return Object.values(state.tasks).filter((t) => !t.archived && (ok.has(t.boardId) || placed.has(t.id)));
}
export const roleOf = (state, userId) => (state.workspaces[state.currentWorkspaceId] || {}).roles?.[userId] || 'member';

/* Uploaded files are served from Convex storage; an attachment carries its own signed URL. */
export const getFileBody = () => null;

const _hex = (buf) => Array.from(new Uint8Array(buf)).map((b) => b.toString(16).padStart(2, '0')).join('');
export function randomToken(n = 24) { return _hex(crypto.getRandomValues(new Uint8Array(n))); }
export async function sha256(str) { return _hex(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(String(str)))); }
/* Email delivery isn't wired up yet; invitations are shared by link. */
export function queueEmail() {}
