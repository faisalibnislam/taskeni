# Taskeni Android ↔ backend API contract

Taken on 2026-11-23 from the iOS app (`apple/TaskeniKit`, `apple/iOSApp/Engine`) and the Convex
sources. File:line references are relative to the repo root. This is what the Android app must
speak, with **no server changes** (gaps are marked).

## 1. Transport

### Base URLs (`apple/TaskeniKit/Sources/TaskeniKit/Config/ServerConfig.swift:21-31`)

| | appURL (web, OAuth pages) | apiURL ("site": REST) | cloudURL (Convex functions) |
|---|---|---|---|
| Prod | `https://app.taskeni.app` | `https://intent-heron-742.convex.site` | `https://intent-heron-742.convex.cloud` |
| Local | `http://localhost:3100` | `http://127.0.0.1:3213` | `http://127.0.0.1:3212` |

- Hard-coded, with a Production / Local / Custom setting. cloudURL = apiURL with `.convex.site` →
  `.convex.cloud`; locally the site port minus 1 (`Convex/ConvexClient.swift:57-66`).
- Android emulator: `10.0.2.2` in place of `127.0.0.1`.

### REST (`API/APIClient.swift:175-189`)

- `<apiURL>/api/v1/<segments>` (each segment percent-encoded). GET, POST, PATCH, DELETE.
- Headers: `Authorization: Bearer tk_…`, `Accept: application/json`, `Content-Type: application/json`
  with a body. Responses are `Cache-Control: no-store`. Timeouts 20 s request / 40 s resource.
- JSON keys are **snake_case**.
- POST/PATCH need a JSON object body, else 400 "Send a JSON object body." Send `{}` when empty.
- Token: `tk_` + URL-safe base64, matched by `^Bearer\s+(tk_[A-Za-z0-9_-]+)$`; device tokens are
  write-scope, one workspace, have `deviceId`.
- Errors: body `{ "error": { "message": string } }`. 401 bad token (`WWW-Authenticate: Bearer`);
  403 read-only or owner/admin-only; 404 unknown endpoint or "No task / No board / No one…";
  400 any other `ConvexError` (user-facing message); 429 "Too many requests." + `Retry-After` (s);
  500 "Something went wrong." (iOS mapping `APIClient.swift:241-252`).
- Rate limits per token (`convex/lib/limits.ts:6-7`): GET 300/min burst 60; others 60/min burst 20.

### Paging

- Inbox: `GET /notifications?page_size=N&before=<cursor>`; `page_size` 1–200 (default 60); `before`
  = previous response's `next`, a **fractional millisecond** `_creationTime` — send it back exactly
  (no scientific notation); `next` null at the end.
- Keni threads/messages: Convex `paginationOpts {numItems, cursor}` → `{page, isDone, continueCursor}`.
- Capped, not paged: `GET /tasks` ≤100; search ≤50 (iOS asks 40); task detail last 60 comments and
  60 activity rows.

### Convex function calls (`ConvexClient.swift:109-138`, `NativeAuth.swift:157-180`)

- `POST <cloudURL>/api/query|mutation|action`, body `{"path":"module:function","args":{…},"format":"json"}`,
  `Authorization: Bearer <JWT>` (omitted for `auth:signIn`).
- Success `{"status":"success","value":…}`; failure `{"status":"error","errorMessage":…,"errorData"?:…}`
  (a user-facing `ConvexError` message is in `errorData`).
- Signed-out signals: HTTP 401/403; `errorData` "Sign in to continue." or "Enter the code from your
  authenticator app to continue."; `errorMessage` containing "Unauthenticated" or "Could not verify
  OIDC token". Then drop JWT + refresh token, sign in again once, retry.
- Timeouts 120 s / 180 s (Keni actions are slow).

## 2. Sign-in (`apple/iOSApp/Engine/SignInFlow.swift`, `TaskeniKit/Convex/NativeAuth.swift`)

All sign-in calls: `POST <cloud>/api/action`, path `auth:signIn`, no auth header.

### A. Email and password (`NativeAuth.swift:52-68`)

- Sign in `{provider:"password", params:{email, password, flow:"signIn"}}`
- Sign up `{provider:"password", params:{email, password, name, flow:"signUp"}}` (8+ chars, a letter
  and a digit, `convex/auth.ts:223-228`; sign-ups can be paused server-side)
- Reset code `{provider:"password", params:{email, flow:"reset"}}` (8-digit code, 15 min)
- Finish reset `{provider:"password", params:{email, code, newPassword, flow:"reset-verification"}}`
- Success `{tokens:{token:JWT, refreshToken}}`. Error strings to map (`NativeAuth.swift:172-179`):
  `InvalidSecret`, `InvalidAccountId`, `Invalid credentials`, `TooManyFailedAttempts`, `Invalid code`.

