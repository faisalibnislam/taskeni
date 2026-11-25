/*
 * A large synthetic workspace (the Convex query shapes AppRoot passes to the controller), for the
 * sync benchmarks (sync.bench.js) and the large-store tests. Deterministic: the same arguments
 * always give the same data.
 */
export function bigWorkspace({ boards = 12, lists = 6, tasks = 3000, comments = 4, activity = 8, people = 25 } = {}) {
  let seed = 7;
  const rnd = () => { seed = (seed * 16807) % 2147483647; return (seed - 1) / 2147483646; };
  const pick = (a) => a[Math.floor(rnd() * a.length)];
  const wsId = 'ws1';
  const userIds = Array.from({ length: people }, (_, i) => 'u' + i);
  const users = Object.fromEntries(userIds.map((id, i) => [id, { id, name: 'Person ' + i, email: id + '@example.com', title: '', color: 'gray' }]));
  const roles = Object.fromEntries(userIds.map((id, i) => [id, i === 0 ? 'owner' : 'member']));
  const boot = {
    signedIn: true, mfaRequired: false, userId: 'u0', users,
    workspaces: { [wsId]: { id: wsId, name: 'Big', icon: 'T', taskSeq: tasks, ownerId: 'u0', roles, memberIds: userIds } },
    myInvitations: [], prefs: {}, currentWorkspaceId: wsId, onboarding: null,
    account: { email: 'u0@example.com', verified: true, tfa: null, sessionStartedAt: 1, hasPassword: true },
  };
  const boardRows = [];
  const listRows = [];
  for (let b = 0; b < boards; b++) {
    const ids = Array.from({ length: lists }, (_, l) => 'l' + b + '_' + l);
    boardRows.push({
      id: 'b' + b, wsId, name: 'Board ' + b, description: '', visibility: 'workspace', memberIds: [], listOrder: ids,
      labels: [{ id: 'lab1', name: 'Bug', color: 'red' }, { id: 'lab2', name: 'Feature', color: 'blue' }],
      fields: [], savedFilters: [], templates: [], archived: false, completionListId: ids[lists - 1], icon: 'grid', creatorId: 'u0', createdAt: 1,
    });
    ids.forEach((id, l) => listRows.push({ id, wsId, boardId: 'b' + b, name: 'List ' + l, wip: null }));
  }
  const taskRows = [];
  const commentRows = [];
  const activityRows = [];
  for (let i = 0; i < tasks; i++) {
    const b = Math.floor(rnd() * boards);
    const id = 't' + i;
    taskRows.push({
      id, wsId, key: 'T-' + (i + 1), boardId: 'b' + b, listId: 'l' + b + '_' + Math.floor(rnd() * lists), order: i,
      title: 'Task number ' + i + ' with a reasonably long title', description: 'Some description text for task ' + i + '. '.repeat(3),
      assigneeIds: [pick(userIds)], followers: [pick(userIds)], labelIds: rnd() < 0.5 ? ['lab1'] : [], priority: pick(['none', 'low', 'high']),
      startDate: null, dueDate: rnd() < 0.4 ? '2026-12-0' + (1 + Math.floor(rnd() * 9)) : null, dueTime: null, done: rnd() < 0.2, archived: false,
      checklists: rnd() < 0.3 ? [{ id: 'cl' + i, title: 'Checklist', items: [{ id: 'ci' + i, text: 'Item', done: false }, { id: 'cj' + i, text: 'Item 2', done: true }] }] : [],
      attachments: rnd() < 0.1 ? [{ id: 'a' + i, name: 'file.png', mime: 'image/png', size: 1234, storageId: 'st' + i, uploaderId: 'u0', uploadedAt: 1, url: 'https://x/st' + i }] : [],
      fields: {}, dependsOn: [], estimate: null, timeLogs: [], createdAt: 1000 + i, createdBy: 'u0', updatedAt: 2000 + i,
    });
    for (let c = 0; c < comments; c++) commentRows.push({ id: 'c' + i + '_' + c, wsId, taskId: id, boardId: 'b' + b, authorId: pick(userIds), body: 'A comment on task ' + i, createdAt: 3000 + i * 10 + c, reactions: {} });
    for (let a = 0; a < activity; a++) activityRows.push({ id: 'h' + i + '_' + a, wsId, taskId: id, boardId: 'b' + b, userId: pick(userIds), text: 'moved this task', at: 4000 + i * 10 + a });
  }
  const notes = Array.from({ length: 300 }, (_, i) => ({ id: 'n' + i, userId: 'u0', kind: 'mention', taskId: 't' + i, text: 'Mentioned you', read: i > 20, at: 5000 + i }));
  return {
    boot,
    core: { boards: boardRows, lists: listRows, series: [], invitations: [], categories: [], stars: [] },
    tasks: taskRows,
    threads: { comments: commentRows, activity: activityRows },
    notes, votes: [], placements: [], wsId,
  };
}
