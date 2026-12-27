/*
 * Client approval on a task: the team asks, the task waits, the client's answer is recorded. The
 * server owns the ids, times and allowed steps (convex/lib/approval.ts); this is what both sides share.
 */
export type ApprovalState = "waiting" | "approved" | "changes_requested";
export type ClientApproval = {
  /** New each time the team asks, so an answer to an earlier request can't land on a later one. */
  id: string;
  state: ApprovalState;
  /** Written for the client. */
  message: string;
  requestedBy: string;
  requestedAt: number;
  answeredAt?: number;
  /** The client's name, when known. */
  answeredBy?: string;
};

export const MAX_APPROVAL_MESSAGE = 2000;

export const APPROVAL_LABELS: Record<ApprovalState, string> = {
  waiting: "Waiting for client",
  approved: "Client approved",
  changes_requested: "Client wants changes",
};

export const APPROVAL_ICONS: Record<ApprovalState, string> = { waiting: "clock", approved: "circle-check", changes_requested: "message-square" };