### B. Google, or Apple, through the browser (`NativeAuth.swift:74-89`)

1. `auth:signIn {provider:"google"|"apple", params:{redirectTo:"/oauth/done?app=ios&path=%2Fsignin"}}`
   → `{redirect, verifier}`. Keep the verifier.
2. Open `<appURL>/oauth/start?u=<redirect, every non-alphanumeric percent-encoded>`
   (`Bridge/OAuthHandoff.swift:25-31`), which 302s to Convex's `/api/auth/signin/<provider>`.
3. The provider returns through Convex Auth to `https://app.taskeni.app/oauth/done?app=ios&path=/signin&code=<code>`.
4. `/oauth/done` (`src/app/(app)/oauth/done/route.ts:14-22`) with `app=ios` 302s to
   `taskeni://auth-callback?path=%2Fsignin&code=<code>`.
5. `auth:signIn {params:{code}, verifier}` → `{tokens}`.

Android: intent filter for `taskeni://auth-callback`, open the URL in a Custom Tab, keep `app=ios`.
No server change. The code is useless without the verifier, so another app claiming the scheme
can't finish a sign-in.

### C. Native Sign in with Apple — iOS only

`apple-native` checks the identity token's audience against the iOS bundle id
(`convex/lib/apple.ts:59`). Android uses B with `provider:"apple"`. Native Google ID tokens
(Credential Manager) are **not accepted** by any provider (server change needed). No passkeys.

### D. After any sign-in (`NativeAuth.swift:136-155`)

1. Query `app:bootstrap {}` with the sign-in JWT. If `mfaRequired:true` (+`email`): mutation
   `account:verifySecondStep {code}` (6-digit TOTP or backup code), then bootstrap again. Otherwise
   (`convex/app.ts:50-160`):
   `{signedIn, mfaRequired:false, userId, users:{[id]:profile}, workspaces:{[wsId]:{id,name,…,roles,memberIds,invitedOnly?}}, myInvitations, prefs, currentWorkspaceId, onboarding, account:{email,verified,tfa,sessionStartedAt,hasPassword}}`.
   Choices = workspaces without `invitedOnly`. None → create; `currentWorkspaceId` found or exactly
   one → finish; else ask.
2. Create a workspace: mutation `sync:apply {ops:[{c:"workspaces", id:"ws_<ms36>_<rand36>", op:"put", f:{name, icon:<first letter upper>, timezone, defaultVisibility:"workspace"}}]}`.
3. Link: mutation `devices:link {wsId, deviceId, deviceName, platform}` (`convex/devices.ts:20-41`).
   `deviceId` `^[A-Za-z0-9-]{8,80}$`. **`platform` must be `"ios"` or `"macos"`** (gap: Android sends
   `"ios"` until the server accepts `"android"`). → `{token:"tk_…", workspaceName}`. Revokes any
   earlier token with the same `deviceId`, its push rows and its Convex sessions.
4. Action `auth:signOut {}` with the sign-in JWT (the app runs on the device token from now on).
5. New workspace extras: a "Getting started" board, then `sync:apply users/<me> {onboarding:null}`.

### Running on the device token (`ConvexClient.swift:144-166`)

1. Stored refresh token → `auth:signIn {refreshToken}` → `{tokens}`.
2. Else `auth:signIn {provider:"device", params:{token:"tk_…"}}` → `{tokens}`, **then** mutation
   `devices:confirmDeviceSession {token:"tk_…"}` with the new JWT (marks 2FA passed).
3. Renew 60 s before the JWT's `exp` (15 min if unparseable).

### Unlink, switch workspace

- Sign out: `POST /api/v1/devices/push/remove {token}` if registered, `POST /api/v1/token/revoke {}`,
  clear storage.
- Switch (`AccountStore.swift:382-398`): `devices:link` with the new `wsId` (revokes the old token and
  session) → drop JWT/refresh → `sync:apply users/<me> {currentWorkspaceId}` → store, reload,
  re-register push.
- A pasted `tk_` token (Settings › API tokens) works for REST only.

iOS storage: device token in Keychain (`app.taskeni.token`, account `apiHost[:port]`), device id
(`app.taskeni.device`), Convex refresh token (`app.taskeni.convex`). Android: Keystore-encrypted
DataStore.

## 3. Endpoints

