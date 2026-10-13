import { defineSchema, defineTable } from "convex/server";
import { authTables } from "@convex-dev/auth/server";
import { v } from "convex/values";

/*
 * Taskeni data model.
 *
 * Every workspace-scoped document carries a client-generated `cid` (e.g. "t_lx3k9a…") and the
 * `wsId` (the workspace's cid). The client creates boards, lists, and tasks with these ids
 * synchronously and references them before the server has seen them, so `cid` — not `_id` —
 * is the identity the app works with. User ids are the Convex `users` _id strings.
 *
 * Open-shaped nested values (recurrence rules, custom-field values, saved filters, …) are
 * typed as `v.any()` and validated by the sync layer before they are written.
 */

const label = v.object({ id: v.string(), name: v.string(), tone: v.string() });
const checklistItem = v.object({ id: v.string(), text: v.string(), done: v.boolean() });
const checklist = v.object({ id: v.string(), title: v.string(), items: v.array(checklistItem) });
const attachment = v.object({
  id: v.string(),
  name: v.string(),
  mime: v.optional(v.string()),
  size: v.optional(v.number()),
  storageId: v.optional(v.id("_storage")),
  uploaderId: v.optional(v.string()),
  uploadedAt: v.optional(v.number()),
});

export default defineSchema({
  ...authTables,

  users: defineTable({
    // Convex Auth fields
    name: v.optional(v.string()),
    image: v.optional(v.string()),
    email: v.optional(v.string()),
    emailVerificationTime: v.optional(v.number()),
    phone: v.optional(v.string()),
    phoneVerificationTime: v.optional(v.number()),
    isAnonymous: v.optional(v.boolean()),
    // Taskeni profile
    title: v.optional(v.string()),
    color: v.optional(v.string()),
    avatar: v.optional(v.string()), // 192px JPEG data URL from the avatar cropper
    timezone: v.optional(v.string()),
    prefs: v.optional(v.any()),
    currentWorkspaceId: v.optional(v.union(v.string(), v.null())),
    onboarding: v.optional(v.union(v.object({ step: v.number() }), v.null())),
    deleted: v.optional(v.boolean()),
  })
    .index("email", ["email"])
    .index("phone", ["phone"]),

  /* Second-factor secrets live apart from the profile so they are never read by app queries. */
  userSecrets: defineTable({
    userId: v.id("users"),
    totpSecret: v.optional(v.string()),
    totpPendingSecret: v.optional(v.string()),
    totpEnabledAt: v.optional(v.number()),
    backupCodes: v.optional(v.array(v.string())), // sha-256 hashes, each usable once
    sessionsRevokedAt: v.optional(v.number()),
  }).index("by_user", ["userId"]),

  /* A session that belongs to a 2FA user stays locked until it has passed the second step. */
  sessionMfa: defineTable({
    sessionId: v.id("authSessions"),
    verifiedAt: v.number(),
  }).index("by_session", ["sessionId"]),

  workspaces: defineTable({
    cid: v.string(),
    name: v.string(),
    icon: v.optional(v.string()),
    avatar: v.optional(v.string()),
    timezone: v.optional(v.string()),
    defaultVisibility: v.optional(v.string()),
    ownerId: v.string(),
    taskSeq: v.number(),
  }).index("by_cid", ["cid"]),

  members: defineTable({
    wsId: v.string(),
    userId: v.id("users"),
    role: v.union(v.literal("owner"), v.literal("admin"), v.literal("member"), v.literal("guest")),
    joinedAt: v.number(),
  })
    .index("by_ws", ["wsId"])
    .index("by_user", ["userId"])
    .index("by_ws_and_user", ["wsId", "userId"]),

  invitations: defineTable({
    cid: v.string(),
    wsId: v.string(),
    email: v.string(),
    role: v.string(),
    status: v.string(), // pending | accepted | expired | revoked
    token: v.string(),
    invitedBy: v.optional(v.string()),
    boardId: v.optional(v.union(v.string(), v.null())),
    sentAt: v.number(),
    expiresAt: v.number(),
  })
    .index("by_cid", ["cid"])
    .index("by_ws", ["wsId"])
    .index("by_email", ["email"])
    .index("by_token", ["token"]),

  boards: defineTable({
    cid: v.string(),
    wsId: v.string(),
    name: v.string(),
    description: v.optional(v.string()),
    visibility: v.string(), // workspace | private
    creatorId: v.optional(v.string()),
    memberIds: v.array(v.string()),
    starred: v.optional(v.boolean()),
    archived: v.optional(v.boolean()),
    icon: v.optional(v.string()),
    labels: v.array(label),
    completionListId: v.optional(v.union(v.string(), v.null())),
    listOrder: v.array(v.string()),
    savedFilters: v.optional(v.any()),
    templates: v.optional(v.any()),
    fields: v.optional(v.any()),
    createdAt: v.optional(v.number()),
  })
    .index("by_cid", ["cid"])
    .index("by_ws", ["wsId"]),

  lists: defineTable({
    cid: v.string(),
    wsId: v.string(),
    boardId: v.string(),
    name: v.string(),
    order: v.optional(v.number()),
    archived: v.optional(v.boolean()),
    wipLimit: v.optional(v.union(v.number(), v.null())),
  })
    .index("by_cid", ["cid"])
    .index("by_ws", ["wsId"])
    .index("by_board", ["boardId"]),

  tasks: defineTable({
    cid: v.string(),
    wsId: v.string(),
    boardId: v.string(),
    listId: v.string(),
    order: v.number(),
    key: v.string(),
    title: v.string(),
    description: v.optional(v.string()),
    assigneeIds: v.array(v.string()),
    priority: v.optional(v.string()),
    labelIds: v.array(v.string()),
    startDate: v.optional(v.union(v.string(), v.null())),
    dueDate: v.optional(v.union(v.string(), v.null())),
    dueTime: v.optional(v.union(v.string(), v.null())),
    done: v.boolean(),
    completedAt: v.optional(v.union(v.number(), v.null())),
    checklists: v.array(checklist),
    attachments: v.array(attachment),
    coverAttachmentId: v.optional(v.union(v.string(), v.null())),
    seriesId: v.optional(v.union(v.string(), v.null())),
    occurrenceDate: v.optional(v.union(v.string(), v.null())),
    followers: v.array(v.string()),
    archived: v.optional(v.boolean()),
    archivedWithList: v.optional(v.union(v.string(), v.null())),
    createdAt: v.number(),
    createdBy: v.optional(v.string()),
    updatedAt: v.number(),
    estimate: v.optional(v.union(v.number(), v.null())),
    timeLogs: v.optional(v.any()),
    timer: v.optional(v.any()),
    parentId: v.optional(v.union(v.string(), v.null())),
    custom: v.optional(v.any()),
    blockedBy: v.optional(v.array(v.string())),
    reminder: v.optional(v.any()),
    remindedFor: v.optional(v.union(v.string(), v.null())),
  })
    .index("by_cid", ["cid"])
    .index("by_ws", ["wsId"])
    .index("by_board", ["boardId"])
    .index("by_series", ["seriesId"]),

  comments: defineTable({
    cid: v.string(),
    wsId: v.string(),
    boardId: v.string(),
    taskId: v.string(),
    authorId: v.string(),
    body: v.string(),
    createdAt: v.number(),
    editedAt: v.optional(v.union(v.number(), v.null())),
    reactions: v.optional(v.any()),
  })
    .index("by_cid", ["cid"])
    .index("by_ws", ["wsId"])
    .index("by_task", ["taskId"]),

  activity: defineTable({
    cid: v.string(),
    wsId: v.string(),
    boardId: v.string(),
    taskId: v.string(),
    userId: v.string(),
    text: v.string(),
    at: v.number(),
  })
    .index("by_cid", ["cid"])
    .index("by_ws", ["wsId"])
    .index("by_task", ["taskId"]),

  series: defineTable({
    cid: v.string(),
    wsId: v.string(),
    boardId: v.string(),
    listId: v.optional(v.union(v.string(), v.null())),
    rule: v.any(),
    template: v.any(),
    paused: v.optional(v.boolean()),
    ended: v.optional(v.boolean()),
    skipped: v.optional(v.array(v.string())),
    generated: v.optional(v.any()), // { [isoDate]: taskCid }
    createdAt: v.optional(v.number()),
    createdBy: v.optional(v.string()),
  })
    .index("by_cid", ["cid"])
    .index("by_ws", ["wsId"]),

  notifications: defineTable({
    cid: v.string(),
    userId: v.string(),
    wsId: v.optional(v.string()),
    kind: v.string(),
    taskId: v.optional(v.union(v.string(), v.null())),
    boardId: v.optional(v.union(v.string(), v.null())),
    actorId: v.optional(v.union(v.string(), v.null())),
    text: v.string(),
    at: v.number(),
    read: v.boolean(),
  })
    .index("by_cid", ["cid"])
    .index("by_user", ["userId"])
    .index("by_task", ["taskId"]),
});
