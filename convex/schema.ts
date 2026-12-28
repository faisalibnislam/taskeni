import { defineSchema, defineTable } from "convex/server";
import { authTables } from "@convex-dev/auth/server";
import { v } from "convex/values";
import { BOARD_COLORS } from "../src/shared/boardColors";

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

/** A board's tile colour: a key from the shared palette (src/shared/boardColors.ts), never a hex. */
const boardColor = v.union(...BOARD_COLORS.map((c) => v.literal(c.key)));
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
    // Suspended by an admin (convex/admin): every session ends and sign-in is refused until lifted.
    suspendedAt: v.optional(v.number()),
    suspendedReason: v.optional(v.string()),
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
    verifyTokenHash: v.optional(v.string()), // email verification link, sha-256
    verifyExpiresAt: v.optional(v.number()),
    icalTokenHash: v.optional(v.string()), // calendar feed URL secret, sha-256
    unsubToken: v.optional(v.string()), // one-click unsubscribe from emails (only allows unsubscribing)
    lastDigestDate: v.optional(v.string()),
  })
    .index("by_user", ["userId"])
    .index("by_ical", ["icalTokenHash"])
    .index("by_verify", ["verifyTokenHash"])
    .index("by_unsub", ["unsubToken"]),

  /* A session that belongs to a 2FA user stays locked until it has passed the second step. */
  sessionMfa: defineTable({
    sessionId: v.id("authSessions"),
    verifiedAt: v.number(),
  }).index("by_session", ["sessionId"]),

  // Sessions the iPhone/iPad/Mac apps opened with their device token (convex/devices.ts), so
  // unlinking the device (revoking the token) ends them too.
  deviceSessions: defineTable({
    sessionId: v.id("authSessions"),
    apiTokenId: v.id("apiTokens"),
    createdAt: v.number(),
  })
    .index("by_session", ["sessionId"])
    .index("by_api_token", ["apiTokenId"]),

  workspaces: defineTable({
    cid: v.string(),
    name: v.string(),
    icon: v.optional(v.string()),
    avatar: v.optional(v.string()),
    timezone: v.optional(v.string()),
    defaultVisibility: v.optional(v.string()),
    ownerId: v.string(),
    taskSeq: v.number(),
    // AI helpers are off until an owner or admin turns them on (no workspace data leaves Convex before that).
    ai: v.optional(v.object({ enabled: v.boolean(), monthlyTokenCap: v.optional(v.number()) })), // monthlyTokenCap: unused since AI credits
    // Plan (src/shared/plans.ts). Missing = free. Follows the Polar subscription in `billing`;
    // the operator can also set it (convex/plans.ts) for workspaces without one.
    plan: v.optional(v.string()),
    // The workspace's Polar subscription, as last reported by Polar (webhook or refresh).
    billing: v.optional(
      v.object({
        customerId: v.optional(v.string()),
        subscriptionId: v.optional(v.string()),
        productId: v.optional(v.string()),
        plan: v.optional(v.string()), // pro | business, from the product
        interval: v.optional(v.string()), // month | year
        status: v.optional(v.string()), // Polar status: trialing, active, past_due, canceled, …
        seats: v.optional(v.number()),
        currentPeriodEnd: v.optional(v.number()),
        cancelAtPeriodEnd: v.optional(v.boolean()),
        trialEnd: v.optional(v.number()),
        trialUsed: v.optional(v.boolean()),
        pendingProductId: v.optional(v.string()), // a plan change scheduled for the next period
        modifiedAt: v.optional(v.number()), // Polar's modified_at, so older events never overwrite newer ones
        seatSyncAt: v.optional(v.number()), // a seat sync is scheduled
      }),
    ),
    // AI top-up credits bought on top of the plan's monthly allowance; used after the allowance.
    aiTopupCredits: v.optional(v.number()),
    // Integrations settings, keyed by kind. Secrets live in `integrations`, never here.
    githubAutoComplete: v.optional(v.boolean()),
    // The Team page's weekly owner digest: the workspace-local date it last went out.
    teamDigestDate: v.optional(v.string()),
  }).index("by_cid", ["cid"]),

  // Workspace audit log (Settings → Audit log, Business plan): who changed members, roles, boards,
  // integrations, tokens, and the plan. Written on every plan, read on Business; kept a year.
  // People are stored by id and named at read time, so an erased account reads "Deleted user".
  auditLog: defineTable({
    wsId: v.string(),
    at: v.number(),
    actorId: v.optional(v.union(v.id("users"), v.null())), // null = Taskeni itself (billing, the operator)
    action: v.string(), // see AUDIT_ACTIONS in src/shared/audit.ts
    area: v.string(), // members | workspace | boards | tasks | integrations | billing
    source: v.optional(v.string()), // app | api | mcp | slack | github | form | email | billing | operator
    targetId: v.optional(v.string()),
    targetName: v.optional(v.string()), // a snapshot for things that can be deleted (boards, tokens, …)
    meta: v.optional(v.any()), // small details, e.g. { from: "member", to: "admin" }
  })
    .index("by_ws_and_at", ["wsId", "at"])
    .index("by_ws_and_area_and_at", ["wsId", "area", "at"])
    .index("by_ws_and_actorId_and_at", ["wsId", "actorId", "at"])
    .index("by_at", ["at"]),

  /* ───────── admin panel (convex/admin/*) ───────── */

  // Every admin action, newest first. Kept forever; never shown outside the admin panel.
  adminAudit: defineTable({
    at: v.number(),
    adminId: v.id("users"),
    adminEmail: v.string(),
    action: v.string(), // e.g. "user.suspend", "catalog.price", "polar.refund"
    target: v.optional(v.string()), // what it was done to: user id, workspace cid, product key, …
    detail: v.optional(v.string()), // short human-readable summary
  }).index("by_at", ["at"]),

  // Live price list (overrides the defaults in src/shared/plans.ts). One row per plan or credit pack.
  catalog: defineTable({
    key: v.string(), // "pro" | "business" | "credits_<n>"
    kind: v.union(v.literal("plan"), v.literal("pack")),
    priceMonthly: v.optional(v.number()), // plans: USD per member a month, monthly billing
    priceYearly: v.optional(v.number()), // plans: USD per member a month, billed yearly
    trialDays: v.optional(v.number()), // plans: 0 = no trial
    credits: v.optional(v.number()), // packs
    priceUsd: v.optional(v.number()), // packs
    active: v.boolean(), // packs can be withdrawn from sale
    // Polar product ids: plans have month/year, packs have one.
    polarMonth: v.optional(v.string()),
    polarYear: v.optional(v.string()),
    polarProduct: v.optional(v.string()),
    marginOverride: v.optional(v.boolean()), // saved below cost + 30% on purpose
    polarSyncedAt: v.optional(v.number()), // last time Polar matched this row
    polarError: v.optional(v.string()), // why the last push to Polar failed
    updatedAt: v.number(),
    updatedBy: v.optional(v.string()),
  }).index("by_key", ["key"]),

  // Settings the admin panel controls: "announcement" (banner in the app) and "flags" (feature switches).
  appSettings: defineTable({
    key: v.string(),
    value: v.any(),
    updatedAt: v.number(),
    updatedBy: v.optional(v.string()),
  }).index("by_key", ["key"]),

  // The website's contact form and mail to support@/hello@, kept for the admin inbox.
  supportMessages: defineTable({
    at: v.number(),
    source: v.union(v.literal("contact"), v.literal("email")),
    fromEmail: v.string(),
    fromName: v.optional(v.string()),
    topic: v.optional(v.string()),
    subject: v.string(),
    text: v.string(),
    status: v.union(v.literal("open"), v.literal("closed")),
    note: v.optional(v.string()), // internal note from an admin
    repliedAt: v.optional(v.number()),
  })
    .index("by_at", ["at"])
    .index("by_status_and_at", ["status", "at"]),

  // Every email the app sends (not its body), for the admin email log. Delivery events update `status`.
  emailLog: defineTable({
    at: v.number(),
    to: v.string(),
    kind: v.string(), // template: invite, digest, verify, reset, support, …
    subject: v.string(),
    status: v.string(), // sent | failed | skipped | delivered | bounced | complained
    error: v.optional(v.string()),
    resendId: v.optional(v.string()),
  })
    .index("by_at", ["at"])
    .index("by_resend_id", ["resendId"]),

  // Billing events already applied (webhook deliveries, credited orders), so retries are no-ops.
  billingEvents: defineTable({
    key: v.string(), // "order:<checkout or order id>" / "refund:<order id>"
    wsId: v.string(),
    at: v.number(),
  }).index("by_key", ["key"]),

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
    emailStatus: v.optional(v.string()), // queued | sent | failed
    emailError: v.optional(v.string()),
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
    // Legacy workspace-wide star, replaced by per-person stars (boardStars) and cleared by
    // migrations:migrateBoardStars. Nothing writes it any more.
    starred: v.optional(v.boolean()),
    archived: v.optional(v.boolean()),
    icon: v.optional(v.string()),
    color: v.optional(boardColor),
    // Sidebar: the workspace category (boardCategories cid) the board sits in, or none (the
    // "Boards" section), and its position there. Shared by everyone in the workspace.
    categoryId: v.optional(v.union(v.string(), v.null())),
    sidebarOrder: v.optional(v.union(v.number(), v.null())),
    labels: v.array(label),
    completionListId: v.optional(v.union(v.string(), v.null())),
    listOrder: v.array(v.string()),
    savedFilters: v.optional(v.any()),
    templates: v.optional(v.any()),
    fields: v.optional(v.any()),
    // The number each list header (and the Table footer) adds up: estimate, logged time, or a
    // number/formula field ("field:<id>"), as a sum or an average. null/missing = no totals.
    listTotals: v.optional(v.union(v.null(), v.object({ source: v.string(), op: v.union(v.literal("sum"), v.literal("avg")) }))),
    // Board guide: one Markdown page on how the board works (src/shared/guide.ts), up to 20k chars.
    // Members and admins edit it; guests read it. Shown once per version (users.prefs.guideSeen).
    guide: v.optional(v.string()),
    // Votes (src/shared/votes.ts): people who can see the board vote on its tasks (the votes table).
    // publicVotes: visitors also vote on the board's request page (Pro, with share links); default off.
    votes: v.optional(v.boolean()),
    publicVotes: v.optional(v.boolean()),
    createdAt: v.optional(v.number()),
    inboundToken: v.optional(v.string()), // email-to-task address local part
  })
    .index("by_cid", ["cid"])
    .index("by_ws", ["wsId"])
    .index("by_inbound", ["inboundToken"])
    .index("by_category", ["categoryId"]),

  /* Sidebar categories: named groups of boards, shared with the whole workspace. A board sits in
     at most one (boards.categoryId). Members and admins manage them; guests only see them. */
  boardCategories: defineTable({
    cid: v.string(),
    wsId: v.string(),
    name: v.string(),
    order: v.number(),
    createdBy: v.string(),
    createdAt: v.number(),
  })
    .index("by_cid", ["cid"])
    .index("by_ws", ["wsId"]),

  /* Starred boards: personal shortcuts at the top of the sidebar, one row per person and board,
     in that person's own order. A starred board still shows in its category or in Boards. */
  // Task key counter per workspace (convex/lib/taskSeq.ts); `workspaces.taskSeq` is its starting value.
  taskCounters: defineTable({
    wsId: v.string(),
    seq: v.number(),
  }).index("by_ws", ["wsId"]),

  // A person's preferences (convex/lib/prefs.ts); `users.prefs` is the fallback until the first write.
  userPrefs: defineTable({
    userId: v.id("users"),
    prefs: v.any(),
  }).index("by_user", ["userId"]),

  boardStars: defineTable({
    wsId: v.string(),
    userId: v.id("users"),
    boardId: v.string(),
    order: v.number(),
  })
    .index("by_user_and_ws", ["userId", "wsId"])
    .index("by_user_and_board", ["userId", "boardId"])
    .index("by_board", ["boardId"])
    .index("by_ws", ["wsId"]),

  /* Votes on tasks, one row per voter per task: people in the workspace (voterId = their user id)
     and visitors on the request page (voterId = sha-256 of their email). A visitor's email is kept
     only until the one "it's done" email goes out (notifiedAt), then dropped. */
  votes: defineTable({
    wsId: v.string(),
    boardId: v.string(),
    taskId: v.string(),
    voterKind: v.union(v.literal("member"), v.literal("public")),
    voterId: v.string(),
    email: v.optional(v.string()),
    notifiedAt: v.optional(v.number()),
    createdAt: v.number(),
  })
    .index("by_task_and_voter", ["taskId", "voterId"])
    .index("by_board", ["boardId"])
    .index("by_ws", ["wsId"]),

  /* One row per task with votes, kept by lib/votes.ts with every vote added or removed: who in the
     workspace voted (user ids) and how many visitors did. The read side loads one row per voted
     task instead of every vote. */
  voteTallies: defineTable({
    wsId: v.string(),
    boardId: v.string(),
    taskId: v.string(),
    ids: v.array(v.string()),
    pub: v.number(),
  })
    .index("by_task", ["taskId"])
    .index("by_board", ["boardId"])
    .index("by_ws", ["wsId"]),

  /* One task on several boards (src/shared/placements.ts, Pro): the task keeps its home board and
     column (tasks.boardId / listId); each row shows the SAME task in a column of another board in
     the workspace. Never on the home board, one per (task, board), at most 10 per task. Moving the
     card on that board moves the row (listId, order, listEnteredAt), never the task's home column. */
  placements: defineTable({
    cid: v.string(),
    wsId: v.string(),
    taskId: v.string(), // the task's cid
    boardId: v.string(),
    listId: v.string(),
    order: v.number(),
    createdBy: v.string(),
    createdAt: v.number(),
    // When the card entered its current column on this board (idle chips there); set by the server.
    listEnteredAt: v.optional(v.number()),
  })
    .index("by_cid", ["cid"])
    .index("by_task", ["taskId"])
    .index("by_board", ["boardId"])
    .index("by_board_and_listId_and_order", ["boardId", "listId", "order"])
    .index("by_ws", ["wsId"]),

  lists: defineTable({
    cid: v.string(),
    wsId: v.string(),
    boardId: v.string(),
    name: v.string(),
    order: v.optional(v.number()),
    archived: v.optional(v.boolean()),
    wipLimit: v.optional(v.union(v.number(), v.null())),
    // "Flag tasks idle for more than N days" (src/shared/stale.ts); null or missing is off.
    staleDays: v.optional(v.union(v.number(), v.null())),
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
    prs: v.optional(v.any()), // linked GitHub pull requests [{ repo, number, title, url, state, merged, at }]
    overdueFiredFor: v.optional(v.union(v.string(), v.null())), // automation "due date passed" bookkeeping
    deletedAt: v.optional(v.union(v.number(), v.null())), // in Trash since; purged after 30 days
    deletedBy: v.optional(v.union(v.string(), v.null())),
    settledAt: v.optional(v.number()), // hot/cold index key, see convex/lib/settled.ts
    // When work started: the first time the task left its board's first list (or was created
    // outside it). Set by the service layer; Reports measure cycle time from here.
    startedAt: v.optional(v.union(v.number(), v.null())),
    // Time in each column (src/shared/stale.ts), set by the service layer, never by clients:
    // when the task entered its current list, and total ms spent in each list it has left.
    listEnteredAt: v.optional(v.union(v.number(), v.null())),
    listTime: v.optional(v.record(v.string(), v.number())),
    // Automation "idle in column" bookkeeping: rule cid → the listEnteredAt it last fired for.
    idleFiredFor: v.optional(v.record(v.string(), v.number())),
    // Snoozed until this date (YYYY-MM-DD, src/shared/snooze.ts): hidden from the views until then.
    // snoozedBy is set by the service layer; the wake-up job (jobs.wakeSnoozed) clears both.
    snoozedUntil: v.optional(v.union(v.string(), v.null())),
    snoozedBy: v.optional(v.union(v.string(), v.null())),
    // "Needs client approval" (src/shared/approval.ts). The service sets ids and times and allows only
    // the steps in convex/lib/approval.ts.
    clientApproval: v.optional(
      v.union(
        v.null(),
        v.object({
          id: v.string(),
          state: v.union(v.literal("waiting"), v.literal("approved"), v.literal("changes_requested")),
          message: v.string(),
          requestedBy: v.string(),
          requestedAt: v.number(),
          answeredAt: v.optional(v.number()),
          answeredBy: v.optional(v.string()),
        }),
      ),
    ),
  })
    .index("by_cid", ["cid"])
    .index("by_ws", ["wsId"])
    .index("by_ws_and_settledAt", ["wsId", "settledAt"])
    .index("by_board", ["boardId"])
    // A column's cards in order: the end of a column (automation moves) is one read.
    .index("by_board_and_listId_and_order", ["boardId", "listId", "order"])
    .index("by_series", ["seriesId"])
    .index("by_ws_and_key", ["wsId", "key"])
    .index("by_wsId_and_clientApproval_state", ["wsId", "clientApproval.state"])
    .index("by_deleted", ["deletedAt"])
    .searchIndex("search_title", { searchField: "title", filterFields: ["wsId"] })
    .searchIndex("search_description", { searchField: "description", filterFields: ["wsId"] }),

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
    // Feedback pin on an image attachment: position in 0..1 of the image's width and height.
    pin: v.optional(v.union(v.object({ attachmentId: v.string(), x: v.number(), y: v.number(), n: v.number(), resolved: v.boolean() }), v.null())),
  })
    .index("by_cid", ["cid"])
    .index("by_ws", ["wsId"])
    .index("by_task", ["taskId"])
    .searchIndex("search_body", { searchField: "body", filterFields: ["wsId"] }),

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
    .index("by_task", ["taskId"])
    .index("by_ws_and_at", ["wsId", "at"]),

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
    // The Inbox: archived rows leave Activity (a new update on the task comes in unarchived);
    // bookmarked rows also show under Bookmarks.
    archived: v.optional(v.boolean()),
    bookmarked: v.optional(v.boolean()),
  })
    .index("by_cid", ["cid"])
    .index("by_user", ["userId"])
    // The unread count and "Mark all read" read only unread rows.
    .index("by_user_and_read", ["userId", "read"])
    .index("by_task", ["taskId"]),

  /* "Remind me" on an Inbox card: at `at`, a reminder notification for the task lands in the
     person's inbox (and push). One pending reminder per person per task. */
  inboxReminders: defineTable({
    userId: v.string(),
    wsId: v.string(),
    taskId: v.string(),
    at: v.number(),
    jobId: v.optional(v.id("_scheduled_functions")),
  })
    .index("by_user", ["userId", "at"])
    .index("by_user_and_task", ["userId", "taskId"])
    .index("by_task", ["taskId"])
    .index("by_ws", ["wsId"]),

  /* ───────── platform: tokens, integrations, automations ───────── */

  /* Personal access tokens for the REST API and CLI MCP clients. Only the sha-256 is stored. */
  apiTokens: defineTable({
    userId: v.id("users"),
    wsId: v.string(),
    name: v.string(),
    hash: v.string(),
    prefix: v.string(), // first characters, to recognise a token in the list
    scope: v.union(v.literal("read"), v.literal("write")),
    createdAt: v.number(),
    lastUsedAt: v.optional(v.number()),
    revokedAt: v.optional(v.number()),
    // Set on tokens the native apps get by linking (convex/devices.ts); one live token per device.
    // platform: macos | ios | android | windows | linux.
    deviceId: v.optional(v.string()),
    platform: v.optional(v.string()),
  })
    .index("by_hash", ["hash"])
    .index("by_user", ["userId"]),

  /* Client keys of tasks (and boards, keyed "board <key>") created through the REST API (iOS/Mac apps, scripts), so a create retried
     after a lost response returns the task it already made instead of a second one. Kept 7 days. */
  createKeys: defineTable({
    userId: v.id("users"),
    key: v.string(),
    taskId: v.string(), // the cid of the task or board
    at: v.number(),
  })
    .index("by_userId_and_key", ["userId", "key"])
    .index("by_at", ["at"]),

  /* Edit batches the web app sent with a batchId (convex/sync.ts apply), so a batch resent after a
     reload or reconnect isn't applied twice. Kept 30 days. */
  syncBatches: defineTable({
    userId: v.id("users"),
    batchId: v.string(),
    at: v.number(),
  })
    .index("by_userId_and_batchId", ["userId", "batchId"])
    .index("by_at", ["at"]),

  /* A service's "Connect, Allow" request while the person decides (convex/connectApps.ts): the parts the
     OAuth component keeps to itself. Nothing secret: the challenge is a hash. Minutes, then pruned. */
  connectRequests: defineTable({
    requestId: v.string(),
    codeChallenge: v.string(),
    state: v.optional(v.string()),
    decided: v.optional(v.union(v.literal("approved"), v.literal("denied"))),
    expiresAt: v.number(),
  })
    .index("by_requestId", ["requestId"])
    .index("by_expiresAt", ["expiresAt"]),

  /* Another service's own id for a board (POST /api/v1/boards `reference`), e.g. a client's id there.
     Kept off the board, which every app and guest reads. One per board; several boards may share one. */
  boardReferences: defineTable({
    wsId: v.string(),
    boardId: v.string(),
    reference: v.string(),
  })
    .index("by_boardId", ["boardId"])
    .index("by_wsId_and_reference", ["wsId", "reference"]),

  /* Outgoing webhooks per workspace, signed with HMAC-SHA256. */
  webhooks: defineTable({
    wsId: v.string(),
    url: v.string(),
    secret: v.string(),
    events: v.array(v.string()),
    active: v.boolean(),
    createdBy: v.string(),
    createdAt: v.number(),
    // Set when an API token registered it (POST /api/v1/webhooks): it goes when the token does, and
    // hears only about boards the token's person can see (convex/lib/webhookAccess.ts).
    tokenId: v.optional(v.id("apiTokens")),
    // Or when a connected app did ("Connect, Allow", convex/connectApps.ts): its grant in the MCP component.
    grantId: v.optional(v.string()),
  })
    .index("by_ws", ["wsId"])
    .index("by_tokenId", ["tokenId"])
    .index("by_grantId", ["grantId"]),

  /* A number per task that only goes up, so receivers of webhooks can drop a late one
     (convex/lib/timeEntries.ts). Kept off the task: the apps never see it. timeN is the number of
     the last change to the task's time entries; missing when they haven't changed. */
  taskVersions: defineTable({
    wsId: v.string(),
    taskId: v.string(),
    n: v.number(),
    timeN: v.optional(v.number()),
  })
    .index("by_taskId", ["taskId"])
    .index("by_wsId_and_timeN", ["wsId", "timeN"]),

  webhookDeliveries: defineTable({
    wsId: v.string(),
    webhookId: v.id("webhooks"),
    event: v.string(),
    payload: v.string(),
    status: v.string(), // pending | ok | failed
    attempts: v.number(),
    responseCode: v.optional(v.number()),
    lastError: v.optional(v.string()),
    at: v.number(),
  })
    .index("by_webhook", ["webhookId"])
    .index("by_ws", ["wsId"]),

  /* Slack and GitHub connections. `secret` holds the bot token / webhook secret; never sent to clients. */
  integrations: defineTable({
    wsId: v.string(),
    kind: v.union(v.literal("slack"), v.literal("github")),
    secret: v.string(),
    config: v.any(), // slack: { teamId, teamName, channelId, channelName, events[] } · github: { autoComplete }
    createdBy: v.string(),
    createdAt: v.number(),
    externalId: v.optional(v.string()), // slack team id
  })
    .index("by_ws_and_kind", ["wsId", "kind"])
    .index("by_external", ["externalId"]),

  /* Short-lived state for "Add to Slack" installs (CSRF protection on the OAuth callback). */
  oauthStates: defineTable({
    state: v.string(),
    kind: v.string(),
    wsId: v.string(),
    userId: v.id("users"),
    expiresAt: v.number(),
  }).index("by_state", ["state"]),

  /* Board automation rules: one trigger, up to three actions. Rules never trigger other rules. */
  automations: defineTable({
    cid: v.string(),
    wsId: v.string(),
    boardId: v.string(),
    name: v.string(),
    enabled: v.boolean(),
    trigger: v.any(), // { type: moved_to_list|created_in_list|label_added|due_passed|checklist_completed, listId?, labelId? }
    actions: v.any(), // [{ type, ... }]
    createdBy: v.string(),
    createdAt: v.number(),
    runs: v.optional(v.number()),
    lastRunAt: v.optional(v.number()),
    lastError: v.optional(v.union(v.string(), v.null())),
  })
    .index("by_cid", ["cid"])
    .index("by_board", ["boardId"])
    .index("by_ws", ["wsId"]),

  /* Public request forms, one per board at most. */
  forms: defineTable({
    wsId: v.string(),
    boardId: v.string(),
    token: v.string(),
    enabled: v.boolean(),
    title: v.string(),
    intro: v.string(),
    listId: v.string(),
    fieldIds: v.array(v.string()), // board custom fields shown on the form
    createdBy: v.string(),
  })
    .index("by_token", ["token"])
    .index("by_board", ["boardId"]),

  /* Web Push subscriptions (one per browser). */
  pushSubscriptions: defineTable({
    userId: v.id("users"),
    endpoint: v.string(),
    p256dh: v.string(),
    auth: v.string(),
    createdAt: v.number(),
  })
    .index("by_user", ["userId"])
    .index("by_endpoint", ["endpoint"]),

  /* Push registrations from the native apps, made with the app's device token (convex/devices.ts).
     Named for APNs, its first provider; `provider` says which service delivers (missing = "apns"). */
  apnsDevices: defineTable({
    userId: v.id("users"),
    token: v.string(), // APNs device token (hex) or FCM registration token
    environment: v.union(v.literal("sandbox"), v.literal("production")), // APNs only; FCM rows say "production"
    bundleId: v.string(), // the app's bundle id (Apple) or package name (Android)
    platform: v.string(), // macos | ios | android | windows | linux
    provider: v.optional(v.union(v.literal("apns"), v.literal("fcm"))),
    apiTokenId: v.id("apiTokens"),
    createdAt: v.number(),
  })
    .index("by_user", ["userId"])
    .index("by_token", ["token"])
    .index("by_api_token", ["apiTokenId"]),

  /* Small server-side values that must survive between actions (e.g. the APNs auth token, which Apple lets us mint at most every 20 minutes). */
  serverCache: defineTable({ key: v.string(), value: v.string(), at: v.number() }).index("by_key", ["key"]),

  /* AI calls, for the per-workspace monthly cap. */
  aiUsage: defineTable({
    wsId: v.string(),
    userId: v.string(),
    month: v.string(), // YYYY-MM
    feature: v.string(),
    model: v.string(),
    tokens: v.number(),
    credits: v.optional(v.number()), // cost in AI credits (src/shared/plans.ts); old rows: tokens / 1000
    // Keni AI turned the question down: "off_topic", "unsafe" or "crisis". Counted for admin metrics; the question isn't kept here.
    declined: v.optional(v.string()),
    at: v.number(),
  }).index("by_ws_and_month", ["wsId", "month"]),

  /*
   * Keni AI chats (⌘J). Private to the person who asked, per workspace, and readable only while
   * they're still a member. Each answer keeps the changes it proposed (resolved by
   * convex/lib/assistant.ts) with what happened to each: proposed, applied, undone, dismissed,
   * skipped (no longer fit when applied), or failed (the server said no).
   */
  assistantThreads: defineTable({
    wsId: v.string(),
    userId: v.id("users"),
    title: v.string(),
    createdAt: v.number(),
    updatedAt: v.number(),
    messageCount: v.number(),
  })
    .index("by_ws_and_user_and_updatedAt", ["wsId", "userId", "updatedAt"])
    .index("by_user", ["userId"]),

  assistantMessages: defineTable({
    threadId: v.id("assistantThreads"),
    wsId: v.string(),
    userId: v.id("users"),
    role: v.union(v.literal("user"), v.literal("assistant")),
    text: v.string(),
    // A resolved change (see Change in convex/lib/assistant.ts), checked before it is written.
    changes: v.optional(
      v.array(
        v.object({
          state: v.union(v.literal("proposed"), v.literal("applied"), v.literal("undone"), v.literal("dismissed"), v.literal("skipped"), v.literal("failed")),
          note: v.optional(v.string()),
          change: v.any(),
        }),
      ),
    ),
    dropped: v.optional(v.array(v.string())),
    credits: v.optional(v.number()),
    note: v.optional(v.string()),
    createdAt: v.number(),
  })
    .index("by_thread_and_createdAt", ["threadId", "createdAt"])
    .index("by_ws_and_user", ["wsId", "userId"])
    .index("by_user", ["userId"]),

  /* Read-only client share links for a board (/s/<token>). Only the token's sha-256 is stored. */
  shareLinks: defineTable({
    wsId: v.string(),
    boardId: v.string(),
    tokenHash: v.string(),
    prefix: v.string(), // first characters of the token, to recognise a link in the list
    createdBy: v.string(),
    createdAt: v.number(),
    expiresAt: v.union(v.number(), v.null()), // null = never
    expired: v.optional(v.boolean()), // set by a scheduled job at expiresAt
    showPeople: v.boolean(),
    showGuide: v.optional(v.boolean()), // the board guide shows on the public page (default off)
    views: v.number(),
    revokedAt: v.union(v.number(), v.null()),
  })
    .index("by_hash", ["tokenHash"])
    .index("by_board", ["boardId"]),

  /*
   * Smart search: tasks (title + description) and comments waiting to be embedded, and their
   * embeddings (Gemini, 768 dimensions). Kept only while a workspace's AI helpers are on.
   */
  embedQueue: defineTable({
    wsId: v.string(),
    kind: v.union(v.literal("task"), v.literal("comment")),
    refId: v.string(), // task or comment cid
    at: v.number(),
  })
    .index("by_ref", ["refId"])
    .index("by_at", ["at"])
    .index("by_ws", ["wsId"]),

  embeddings: defineTable({
    wsId: v.string(),
    kind: v.union(v.literal("task"), v.literal("comment")),
    refId: v.string(),
    taskId: v.string(),
    embedding: v.array(v.float64()),
    at: v.number(),
  })
    .index("by_ref", ["refId"])
    .index("by_task", ["taskId"])
    .index("by_ws", ["wsId"])
    .vectorIndex("by_embedding", { vectorField: "embedding", dimensions: 768, filterFields: ["wsId"] }),

  /* Nightly workspace backups (Business, convex/dataExport.ts): a Taskeni export in file storage,
     kept 30 days. `boards` lists what's inside, so one board can be restored without opening it. */
  backups: defineTable({
    wsId: v.string(),
    storageId: v.id("_storage"),
    createdAt: v.number(),
    size: v.number(),
    counts: v.object({ boards: v.number(), lists: v.number(), tasks: v.number(), comments: v.number(), attachments: v.number() }),
    // Who may see each board (private ones: their members) and its counts, so the list shows each
    // person only the boards they can see, boards deleted since included.
    boards: v.optional(v.array(v.object({
      id: v.string(),
      name: v.string(),
      private: v.optional(v.boolean()),
      memberIds: v.optional(v.array(v.string())),
      tasks: v.optional(v.number()),
      comments: v.optional(v.number()),
    }))),
  }).index("by_ws_and_createdAt", ["wsId", "createdAt"]),

  /* Files removed from tasks wait here until no task references them, then leave storage. */
  storageGc: defineTable({
    storageId: v.id("_storage"),
    wsId: v.string(),
    at: v.number(),
  }).index("by_at", ["at"]),

  /* Which workspace an uploaded file belongs to (convex/lib/uploads.ts). A task may only point at a
     file of its own workspace: a fresh upload is claimed by the first workspace that attaches it,
     server-side files (request forms, email) record theirs, migrations.backfillUploads older ones. */
  uploads: defineTable({
    storageId: v.id("_storage"),
    wsId: v.string(),
    uploaderId: v.optional(v.string()),
    at: v.number(),
  })
    .index("by_storageId", ["storageId"])
    .index("by_ws", ["wsId"]),

  /* Team page: private 1:1 notes about a teammate. Only the person who wrote a note can read it. */
  teamNotes: defineTable({
    wsId: v.string(),
    authorId: v.id("users"),
    subjectId: v.id("users"),
    body: v.string(),
    createdAt: v.number(),
    updatedAt: v.number(),
  })
    .index("by_author_and_subject", ["authorId", "wsId", "subjectId", "createdAt"])
    .index("by_ws", ["wsId"]),

  /* Team page alerts: what is currently true (a board at risk, someone on high load), so owners
     and admins hear once when it starts, not every hour it lasts. */
  teamAlerts: defineTable({
    wsId: v.string(),
    key: v.string(), // "risk:<boardCid>" or "load:<userId>"
    since: v.number(),
  }).index("by_ws_and_key", ["wsId", "key"]),
});