`TaskSummary` (`convex/lib/reads.ts:68-97`):
`{id, key:"TSK-12", title, board, board_id, list, list_id, assignees:[names], priority:"none|low|medium|high|urgent", labels:[names], label_tags:[{id,name,tone}], due_date:"YYYY-MM-DD"|null, due_time:"HH:MM"|null, done, list_entered_at:ms, snoozed_until:ms|null, custom_fields:{name:value}, also_on:[…], url, parent:{id,key,title}|null}`

`Person`: `{id, name, color, avatar: dataURL|null}` (avatars only under 60 KB).
`:task` = key (`TSK-\d+`) or task cid; `:board` = id, exact name or name prefix.

### Me, home, people

- `GET /me` → `{id, name, email, workspace:{id,name}|null}`
- `GET /home` (`convex/mobile.ts:53-119`) →
  `{today, workspace:{id,name,role,plan,avatar}, me:{id,name,color,avatar,email}, counts:{overdue,today,upcoming,later,done_today,assigned,assigned_done}, overdue:[TaskSummary≤50], due_today:[≤50], upcoming:[≤50], later:[≤30], boards:[{id,name,icon,color,color_hex,private,starred,open,done,overdue,category_id,sidebar_order,star_order,description,category}], categories:[{id,name}], unread, running_timer:{id,key,title,board,board_id,started_at}|null}`
  (`today` in the workspace timezone).
- `GET /home/mine?today=YYYY-MM-DD&offset=<minutes east of UTC>` (`mobile.ts:730-862`) →
  `{week:[{iso,weekend,tasks:[Row]}×7], overdue:[Row], blocking:[{task:Row,waiting:[Row]}], review:[Row], done:{weeks:[{from,n}×8], tasks:[Row≤60], count, usual|null}, time:{days:[{iso,min}×7], total, boards:[{id,name,icon,color_hex,min}], est, logged, est_n}, boards:[{id,name,icon,color,color_hex,status:"risk|attention|good",open,mine_open,mine_overdue}], following:[{id,focus,text,at,who:Person|null,task:Row}]}`;
  `Row` = `{id,key,title,board_id,board,list,due_date,due_time,done,completed_at,updated_at,assignee_ids,priority,board_icon,board_color_hex}`.
- `GET /people` → `{people:[Person + role]}`
- Convex: `app:workspaceCore {wsId}` → `{boards, lists, series, invitations, categories, stars:[{id,order}]}`
  (docs with `id` = cid); `billing:status {wsId}`; `ai:status {wsId, now}` →
  `{configured, enabled, exhausted, canManage, …}`.
- Account (Convex, `AccountStore.swift:309-466`): `account:changePassword {current,next}` (action),
  `account:startTotpSetup` → `{secret, otpauthUrl}`, `account:confirmTotpSetup {code}` → `{codes}`,
  `account:disableTotp {code}`, `account:regenerateBackupCodes`, `account:signOutOtherSessions`
  (action), `account:deleteAccount {confirmEmail}`, `account:acceptInvitation {invitationId}` →
  `{wsId}`, `account:declineInvitation`, `ai:setEnabled {wsId, enabled}`. Profile, workspace and
  members via `sync:apply` on `users`, `workspaces`, `members` (id `"<wsId>:<userId>"`), `invitations`.

### Boards and lists

- `GET /boards` → `{workspace, workspaces:[{id,name,role}], boards:[{id,name,icon,color,color_hex,private,category,starred,lists:[{id,name}]}]}`
- `GET /boards/:board?tasks=1` (`mobile.ts:121-179`) →
  `{id,name,description,icon,color,color_hex,private,completion_list_id, lists:[{id,name,open,total,wip_limit}], labels:[{id,name,tone}], people:[Person], open,done,overdue,url, tasks?:[{id,key,title,list_id,order,done,priority,due_date,due_time,start_date,assignee_ids,label_ids,checklist_done,checklist_total,subtasks_done,subtasks_total,parent_id,files,cover_url,created_at,completed_at}]}`
  (up to 4000 tasks; sorted by list order then `order`; iOS hides rows with `parent_id`).
- `GET /boards/:board/summary` → `{board, board_id, lists:[{id,name,open,total}], open, done, overdue, due_this_week, recent_activity:[{who,what,task,at}]}`
- Board create/edit/archive/delete/star/labels/members: `sync:apply` (`BoardAdmin.swift:150-226`).
  Create `boards/<b_id> {wsId,name,description,visibility,memberIds,icon,color,labels:[{id,name,tone}],listOrder,completionListId}`
  + `lists/<l_id> {boardId,name,order}`; star `stars/<boardId> {order}` / `del`; delete `del boards/<id>`.
  Ids `<prefix>_<ms base36>_<uint32 base36>` (`AccountStore.swift:527-531`).
