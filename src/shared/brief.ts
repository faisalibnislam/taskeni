/*
 * "Copy for AI": a clean Markdown brief of one task for pasting into Claude Code, Cursor, or
 * ChatGPT. Built only from what the person can already see in the app (the store only holds
 * boards they can access), and without internal fields (ids, storage ids, timers, reminders).
 */

type User = { id: string; name: string };
type Label = { id: string; name: string };
type Board = { id: string; name: string; labels?: Label[]; fields?: { id: string; name: string; type: string }[] };
type List = { id: string; name: string };
type Item = { text: string; done: boolean };
export type BriefTask = {
  id: string; key: string; title: string; description?: string; boardId: string; listId: string;
  assigneeIds?: string[]; priority?: string; labelIds?: string[]; startDate?: string | null; dueDate?: string | null; dueTime?: string | null;
  done?: boolean; checklists?: { title: string; items: Item[] }[]; attachments?: { name: string }[];
  comments?: { authorId: string; body: string; createdAt: number }[]; parentId?: string | null; blockedBy?: string[];
  custom?: Record<string, unknown>; prs?: { repo: string; number: number; state: string; url: string }[];
};
export type BriefStore = { tasks: Record<string, BriefTask>; boards: Record<string, Board>; lists: Record<string, List>; users: Record<string, User> };

const PRIORITY: Record<string, string> = { urgent: "Urgent", high: "High", medium: "Medium", low: "Low" };

export function taskBrief(S: BriefStore, taskId: string, opts: { url?: string; maxComments?: number } = {}): string {
  const t = S.tasks[taskId];
  if (!t) return "";
  const board = S.boards[t.boardId];
  const name = (id: string) => S.users[id]?.name ?? "Someone";
  const out: string[] = [];
  out.push(`# ${t.key}: ${t.title}`);
  const meta: string[] = [];
  if (board) meta.push(`Board: ${board.name}${S.lists[t.listId] ? ` → ${S.lists[t.listId].name}` : ""}`);
  meta.push(`Status: ${t.done ? "Done" : "Open"}`);
  if (t.priority && PRIORITY[t.priority]) meta.push(`Priority: ${PRIORITY[t.priority]}`);
  if (t.assigneeIds?.length) meta.push(`Assignees: ${t.assigneeIds.map(name).join(", ")}`);
  const labels = (t.labelIds ?? []).map((id) => board?.labels?.find((l) => l.id === id)?.name).filter(Boolean);
  if (labels.length) meta.push(`Labels: ${labels.join(", ")}`);
  if (t.startDate) meta.push(`Start: ${t.startDate}`);
  if (t.dueDate) meta.push(`Due: ${t.dueDate}${t.dueTime ? " " + t.dueTime : ""}`);
  if (opts.url) meta.push(`Link: ${opts.url}`);
  out.push(meta.map((m) => `- ${m}`).join("\n"));

  const fields = (board?.fields ?? []).map((f) => ({ f, v: t.custom?.[f.id] })).filter(({ v }) => v !== undefined && v !== null && v !== "");
  if (fields.length) out.push("## Fields\n" + fields.map(({ f, v }) => `- ${f.name}: ${f.type === "checkbox" ? (v ? "Yes" : "No") : String(v)}`).join("\n"));

  if (t.description?.trim()) out.push("## Description\n" + t.description.trim());

  for (const c of t.checklists ?? []) {
    if (!c.items.length) continue;
    out.push(`## ${c.title || "Checklist"}\n` + c.items.map((i) => `- [${i.done ? "x" : " "}] ${i.text}`).join("\n"));
  }

  const subtasks = Object.values(S.tasks).filter((x) => x.parentId === t.id);
  if (subtasks.length) out.push("## Subtasks\n" + subtasks.map((x) => `- [${x.done ? "x" : " "}] ${x.key} ${x.title}`).join("\n"));

  const parent = t.parentId ? S.tasks[t.parentId] : null;
  const blockers = (t.blockedBy ?? []).map((id) => S.tasks[id]).filter(Boolean) as BriefTask[];
  const related: string[] = [];
  if (parent) related.push(`- Parent: ${parent.key} ${parent.title}`);
  for (const b of blockers) related.push(`- Blocked by: ${b.key} ${b.title}${b.done ? " (done)" : ""}`);
  for (const p of t.prs ?? []) related.push(`- Pull request: ${p.repo}#${p.number} (${p.state}) ${p.url}`);
  if (related.length) out.push("## Related\n" + related.join("\n"));

  if (t.attachments?.length) out.push("## Files\n" + t.attachments.map((a) => `- ${a.name}`).join("\n"));

  const comments = [...(t.comments ?? [])].sort((a, b) => a.createdAt - b.createdAt).slice(-(opts.maxComments ?? 10));
  if (comments.length) {
    out.push("## Recent comments\n" + comments.map((c) => `**${name(c.authorId)}** (${new Date(c.createdAt).toISOString().slice(0, 10)}):\n${c.body.trim()}`).join("\n\n"));
  }
  return out.join("\n\n") + "\n";
}

/** Labels follow a task to another board by name; returns the new ids and the names that had no match. */
export function mapLabelsByName(from: Board | undefined, to: Board | undefined, labelIds: string[]) {
  const ids: string[] = [];
  const dropped: string[] = [];
  for (const id of labelIds) {
    const l = from?.labels?.find((x) => x.id === id);
    if (!l) continue;
    const match = to?.labels?.find((x) => x.name.trim().toLowerCase() === l.name.trim().toLowerCase());
    if (match) ids.push(match.id);
    else dropped.push(l.name);
  }
  return { ids, dropped };
}
