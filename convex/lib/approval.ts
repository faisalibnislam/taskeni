import { ConvexError } from "convex/values";
import type { MutationCtx } from "../_generated/server";
import type { Doc } from "../_generated/dataModel";
import type { Role } from "../../src/shared/core";
import { uid } from "../../src/shared/core";
import { MAX_APPROVAL_MESSAGE, type ClientApproval } from "../../src/shared/approval";
import { bumpTaskVersion } from "./timeEntries";

/*
 * "Needs client approval" on a task (tasks.clientApproval), for every way a task is written.
 *
 * What goes out about it (the task.approval webhook event and GET /api/v1/approvals) is built by
 * publicApproval and is meant to be shown to the client: never add a description, comment, file or
 * time entry to it.
 */

type BoardRef = Pick<Doc<"boards">, "cid" | "wsId" | "name" | "visibility" | "memberIds">;
type TaskRef = Pick<Doc<"tasks">, "cid" | "key" | "title" | "dueDate">;

export type ApprovalChange = {
  task: TaskRef;
  board: BoardRef;
  /** The board the task was on, when it moved while waiting. */
  from?: BoardRef;
  approval: Omit<ClientApproval, "state"> & { state: ClientApproval["state"] | "cancelled" };
  version: number;
};

/**
 * The value a write may leave: null (withdrawn or cleared), a new request, or an answer to the
 * request that is waiting. Anything else keeps what was there.
 */
export function nextApproval(raw: unknown, before: ClientApproval | null, me: string, role: Role, now: number): ClientApproval | null {
  const x = (raw && typeof raw === "object" ? raw : null) as Partial<ClientApproval> | null;
  if (x ? before && x.id === before.id && x.state === before.state && x.message === before.message : !before) return before;
  if (role === "guest") throw new ConvexError("Guests can't change a client approval.");
  if (!x) return null;
  const message = typeof x.message === "string" ? x.message.trim().slice(0, MAX_APPROVAL_MESSAGE) : "";
  if (x.state === "waiting") {
    if (before?.state === "waiting" && before.id === x.id) return { ...before, message };
    return { id: uid("ap"), state: "waiting", message, requestedBy: me, requestedAt: now };
  }
  if ((x.state === "approved" || x.state === "changes_requested") && before?.state === "waiting" && before.id === x.id) {
    const name = typeof x.answeredBy === "string" ? x.answeredBy.replace(/\s+/g, " ").trim().slice(0, 100) : "";
    return { ...before, state: x.state, answeredAt: now, ...(name ? { answeredBy: name } : {}) };
  }
  return before;
}

/** What to tell others after a write, or null. A cleared answer is old news; a withdrawn request is not. */
export async function approvalChange(ctx: MutationCtx, wsId: string, task: TaskRef, board: BoardRef, before: ClientApproval | null, after: ClientApproval | null, from?: BoardRef): Promise<ApprovalChange | null> {
  const approval = after ?? (before?.state === "waiting" ? { ...before, state: "cancelled" as const } : null);
  if (!approval) return null;
  const { cid, key, title, dueDate } = task;
  return { task: { cid, key, title, dueDate }, board, ...(from ? { from } : {}), approval, version: await bumpTaskVersion(ctx, wsId, cid, false) };
}

export async function publicApproval(nameOf: (id: string) => Promise<string>, c: { task: TaskRef; board: Pick<BoardRef, "cid" | "name">; approval: ApprovalChange["approval"] }) {
  const iso = (at?: number) => (at === undefined ? null : new Date(at).toISOString());
  return {
    task: { id: c.task.cid, key: c.task.key, title: c.task.title, due_date: c.task.dueDate ?? null },
    board: { id: c.board.cid, name: c.board.name },
    approval: {
      id: c.approval.id,
      state: c.approval.state,
      message: c.approval.message,
      requested_by: await nameOf(c.approval.requestedBy),
      requested_at: iso(c.approval.requestedAt),
      answered_by: c.approval.answeredBy ?? null,
      answered_at: iso(c.approval.answeredAt),
    },
  };
}