- `POST /boards/:board/lists {name}` → 201 `{id,name}`; `PATCH /lists/:list {name}`.
  Reorder/archive/WIP: `sync:apply lists/<id> {order|archived|wipLimit}` + `boards/<id> {listOrder}`.

### Tasks

- `GET /tasks?due=today|week|overdue&board=&include_done=1` → `{today, tasks:[TaskSummary≤100]}`
  (always the caller's own tasks).
- `GET /tasks?q=<text>&limit=` → `{results:[TaskSummary + match:"title|description|comment" + snippet]}`.
- `GET /tasks/:task/detail` (`mobile.ts:259-300`) → TaskSummary +
  `{description, start_date, created_at, created_by, people:[Person], label_tags, checklists:[{id,title,items:[{id,text,done}]}], subtasks:[{id,key,title,done}], blocked_by:[same], parent, estimate_minutes|null, tracked_minutes, timer:{user_id,started_at}|null, time_logs:[{id,user_id,user_name,minutes,at,mine}], files:[{id,name,mime,size,url}], comments:[{id,author:Person,body,at,edited,mine}], activity:[{id,who,text,at}], can_edit}`
- `POST /tasks` `{board, list?, title, description?, assignees?:[memberId|name|email|"me"], due_date?, due_time?, start_date?, priority?, labels?:[NAMES], client_key?}`
  → 201 TaskSummary. `client_key` ≤100 chars `[A-Za-z0-9_.:-]`, remembered 7 days (retry-safe).
  Unknown labels/people → 400; iOS retries once "strict" (keeps @/# words in the title).
- `PATCH /tasks/:task` any of `{title, description, assignees, due_date, due_time, start_date, priority, labels, list, board, done}`.
  `null` clears dates/times; `[]` clears arrays. Applied: fields, then move, then done. Nothing to
  change → 400.
- `POST /tasks/:task/move {list, index?}` → TaskSummary (into/out of the completion list
  completes/reopens).
- Checklist: `POST /tasks/:task/checklist-items {text, checklist?}` → 201 `{id, checklist}`;
  `POST /tasks/:task/checklist {item, done?, text?, remove?}` → `{ok:true}`.
- Comments: `POST /tasks/:task/comments {body}` (→ 201; `@FirstName` mentions);
  `POST /comments/:comment/like {liked?}` → `{liked, likes}`. No edit/delete.
- Timer (`TimerStore.swift`, `sync:apply`): start `tasks/<cid> {timer:{userId, startedAt:ms}}` (stop any
  other first); stop `{timer:null, timeLogs:[…all + {id:"tl_…", userId, minutes≥1, at:ms}]}` +
  `activity/<a_id> {taskId, text:"logged 1h 5m"}` (read-modify-write of `time_logs`); estimate
  `{estimate: minutes|null}`. Running timer from `GET /home`.
- Reminders: `POST /inbox/reminders {task, at:ms}` → 201 `{id, task_id, at}` (one per task);
  `DELETE /inbox/reminders/:id`.
- Not over REST: task delete, subtask create, comment edit/delete, attachment upload, label create.
  Trash: `platform:trash {wsId}`, `platform:restore`, `platform:deleteForever`.

### Inbox

- `GET /notifications?page_size=60[&before=]` (`mobile.ts:314-362`) →
  `{unread, items:[{id,kind,text,at,read,archived,bookmarked,board_id,actor:Person|null, task:{id,key,title,board_id,board,board_icon,board_color,board_color_hex,list,done,due_date,due_time,assignees:[Person],mine}|null, comment:{id,body,likes,liked,liked_by}|null}], reminders:[{id,task_id,at}], next}`
- `POST /notifications/read {ids?, all?, read?}`, `/archive {ids?, all?, archived?}` (also reads),
  `/bookmark {ids, bookmarked?}` → `{changed, ids}` (kept for Undo).

### Search

`GET /tasks?q=…&limit=40`.

### Keni AI (Convex, `apple/iOSApp/Engine/KeniStore.swift`)

`ai:status`; `assistant:threads {wsId, paginationOpts:{numItems:20,cursor}}`;
`assistant:messages {threadId, paginationOpts:{numItems:30,cursor}}` (newest first; `changes:[{type,line,warn?,deps?,undoable?,state,stateNote?,…}]`);
`assistant:ask {wsId, question, threadId|null}` (action) → `{threadId}`; `assistant:renameThread`,
`assistant:deleteThread`; `assistant:setChangeStates {messageId, updates:[{index,state,note?}]}`.
Applying proposed changes is client-side: `apple/iOSApp/Engine/KeniApplier.swift` (743 lines, port of
the web's `apply.js`) — Android must port it. `ai:activityRecap {wsId, scope, lines, ids}` →
`{points:[{text,refs}]}`.

### Team, analytics, reports

- `GET /team?days=30|90|182|365&boards=a,b` (`mobile.ts:500-632`, `API/TeamModels.swift`) →
  `{manager, truncated, days, today, me, ai_on, people, records, tasks, boards, standup, deadlines, blocked, review, missing}`
  (members get only their own record).
- `POST /team/briefing {days?, boards?}` → `{points}` (owners/admins); `POST /tasks/:task/nudge {}`.
- 1:1 notes: `GET|POST /team/people/:user/notes`, `PATCH|DELETE /team/notes/:note`.
- Convex: `app:workspaceTasks`, `app:workspaceActivity {wsId, since?}`, `app:workspaceComments`,
  `app:activityRange {wsId, from, to}`, `reports:data {wsId, weeks, now, boardId, assigneeId, label}`.

### Settings and integrations (Convex)

`rest:listTokens/createToken/revokeToken`, `mcp:listConnections/revokeConnection/createApiKey`,
`webhooks:list/create/update/test/remove`, `slack:status/startInstall/configure`
(finishes at `taskeni://integration-done`), `github:connect/configure`,
`platform:icalStatus/createIcalFeed/revokeIcalFeed`, `share:list/create/revoke`,
`forms:forBoard/save/rotate`, `automations:list/save/setEnabled/remove`, prefs via
`sync:apply users/<me> {prefs:{…whole object…}}`.

`sync:apply` op: `{c, id, op:"put"|"del", f?}`, `c` ∈ workspaces, members, users, boards, lists,
series, tasks, comments, activity, notifications, invitations, categories, stars, votes, placements.

### Live updates

iOS polls; no WebSocket. An open board re-fetches every 20 s (backing off to 40/60 s when unchanged,
60 s after a failure, paused in background/offline). `refreshAll` on foreground/reconnect, at most
every 30 s. Android may use Convex WebSocket subscriptions with the device JWT (no server change).

## 4. Offline and caching (iOS)

- Snapshot `{home, inbox first page, boards, failedBoardAdds}` per account, loaded at launch.
- Board details in memory, LRU 8.
- Offline queue: quick-add creates only, FIFO, the item UUID is the `client_key`; enqueued on
  offline/timeout/429/5xx; 400/403/404 → failed and kept.
- Other edits optimistic with rollback + toast, not queued.

## 5. Push

- Register `POST /api/v1/devices/push {platform:"ios"|"macos", token:<hex 32-200>, environment, bundleId}`;
  remove `POST /devices/push/remove {token}`. **APNs only.**
- Payload built in `convex/push.ts:44-72`: `{title, body, url:"/b/<board>/t/<task>"|"/team…"|"/inbox", tag, badge}`.
- Web Push (VAPID, aes128gcm) also exists: `push:config` → `{publicKey}`, `push:subscribe {endpoint, p256dh, auth}`.
- FCM needs server work: an Android device table or provider column, a route accepting FCM tokens,
  `payloadFor`/`notify.ts` including them, FCM HTTP v1 sending from `pushNode` with a service
  account, cleanup on revoke, and `devices:link` accepting `"android"`.
- No-server-change options: a Web Push endpoint delivered via UnifiedPush (third party), or
  WorkManager polling of `/notifications` with local notifications.

## 6. Gotchas

1. `devices:link` platform is `"ios"`/`"macos"` only.
2. Push is APNs/Web Push only.
3. Apple and Google sign-in go through the browser flow on Android.
4. After the device-provider sign-in always call `devices:confirmDeviceSession`.
5. Re-linking revokes the old token, its push rows and sessions.
6. Two transports: REST for reads and common task edits, Convex `sync:apply` for board admin, list
   order, timer, profile/settings, Keni apply and workspace creation.
7. Labels in POST/PATCH are names; assignees ids (names/emails accepted).
8. Inbox cursor: fractional ms, pass back unchanged.
9. `/home` uses the workspace timezone; `/home/mine` takes `today` + `offset` (minutes east of UTC).
10. Write burst is 20 per token: batch inbox ops with `ids`/`all`.
11. Paths: `/b/<boardId>/t/<taskId>`, `/inbox`, `/team[/<userId>]`; custom scheme `taskeni://`; no App Links.
