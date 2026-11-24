# Inventory: Settings, Sign-in, demo/launch args, extensions, tests

Paths relative to `apple/`. Source of truth = code as of branch `claude/ios-rebuild-5e4c0f`. Backend = Convex; all Settings calls go through `ConvexClient` (`AppState.shared.session.convex()`), signed with the device token (`tk_…`). `sync.apply` ops = `ConvexClient.apply([op(collection,id,fields) | deleteOp(collection,id)])`.

Shared glue used everywhere in Settings (not in scope files, referenced): `tkConfirm` (confirm dialog, optional text field), `tkAlert`/`errorAlert`, `tkSheet`, `tkSwipe`/`TKSwipeAction`, `WebPicker`, `WebFormStyle`, `tkPage`, `TKSpinner`, `Avatar`, `Clipboard.copy`, `Haptics.*`, `ShareSheet`, `ToastMessage` via `AppState.shared.toast`, `PlatformImage` (`squareCropped(256)`, `jpeg(q)`), `TKPersonPicker`, `Platform.*`. Pages referenced but NOT in my files: `ImportView`, `TrashView`, `WorkloadView`.

---
## 1. Settings

### Navigation / shell
- `SettingsView(state:, isSheet:false, appOnly:false)` (SettingsView.swift:6). Opened from the account menu (`topbar.account` -> "Settings"), pushed inside current tab (Router `.section(.settings)`); also iPhone sheet (`isSheet`: no pull-to-refresh) and iPad "App" tab (`appOnly`: only Appearance, Quick add, Help, Sign out; other pages are separate tabs).
- On appear: `account.load()`; pull-to-refresh -> `account.load()` (not in sheet).
- Form = native grouped, `WebFormStyle`, nav title "Settings". `tkNativeRows` env = links draw own chevron.
- Page title via `.settingsPage(title)` (system nav bar title, inline when pushed).

### Settings root rows (in order)
1. **Profile card** (hidden if `appOnly`): NavigationLink -> ProfileSettingsView. Avatar 56 square, name (`account.me.name` ?? `home.me.name` ?? `linkInfo.userName` ?? "Not signed in"), email (`account.account.email` ?? `home.me.email`), role + title (`RoleTag.label(myRole)` + " · title"). ID `settings.profile`.
2. Section **Account**: (hidden pieces if appOnly)
   - Profile (icon person.crop.circle.fill, blue) -> ProfileSettingsView
   - Sign-in and security (lock.fill, green) -> SecuritySettingsView
   - Notifications (bell.badge.fill, red) -> NotificationSettingsView(state:)
   - **Appearance** WebPicker: Automatic / Light / Dark (`AppearanceChoice.allCases`) -> `account.setAppearance(choice)` (see Appearance below). Section header is "Appearance" when appOnly.
3. Section header = workspace name (hidden if appOnly):
   - Workspace (building.2.fill, peach; value = workspace name) -> WorkspaceSettingsView
   - Members (person.2.fill, teal; value = `memberIds.count`) -> MembersView
   - Plan (sparkles, yellow; value = `billing["planName"]`) -> PlanView
   - All workspaces (layout-grid, gray; value "N new" if `myInvitations` non-empty) -> WorkspacesView (switch workspace)
4. Section **Connected apps** (hidden if appOnly): Integrations (puzzlepiece.extension.fill) -> IntegrationsView; "API and agents" (chevron.left.forwardslash.chevron.right) -> DevelopersView.
5. Section **Quick add**: WebPicker "Default board": `state.defaultBoardID` get/set (AppState; persists in `prefs.defaultBoardID`/name), options = `state.boards` (id tag `Optional`), placeholder `state.prefs.defaultBoardName ?? "—"` when boards empty; disabled if boards empty. (Used by Quick Add, share extension, AddTaskIntent.)
6. Section (hidden if appOnly): Your data (square.and.arrow.down.fill, blue) -> DataSettingsView.
7. Section **Help** (external Links w/ arrow-up-right): Help center `https://taskeni.app/help`; Contact support `mailto:support@taskeni.app`; Privacy `https://taskeni.app/legal/privacy`; Terms `https://taskeni.app/legal/terms`.
8. **Advanced** (only after `showAdvanced`; revealed by 5 taps on the Version row, or VoiceOver custom action "Show advanced settings"): two sections:
   - "Server (advanced)": WebPicker Server (`ServerConfig.Mode`: Production / Local dev / Custom). Custom shows TextFields "Web app URL" (placeholder https://app.example.com) and "API site URL" (https://…convex.site), url keyboard. Non-custom shows read-only "Web app" URL (localDev appURL `http://localhost:3100`, production `https://app.taskeni.app`). Button **Apply**: custom requires both URLs parse via `ServerConfig.parseBaseURL` else inline error "Enter both URLs, like https://app.example.com."; saves `state.prefs.customAppURL/customAPIURL` (custom), `state.prefs.serverMode = mode`, calls `state.reloadServer()` (refreshLinkState, clearData, webRevision++, loadCache, refreshAll). Footer: local dev = `http://localhost:3100` + Convex site `http://127.0.0.1:3213` (Simulator only). Production API site: `https://intent-heron-742.convex.site`.
   - "Paste a token (advanced)": SecureField "tk_…"; **Save token** (disabled if empty) -> `state.saveManualToken(raw)` -> `TaskeniSession.saveManualToken` (normalizes, validates `tk_` format, Keychain-saves for `server.apiURL`, clears linked info), then refreshLinkState, clearData, removeCache, webRevision++, reload widgets, refreshAll. Message "Saved to the Keychain." or error text ("That doesn't look like a Taskeni token. It starts with tk_."). Row "Widgets and share extension": `SharedStore.isShared ? "Shared" : "Need App Group"`.
9. Last section: **Sign out** (only if `state.isLinked`; red, id `settings.signOut`) -> `tkConfirm` "Sign out of Taskeni on this device?" / "Unsent changes stay on this device." / destructive "Sign out" -> `await state.signOut()` then `dismiss()`. `AppState.signOut`: `PushRegistrar.unregister`, `session.revokeAndUnlink()` (removePush + revokeToken + unlink), clears all `WKWebsiteDataStore` data, refreshLinkState, clearData, removeCache, webRevision++, `afterUnlink` (AccountStore.reset, SharedStore.clearSnapshot, reload widgets, end timer Live Activities, badge 0), section = .home. RootView then shows WelcomeView because `isLinked` false. Then **Version** row (`BuildInfo.version`).
- Error alert: `errorAlert($error)` default title "Something went wrong".

### Appearance (Light/Dark/Automatic) and sharing with web
- `AppearanceChoice`: `system` ("Automatic", `UIUserInterfaceStyle.unspecified`), `light`, `dark`. rawValue = same strings the web stores.
- Stored two places: (a) account `users.prefs.theme` via `setPref("theme", .string(raw))` -> `sync.apply [users/<me.id> {prefs: <whole merged prefs object>}]` (prefs are written whole, like the web); (b) device `UserDefaults.standard["appearance"]` (applied at launch so app opens in right mode).
- `AccountStore.appearance` `didSet` writes UserDefaults and `applyAppearance()` (sets `overrideUserInterfaceStyle` on every window of every connected UIWindowScene, so sheets/alerts follow). `RootView.onAppear` also calls `applyAppearance()`.
- `load()` (app:bootstrap) reads `prefs.theme` and sets `appearance` if valid -> changes made on web arrive on next load.
- `setAppearance` optimistic: sets local first, then `setPref` (on failure setPref rolls back `prefs` only; the local appearance stays; alert shows error).

### ProfileSettingsView (ProfileSettingsView.swift)
- Photo block: Avatar 96. `PhotosPicker` ("Add photo"/"Change photo") -> loads Data -> `PlatformImage` -> `account.setAvatar(image)` (error "That picture couldn't be opened."). "Remove" (destructive, only if avatar) -> `setAvatar(nil)`.
- Fields (LabeledContent): Name (textContentType name), Job title (placeholder "Design lead", textContentType jobTitle), Email (read-only; footer "Contact support to change your email."), Time zone (`TimeZoneRow` -> searchable `TimeZonePicker`).
- Autosave (no Save button): on focus loss, on Return (`onSubmit`), on timezone change, on `onDisappear` if dirty -> `account.saveProfile(name:title:timezone:)` then toast "Saved" (checkmark.circle.fill). Blank name: not saved, field reverts to saved name (and `saveProfile` throws "Your name can't be empty." if reached). `dirty` = any of three differs from `account.me`. Prevents concurrent save (`saving`). Error alert title "Couldn't save the change". `fill()` copies from `account.me` once per user id.
- UI test identifier relied on: text field with placeholder "Design lead".

### SecuritySettingsView (SecuritySettingsView.swift)
- Section **Password** (shown unless `account.hasPassword == false`, i.e. hidden for Apple/Google-only accounts): "Change password" -> `ChangePasswordSheet` (tkPageCover). Footer "Other devices are signed out."
  - ChangePasswordSheet: SecureFields Current / New / Confirm; footer shows "The new passwords don't match." (danger) when mismatch, else "8 or more characters, with at least one letter and one number." Update enabled iff current non-empty && new.count >= 8 && new == again (client only checks length 8 + match; letter+number rule enforced by server). -> `account.changePassword(current:new:)` = action `account:changePassword {current,next}`; toast "Password changed"; dismiss. Cancel / Update toolbar. Spinner while saving.
- Section **Two-step verification**: Status On/Off (green/ink3).
  - Off: "Set up an authenticator app" -> `TwoStepSetupSheet`:
    - `.task`: `account.startTwoStep()` = mutation `account:startTotpSetup` -> `{secret, otpauthUrl}`.
    - Step 1: button "Add to an authenticator app on this iPhone" (openURL otpauth://), QR code (`QRCode.image` CoreImage QR, level M, scaled x8, a11y label "QR code to scan with an authenticator app on another device"), "Setup key" (secret grouped in 4s, selectable), "Copy setup key" (Clipboard + success haptic).
    - Step 2: "6-digit code" field (number keyboard, oneTimeCode, monospaced); auto-confirms when 6 digits typed; "Turn on" toolbar button (enabled iff 6 digits && !working). -> `account.confirmTwoStep(code)` = mutation `account:confirmTotpSetup {code}` -> `{codes}` then `load()`. On failure: error alert, code cleared. Success -> `BackupCodesView(first:true, embedded)` inside the sheet; toolbar Cancel becomes Done.
  - On: "New backup codes" -> `account.newBackupCodes()` = mutation `account:regenerateBackupCodes` -> shows BackupCodesView(first:false) sheet; "Turn off" (destructive) -> `tkConfirm` "Turn off two-step verification?" / "Enter the current code from your authenticator app." with field "6-digit code" -> `account.disableTwoStep(code)` = mutation `account:disableTotp {code}` + load; toast "Two-step verification is off". Footer: "N backup codes left." (`tfa.backupLeft`).
  - BackupCodesView: 2-col grid of codes (selectable), header "Two-step verification is on" / "New backup codes", footer "Save them somewhere safe; each works once and isn't shown again." (+ " Your old codes no longer work." when regenerated), `ShareLink` "Save or share codes" (text "Taskeni backup codes for <email>\n\n…\n\nEach code works once."), "Copy codes" (newline-joined + success haptic), Done.
- Section **Sessions**: "Sign out everywhere else" -> tkConfirm "Sign out everywhere else?" / "The web app and your other devices will ask you to sign in again." / "Sign out other sessions" (destructive) -> `account.signOutOtherSessions()` = action `account:signOutOtherSessions` (this device keeps working); toast "Signed out everywhere else". Footer "This iPhone stays signed in."
- Section **Delete account…** (destructive) -> `DeleteAccountSheet`: if you own any shared workspace (owner && memberIds.count > 1) shows only "Make someone else the owner of X and Y first." (list formatted) and no delete control. Else: field "Type your email address to confirm" (placeholder = email); button "Delete my account" enabled iff typed email (trim, lowercased) equals account email; -> `account.deleteAccount(confirmEmail:)` = mutation `account:deleteAccount {confirmEmail}` then `app.signOut()` + `reset()`; dismiss. Footer "Workspaces only you are in go too." (Also footer on row: "Removes you from every workspace.")
- `.task { account.load() }`.

### NotificationSettingsView (NotificationSettingsView.swift)
- Section "On this iPhone/iPad/Mac" (`Platform.deviceKind`): Toggle **Push notifications** (init `Preferences().notificationsEnabled`) -> `state.prefs.notificationsEnabled = on`; `PushRegistrar.shared.enable()` (prompts OS permission + registers) or `.unregister()`; then refresh `UNUserNotificationCenter` authorization status. If status `.denied`: button "Allow notifications in <Settings app name>" -> `Platform.openNotificationSettings()`.
- Section "What you're told about" (account-wide, shared with web; footer "Applies everywhere you use Taskeni."): four toggles, key -> title/detail; default ON when missing: `assigned` "Assignments"/"When someone assigns you a task."; `mentions` "Mentions"/"When someone types your name in a comment."; `comments` "Comments on tasks you follow"/"You follow tasks you comment on or are assigned to."; `deadlines` "Deadlines"/"On the day a task assigned to you is due." -> `account.setNotify(key,on)` = `setPref("notify", {…})`. Error alert title "Couldn't save the change".
- Section: "Mark all as read" -> `state.markRead(all:true)` + toast "All notifications marked read"; disabled when `state.unread == 0`; footer "Nothing unread." / "N unread."

### WorkspaceSettingsView (WorkspaceSettingsView.swift)
Role gating: `readOnly = !account.canManage` (owner/admin). Read-only shows footer "Owners and admins manage the workspace." and disables fields/pickers; hides picture buttons.
- Header: WorkspaceTile 48 (own avatar else owner's avatar), name; "Add picture"/"Change picture" (PhotosPicker) + "Remove" (managers) -> `account.setAvatar(image, workspace:true)` = `sync.apply [workspaces/<wsId> {avatar: data-URL | null}]`.
- Section General: Name (autosave like Profile), Time zone (TimeZoneRow), "New boards are visible to": `workspace` "Everyone here" / `private` "Only people I add" (stored `defaultVisibility`). Footer "Due dates and reminders use the workspace's time zone." Autosave on blur/Return/picker change/disappear -> `account.saveWorkspace(name:timezone:visibility:)` = `sync.apply [workspaces/<wsId> {name, icon: first letter uppercased, timezone, defaultVisibility}]` + load + `app.refreshHome()`; blank name reverts / throws "The workspace needs a name."; toast "Saved".
- Section Team: `SettingsStats` (Members = memberIds.count, Invited = pending invitations, Boards = non-archived boards, Private = private boards; from `app:workspaceCore`) + link "Members and invitations" -> MembersView.
- Section Keni AI (only if `ai["configured"] == true`): Toggle "Keni AI for everyone" (disabled unless canManage) -> `account.setAI(on)` = mutation `ai:setEnabled {wsId, enabled}` + `loadWorkspace()`. Footer "Catch-ups, task breakdowns, smart search and the assistant."
- Section Ownership (owner only): "Transfer ownership" (disabled if members < 2) -> `tkSheet` "New owner" `TKPersonPicker` of other members (name, title) -> after 0.3s `tkConfirm` "Make <name> the owner?" / "They can delete the workspace. You stay on as an admin." / "Transfer ownership" (destructive) -> `account.transferOwnership(to:)` = `sync.apply [workspaces/<wsId> {ownerId}]` + load; toast "<name> owns the workspace now". Footer "You stay on as an admin."
- Section: "New workspace" -> `NewWorkspaceSheet` (footer "You become its owner.").
  - NewWorkspaceSheet: "Workspace name", TimeZoneRow (default current workspace tz); Create disabled if blank -> `account.createWorkspace(name:timezone:)` (id `uid("ws")`, `sync.apply [workspaces/<id> {name, icon, timezone, defaultVisibility:"workspace"}]` then `switchWorkspace`), toast "<name> created". Error "Give the workspace a name."
- Section: owner -> "Delete workspace" (destructive): `tkConfirm` "Delete <name>?" / "Everything in it is removed for everyone. Type its name to confirm." with field "Workspace name"; mismatch -> error "Type the workspace's name exactly to delete it."; -> `account.deleteWorkspace()` = `sync.apply [deleteOp workspaces/<wsId>]` then `moveToAnotherWorkspace`. Non-owner -> "Leave workspace": `tkConfirm` "Leave <name>?" / "You lose access to its boards. The owner can invite you back." -> `account.leaveWorkspace()` = `sync.apply [deleteOp members/"<wsId>:<meId>"]` then move. Footer "Deleted for everyone, for good." / "You lose access to its boards."
- `moveToAnotherWorkspace`: first other non-invitedOnly workspace -> `switchWorkspace`; none -> `app.signOut()` + reset.
- `.task`: if workspace nil -> `account.load()`; then `account.loadWorkspace()`. Spinner while `ws` nil.

### WorkspacesView ("All workspaces", same file)
- Section "Invitations for you" (`myInvitations`): per invite: workspace name, "As <role> · from <inviter>"; **Join** -> `account.accept(inv)` = mutation `account:acceptInvitation {invitationId}` then `switchWorkspace(to: r.wsId)`; **Decline** -> `account.decline(inv)` = mutation `account:declineInvitation` + load. Spinner while working.
- Section "Your workspaces" (`memberWorkspaces` = not `invitedOnly`): row = tile, name, "N person/people"; trailing spinner / check (current) / RoleTag. Tap non-current -> `account.switchWorkspace(to:name:)`; toast "Now in <name>". A11y value "Current workspace", `.isSelected` trait. Footer "The app shows one workspace at a time. Tap another to switch."
- "New workspace…" -> NewWorkspaceSheet. `.task` + `.refreshable` -> `account.load()`.

### Switch workspace mechanics (`AccountStore.switchWorkspace`)
1. mutation `devices:link {wsId, deviceId: DeviceIdentity.id(), deviceName: Platform.deviceName, platform:"ios"}` -> `token`, `workspaceName`.
2. `client.signOut()` (old Convex session), `sync.apply [users/<me> {currentWorkspaceId}]` (best effort).
3. `app.switchLink(token:workspaceId:workspaceName:userName:)` (-> `session.relink`, refreshLinkState, defaultBoardID=nil, clearData, removeCache, webRevision++, reload widgets, refreshAll + `PushRegistrar.registerIfPossible`). Old token revoked server-side.
4. `reset()`, `load()`, `PushRegistrar.shared.registerIfPossible()`.

### MembersView (MembersView.swift)
- If `canManage`: "Invite people" row (users icon, plus) -> `InviteSheet`.
- Section "N member(s)": rows sorted owner, admin, member, guest, then name. Avatar, name (+ "(you)"), "title · email", role control. Role control: if canManage && role != owner && not me -> button (a11y label "<name>'s role: <Role>") opening `tkSheet` "<name>'s role" with TKMenuRows Admin ("Manages members and workspace settings"), Member ("Sees shared boards and makes their own"), Guest ("Only sees the boards they're added to"), checkmark on current -> `account.setRole(userId, role)` = `sync.apply [members/"<wsId>:<userId>" {role}]` + load; plus "Remove from workspace" (danger). Else plain RoleTag. Owners can't be changed/removed; can't change/remove self.
- Swipe trailing "Remove" (when `canRemove`: canManage, not me, not owner) -> `tkConfirm` "Remove <name>?" / "They lose access to every board here. You can invite them back." / "Remove" -> `account.removeMember(id)` = `sync.apply [deleteOp members/…]` + load; toast "<name> removed".
- Section "Workload" -> `WorkloadView()` (outside scope). Footer "Who has what on their plate this week and the next five, by person."
- Section "Invitations" (managers only): pending (`status == "pending"`) sorted by `sentAt` desc; empty "No invitations waiting."; row = email, RoleTag, status line: "The email didn't send. Resend it or share the link." (danger, `emailStatus=="failed"`), else "Expired" / "Expires <relative>" / "Invited". Swipe: Revoke (`account.revoke` = `sync.apply [invitations/<id> {status:"revoked"}]` + loadWorkspace), Resend (`account.resend` = `sync.apply [invitations/<id> {sentAt: now}]`). Context menu: "Copy invite link" (`account.inviteLink` = `server.appURL(path:"/invite/<token>")`; toast "Invite link copied"), "Resend email", "Revoke". Footer "Links last 7 days."
- InviteSheet: multiline "name@company.com" (autofocus), parse split on `, \n;`, lowercased, keep those containing "@" and "."; footer "Separate several with commas."; Role picker Member / Admin / Guest with footers ("Admins manage members and workspace settings." / "Guests only see the boards they're added to." / "Members can see shared boards and make their own."). Send disabled if no valid emails -> `account.invite(emails, role)` = `sync.apply [invitations/<uid("inv")> {wsId,email,role}] x N` + loadWorkspace; toast "Invitation sent to <email>" / "N invitations sent".
- `.task` + refreshable -> `account.load()`.

### PlanView (read-only; PlanView.swift)
- Data: `account.billing` (`billing:status {wsId}`), `account.ai` (`ai:status {wsId, now}`); `.task`/refresh -> `loadWorkspace()`. Spinner until billing.
- Plan card: icon by plan (business building.2.fill/lavender, pro sparkles/peach, else leaf.fill/green), `planName` (default "Free"), workspace name. "Status": no subscription -> "Active" if `complimentary` else hidden; `trialEnd` -> "Trial until <date>"; `currentPeriodEnd` -> "Ends <date>" if `cancelAtPeriodEnd` else "Active until <date>, then renews"; else "Active". "Members": `billing.members` ?? members count.
- Keni AI section (if `ai.configured`): "Keni AI" On/Off; if `used`/`allowance` > 0: "Credits this month: X of Y" + TKBar (danger when used >= allowance); "Extra credits" (`topup` > 0); "Out of credits until next month." if `exhausted`. No purchase/upgrade/billing actions on iOS (no StoreKit/Stripe links).

### IntegrationsView (IntegrationsView.swift; helpers IntegrationHelpers.swift)
Data `load()` (also on refresh): `slack:status {wsId}`, `platform:icalStatus`, `app:workspaceCore {wsId}` (boards for config; non-archived, sorted by name; private flag).
- **Slack**: status nil -> spinner; `slackAvailable != true` -> "Slack isn't set up on this server yet."; not connected -> managers see "Connect Slack", others "Slack isn't connected. Ask an owner or admin to connect it."; connected -> "Connected to <team>", "Posts to #<channel> · connected <relative>", tag Connected, link "What gets posted" (value "N events · all shared boards | N boards") -> `SlackConfigView`; managers: "Disconnect Slack" (destructive; confirm "Disconnect Slack?" / "Taskeni stops posting to #<channel>.").
  - Connect: mutation `slack:startInstall {wsId, app:true}` -> `url`; `IntegrationAuth.shared.run(url)` = `ASWebAuthenticationSession` (callback scheme `taskeni`, non-ephemeral so Safari cookies shared) ends on `taskeni://integration-done?kind=…&result=connected|cancelled|expired|error`. Results: connected -> toast "Slack connected. Pick what gets posted."; cancelled -> nothing; expired -> "The request expired. Start again from here."; other -> "Slack didn't connect. Try again." then `load()`. `AppState.open` ignores stray `integration-done` URLs.
  - Disconnect: mutation `slack:disconnect {wsId}`; toast "Slack disconnected".
  - SlackConfigView (read-only form disabled unless canManage): toggles for `events` from `slackEvents` labels `task.created` "New tasks", `task.moved` "Tasks moved", `task.completed` "Completed", `comment.created` "Comments"; "All boards everyone can see" toggle (off -> board multi-select list with lock icon for private; initial selection = non-private boards; Save disabled if none picked; red footer "Pick at least one board, or post from all boards."); picker "Add tasks to" ("Starred or first board" = "" or board) under "Create task from Slack" (footer "Created as the member with the Slack user's email."). Save -> mutation `slack:configure {wsId, events[], boardIds[] ([] = all), defaultBoardId|null}`; toast "Slack settings saved".
- **GitHub**: not connected -> managers "Connect GitHub" (mutation `github:connect {wsId}` -> `{webhookUrl, secret}` -> `GitHubSetupSheet`), others "GitHub isn't connected. Ask an owner or admin to connect it."; connected -> "Webhook connected / Since <relative>", toggle "Complete tasks when a linked PR merges" (`github:configure {wsId, autoComplete}`; disabled unless canManage), copy row "Payload URL" (`webhookUrl`), managers: "Make a new secret" (confirm "Make a new webhook secret?" / "Paste the new one into GitHub." -> `github:connect` again, shows sheet) and "Disconnect GitHub" (confirm "Disconnect GitHub?" / "Remove the webhook in GitHub too." -> `github:disconnect {wsId}`; toast "GitHub disconnected"). Footer "Mention a task key like TSK-12 in a pull request to link it."
  - GitHubSetupSheet: warning "Copy the secret now…", 6 numbered steps (repo Settings -> Webhooks -> Add webhook; payload URL; application/json; secret; select Pull requests; Save), copy rows Payload URL + Secret; `interactiveDismissDisabled`; Done.
- **Calendar feed** (`platform:icalStatus`): enabled -> "Calendar link: On", "Get a new link" (confirm "Get a new calendar link?" / "Calendars using the old link stop updating.") and "Turn off" (destructive; confirm "Turn off the calendar link?" / "The link stops working and subscribed calendars stop updating." -> mutation `platform:revokeIcalFeed`, toast "Calendar link turned off"); disabled -> "Create calendar link" (mutation `platform:createIcalFeed` -> `url` -> `CalendarFeedSheet`: "Subscribe in Calendar" via `webcal://` URL, copy row, ShareLink, steps for Google Calendar/Outlook/Mac Calendar; non-dismissable until Done). Footer "Lost the link? Get a new one." / "Your assigned tasks in your calendar app."
- Helpers: `IntegrationCopyRow` (value shown selectable monospaced; Copy button with glyph swap copy->check 1.6s, success haptic, a11y "Copy <label>"/"Copied"), `IntegrationSteps` (numbered, markdown `**bold**`), `IntegrationTag` (chip), `IntegrationDates.relative(ms)` ("never" if nil/0), `IntegrationAuth`.

### DevelopersView ("API and agents"; DevelopersView.swift)
Load: `slack:status` (only for `siteUrl`, trailing slash trimmed -> `site`), `mcp:listConnections`, `rest:listTokens` (sorted by `createdAt` desc), `webhooks:list {wsId}` (managers only).
- **Agents (MCP)**: copy row "MCP server URL" = `site + "/mcp"`; disclosures Claude (3 steps), ChatGPT (3 steps), Claude Code (`claude mcp add --transport http taskeni <url>` + hint), Cursor (`.cursor/mcp.json` snippet). Connections list (name or "API key"/"Agent", "API key|Signed in · last used <rel>", tag "Read & write" (scope `tasks:write`, peach) / "Read" (blue)); swipe "Disconnect" -> confirm "Disconnect <name>?" / "It loses access right away." -> mutation `mcp:revokeConnection {id}`; toast "Agent disconnected". Empty: "No agents connected yet." Button "Create agent API key" -> `AgentKeySheet`: name field (placeholder "Claude Code on my laptop"; default "Agent key"), Access picker Read only / Read & write -> action `mcp:createApiKey {name, scopes:["tasks:read"(+"tasks:write")]}` -> shows `apiKey` + full `claude mcp add … --header "Authorization: Bearer <key>"` copy rows; "Copy it now. It isn't shown again."; non-dismissable until Done.
- **API tokens**: personal tokens (non-device) rows: name, "<workspace name|Another workspace> · <prefix>… · last used <rel>", tag Read/Read & write. Swipe: Revoke (confirm "Revoke <name>?" / "Anything using it stops working right away." / "Revoke token" -> mutation `rest:revokeToken {id}`, toast "Token revoked"), Copy (copies prefix only; toast "Token prefix copied"). Empty "No tokens yet." Button "Create token" -> `TokenSheet`: name (placeholder "Weekly report script"; Create disabled if blank), Workspace picker (`memberWorkspaces`, default current), Access Read / Read & write -> mutation `rest:createToken {wsId, name, scope:"read"|"write"}` -> `token` shown once.
- **Signed-in devices** (tokens that are device tokens: server flag `device`, or name suffix " · iPhone/iPad app" / " · Mac app"): name before " · ", "This device" (prefix match with Keychain token's first 9 chars) / "Last used <rel>"; swipe "Sign out" (not on this device) -> confirm "Revoke <name>?" / "The app on that device signs out and stops getting notifications." / "Sign that device out" -> `rest:revokeToken`; toast "Device signed out". Section hidden if none.
- **Webhooks**: non-managers: "Ask an owner or admin to set up webhooks." Managers: list of hooks (url middle-truncated, tag Active/Paused, "N events") -> `WebhookDetailView`; "Add webhook" only if fewer than 10.
  - AddWebhookSheet: URL field (placeholder https://example.com/taskeni; footer "Gets a POST for each event you pick. Must use https://."), Events toggles (all selected by default; server-provided `events` list; Add disabled if URL blank or no events) -> mutation `webhooks:create {wsId, url, events[]}` -> `secret` shown once + "Taskeni-Signature: t=<unix>,v1=<hex HMAC-SHA256 of "<t>.<body>">" copy row.
  - WebhookDetailView: copy URL, "Signing secret" `secretHint`, Toggle Active (`webhooks:update {id, active}`), Events toggles (`webhooks:update {id, events}`; error "Keep at least one event, or pause the webhook." if emptying), "Send a test event" (`webhooks:test {id}`; disabled unless active; toast "Test event sent"; reload after 2s), "Recent deliveries" (tag ok green/pending amber/failed danger, event, "HTTP code · N attempts · <rel>", lastError up to 3 lines; empty "None yet. Send a test to check your endpoint."), "Delete webhook" (confirm "Delete this webhook?" / "Deliveries to <url> stop, and its delivery log is removed." -> `webhooks:remove {id}`; toast "Webhook deleted"; dismiss). Reload via `webhooks:list` and find by id.
- **REST API**: copy "Base URL" = `site + "/api/v1"`; disclosure "Endpoints" (8 static rows: GET /me, /boards, /boards/:board/summary, /tasks?mine=1&due=today|week|overdue&board=…&q=…, /tasks/:task; POST /tasks; PATCH /tasks/:task; POST /tasks/:task/comments); copy "Example" curl with `Authorization: Bearer tk_…`. Footer "Rate-limited per token."

### DataSettingsView ("Your data")
- "Download my data" -> `account.exportMyData()`: queries `app:workspaceCore`, `app:workspaceTasks`, `app:workspaceComments` (args wsId), `app:myNotifications`; builds JSON {exportedAt, profile, workspaces[{id,name,role}], assignedTasks[{key,title,board,dueDate,done}] (assigned to me), comments (mine: task key, body, at), notifications}; writes `taskeni-my-data.json` to temp dir. Footer "Your profile, tasks and comments, as JSON."
- "Export <workspace name>" -> `account.exportWorkspace()`: `workspaceCore`, `workspaceTasks`, `workspaceComments`, `workspaceActivity` + workspace + members; file `taskeni-<slug(ws.name)>.json`. Footer "Attachments aren't included."
- Result handed to `ShareSheet` (iOS: `UIActivityViewController`, medium/large detents; macOS: NSSavePanel in Downloads). Buttons disabled while one runs (spinner). Error alert title "Couldn't export".
- "Import from Trello or a Taskeni file" -> `ImportView` (outside scope). Footer "From Trello or a Taskeni export."
- "Trash" -> `TrashView` (outside scope). Footer "Deleted tasks stay here for 30 days, so you can put them back."

### Role / plan gating summary
- `canManage` = owner|admin; `isOwner`. Gated: workspace edit fields, picture, Keni AI toggle (visible to all when configured), Integrations connect/disconnect/configure (non-managers see read text; GitHub toggle/Slack config disabled), webhooks section (managers only), Members invite/invitations/role change/remove, Ownership/Delete (owner) vs Leave (non-owner).
- Roles: owner, admin, member, guest (guest = "only sees boards they're added to"). Plans: `free` / `pro` / `business`; read-only display; no plan-based gating of other Settings rows in iOS code.
- `hasPassword == false` hides Password section.
- Apple/Google accounts: no password section; 2FA still available.

---
## 2. Sign-in (App/SignIn)

Root gate: `RootView` shows `MainShell` if `state.isLinked` else `WelcomeView`; crossfade. `state.isLinked` = Keychain token present (`session.isLinked`). No web view is used for sign-in in the iOS app (header comment says "all native"). There is NO web-link path in WelcomeView; `AppState.link(_:from:)` (BridgeMessage.Link from a web page, same-origin check) still exists in AppState for the macOS/legacy web bridge and the `OAuthHandoff` doc describes a web-driven Google path, but iOS WelcomeView only uses `SignInFlow`.

### Entry points (WelcomeView.swift)
- Marketing column: brand mark + "Taskeni"; headline "Your team's work, on one board everyone reads." (display 38 / 52 on iPad); 4 feature rows: "Your day at a glance", "Add tasks in a second" ("Write brief fri 3pm !high"), "Every board, every view", "Never miss a mention". If `server.mode != .production`: footer "Server: <label> (<host>)".
- Pinned bottom stack (disabled while `flow.busy`):
  1. **Apple**: iOS = Apple's `SignInWithAppleButton(.continue)` (50pt, black/white by color scheme, `.id(colorScheme)`). onRequest -> `flow.prepareApple(request)` (scopes fullName+email, nonce = SHA256(raw 32-byte hex), `provider="apple"`); onCompletion -> `AppleIDSheet.Credential(result)` -> `flow.completeApple`. (macOS: plain button -> `flow.oauth("apple")`, a11y "Continue with Apple".) Also `flow.apple()` custom-control path exists (AppleIDSheet.run) but unused by WelcomeView on iOS.
  2. **Google**: `GoogleButtonStyle` ("Continue with Google", asset `GoogleG`) -> `flow.oauth("google")`.
  3. **Email**: "Continue with email" -> sheet `EmailSignInSheet(startAs: .signIn)`.
  4. "New to Taskeni? Create an account" -> `EmailSignInSheet(startAs: .signUp)`.
- Overlays: `SigningInView` (pulsing mark; "Continuing with Apple/Google"/"Signing you in"; "Finish in the window that opens." / "Setting up Taskeni on this <device>…") while `flow.provider != nil` or `step == .finishing`. Error alert title "Couldn't sign in" (when email sheet not open). Sheet for `flow.needsMore` (second step / choose workspace / create workspace) when email sheet isn't open. On `state.isLinked` true, email sheet dismissed.
- Manual token path: only hidden Advanced in Settings, which requires being signed in already (Settings unreachable from WelcomeView) — in practice used by `--token` debug launch arg and UI tests. Server switch likewise only in Settings Advanced and `--server` launch arg; signed-out Welcome only displays the server label.

### Email sheet (EmailSignInSheet.swift) modes
- `Mode`: `.signIn`, `.signUp`, `.forgot`, `.resetCode`; title Sign in / Create account / Reset password.
- Fields: signUp "Your name"; email (username content type, keyboard email) for all except resetCode; password for signIn/signUp (textContentType password/newPassword); resetCode: "8-digit code" + "New password".
- Validation (`canSubmit`): email contains "@" and "."; signIn needs non-empty password; signUp needs strong password (>= 8, has letter, has digit) + non-empty name; forgot = email ok; resetCode = code.count >= 6 && strong new password.
- Footers: signUp "8 or more characters, with at least one letter and one number. We'll email you to confirm your address."; forgot "We'll email you an 8-digit code."; resetCode "Enter the code we sent to <email>. Your other devices will be signed out."
- Buttons: submit titled Sign in / Create account / Send code / "Set password and sign in"; links: "Forgot your password?", "New to Taskeni? Create an account", "Already have an account? Sign in", "Back to sign in". Return key chaining (name -> email -> password -> submit). Cancel -> `flow.reset()` + dismiss. Error text inline in danger color (`flow.error`).
- submit: signIn -> `flow.signIn`; signUp -> `flow.signUp`; forgot -> `flow.requestReset` (true -> mode=.resetCode); resetCode -> `flow.reset(email:code:newPassword:)`.
- When `flow.needsMore` the sheet content swaps to `SignInNextStep`.

### SignInNextStep (same file)
- `.secondStep(email)`: field "6-digit code or backup code" (oneTimeCode, monospaced); auto-verify when exactly 6 digits typed (and length 6); "Continue" disabled if code.count < 6 or busy; footer "Enter the code from your authenticator app for <email>. No app? Use one of your backup codes." -> `flow.verify(code)`.
- `.chooseWorkspace(list, current)`: list "Open which workspace?" with tile + name + "Last used" label for `current`; footer "You can switch any time in Settings > All workspaces." tap -> `flow.choose`.
- `.createWorkspace(name)`: header "Welcome to Taskeni" / "Welcome, <first name>"; "Workspace name" (prefilled "<First>'s team"), TimeZoneRow; "Create workspace" (disabled if blank/busy); footer "A workspace holds your team's boards. You can invite people once it's made." -> `flow.createWorkspace(name:timezone:)`.
- default (.start/.finishing): spinner. Toolbar Cancel -> `flow.reset()`.

### State machine (`SignInFlow`, SignInFlow.swift:12)
- `Step`: `.start` -> `.secondStep(email)` | `.chooseWorkspace([WorkspaceChoice], current)` | `.createWorkspace(name)` -> `.finishing` -> (linked) reset to `.start`. Flags: `busy`, `provider` ("google"/"apple" while sheet up), `error`.
- `run(work)`: busy=true, error=nil; `work()` returns `NativeAuth.Stage`; `.cancelled` failure -> silent; other errors -> `error = errorText`. Then `advance(stage)`:
  - `.secondStep(email)` -> step `.secondStep`.
  - `.ready(workspaces, current, onboarding, name)`: empty -> `.createWorkspace(name)`; `current` found, or exactly one workspace -> `finish` automatically; else `.chooseWorkspace`.
- `finish(workspaceId, name, isNew)`: step=.finishing; `auth.link(workspace:deviceId:deviceName:platform:)` = mutation `devices:link` with the sign-in session, then `auth:signOut` (sign-in session ends; app runs on device token); `app.switchLink(token:workspaceId:workspaceName:userName:nil)`; if `isNew` -> `setUpNewWorkspace()` (`AccountStore.load`, create board "Getting started" from `BoardAdmin.templates` "general" with `BoardStyle.palette[8]`, visibility workspace; `users/<me> {onboarding: null}`; `AppState.refreshAll`); success haptic; `reset()`. Failure -> step `.start`, error.
- Paths into `run`:
  - Email: `NativeAuth.signIn/signUp` = action `auth:signIn {provider:"password", params:{email,password,flow:"signIn"|"signUp"(+name)}}` (tokens at `result.tokens.token`; missing -> "That email and password don't match. Check them and try again.").
  - Reset: `requestReset` = `auth:signIn {provider:"password", params:{email, flow:"reset"}}` (emails 8-digit code); `reset` = flow `"reset-verification"` with `code`,`newPassword` -> signed in.
  - Google (and Apple on Mac): `oauth(provider)`: `auth.oauthStart` = `auth:signIn {provider, params:{redirectTo:"/oauth/done?app=ios&path=%2Fsignin"}}` -> `{redirect, verifier}` -> `OAuthHandoff.startURL` (`<appURL>/oauth/start?u=<encoded backend URL>`) opened in `SystemSignInSheet` (`ASWebAuthenticationSession`, callback scheme `taskeni`, shares Safari cookies); callback `taskeni://auth-callback?code=…` -> `auth.oauthFinish(callback, verifier)` = `auth:signIn {params:{code}, verifier}`. Nil callback -> `.cancelled`.
  - Apple (iOS native): `appleNative(identityToken, rawNonce, name)` = `auth:signIn {provider:"apple-native", params:{identityToken, nonce(raw), name?}}`. Name only provided by Apple the first time.
  - Second step: `auth.verifySecondStep(code)` = mutation `account:verifySecondStep {code}` using session token, then re-evaluates stage.
  - New workspace: `auth.createWorkspace(id: AccountStore.uid("ws"), …)` = `sync.apply [workspaces/<id> {name, icon, timezone, defaultVisibility:"workspace"}]`.
- Server switch affects `NativeAuth(server:)`; `reset()` recreates `NativeAuth` with current `AppState.server`.
- `AppState.open(url)` ignores stray `taskeni://auth-callback…` and `taskeni://integration-done…` URLs.

---
## 3. Demo / launch arguments (App/AppState.swift ~1053-1330; all `#if DEBUG` only)

Init order (AppState.swift:209): `if loadDemoDataIfRequested() { return }` (demo mode skips cache load, pending refresh) else `applyDebugLaunchOptions()` then `loadCache()`.

### applyDebugLaunchOptions (non-demo, real backend)
- `--server <production|local|custom>` (`ServerConfig.Mode` raw): sets `prefs.serverMode`, `refreshLinkState()`. `local` = app `http://localhost:3100`, API `http://127.0.0.1:3213`.
- `--token <tk_…>`: `session.saveManualToken`, `refreshLinkState()` (links device without sign-in UI).
- `--section <v>`: only `inbox`, `search`, `boards`, `quickadd` (= `showQuickAdd = true`); others ignored.
- `--open <path>`: `DispatchQueue.main.async { openWebPath(path) }` (same routing as tapped link: `/b/<id>`, `/b/<id>/t/<task>[#c-<comment>]`, `/inbox`, `/my`, `/search`, `/reports`, `/activity`, `/team[/today|boards|insights|<person>]`, `/boards`, `/members`, `/new`, `/keni`, `/settings`, default Home).

### loadDemoDataIfRequested (needs `--demo-data`)
- `--demo-data`: `isDemo = true`, `isLinked = true`, no network. `linkInfo` = ws_demo "Taskeni Team", user "Priya Shah". Populates: 3 boards (Marketing id `b_marketing` default, Website `b_website`, Operations `b_operations` private); `HomeData` (today; counts overdue 2/today 3/upcoming 4/later 2/doneToday 2; overdue: TSK-9 "Send October invoices" high, TSK-11; due today: TSK-12 "Write the launch brief" urgent 15:00, TSK-15, TSK-17; upcoming TSK-20/21/24/26; later TSK-30/31; board glances; unread 3); inbox (4 notifications: mention, assigned, comment, deadline); 5 people (Priya, Marco, Dana, Jun, Amara); a board detail JSON (lists To do / In progress / Done, labels Launch/design/Copy) assigned to all three boards; `demoBoardTasks(boardId)` returns 6 cards (more with scale); `demoDetail(key)` builds a full TaskDetail for any home task (description, checklist, subtasks, blocked_by, estimate 120/tracked 75 min, file launch-notes.pdf, 2 comments, activity).
- `--demo-scale N` (with demo-data; clamped 0...5000): ~N Inbox rows (every kind, 1/4 unread, some archived/bookmarked, comments) and N cards on Marketing board (varied due dates/priorities/people/labels/checklists) for profiling.
- `--demo-many-boards`: adds 9 extra boards (Content calendar, Customer support, Design studio, Hiring pipeline, Product launch, Partnerships, Research, Finance, Events) to home boards.
- `--section <v>` valid values with demo data (AppState.swift:1152):
  - `inbox` -> section .inbox; `search` -> .search; `boards` -> .boards; `settings` -> .settings; `task` -> `homePath=[.task("TSK-12")]`; `board` -> `.board("b_marketing")` (MainShell adapts to Boards tab + `.board` push); `team` -> .team; `reports` -> .reports; `activity` -> .activity; `mytasks` -> .myTasks; `members` -> .members; `analytics` -> .analytics; `account` -> `showSettings = true` (Settings sheet); `keni` -> `showAssistant = true`; `searchsheet` -> `router.showSearch = true`; `quickadd` -> `showQuickAdd = true` with `quickAddDraft = "Write brief tomorrow 3pm !high #design @priya"`; `home` and anything else -> default Home (no-op).
  - Workspace pages (settings, team, activity, reports, analytics, members) are pushed from Home by MainShell's `adapt`.
- `--demo-data` does not use `--server`/`--token`/`--open` (they're only in applyDebugLaunchOptions, skipped by the early return).
- Non-app launch args used by tests: `-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityL|AccessibilityXXXL` (system), orientation set via `XCUIDevice.shared.orientation`.

---
## 4. Widgets, Live Activity, share extension, App Intents

### Targets / bundle (iOS/TaskeniWidgets/TaskeniWidgetsBundle.swift)
`@main TaskeniWidgetsBundle`: `DueTodayWidget`, `DueCountsWidget`, `QuickAddWidget`, `QuickAddControl`, `TimerLiveActivity`. Share ext = `com.apple.share-services`, activation: 1 web URL or text. Widgets = `com.apple.widgetkit-extension`. Info.plist carries `$(TASKENI_APP_GROUP)` / `$(TASKENI_KEYCHAIN_GROUP)` (blank without paid team; `SharedStore.isShared` = group configured).

### Data plumbing
- `SharedStore` (TaskeniKit/Shared/SharedStore.swift): App Group `UserDefaults` (suite = `BuildInfo.appGroup`, falls back to `.standard`), container dir, key `widgetSnapshot` JSON. `WidgetSnapshot {updatedAt, today (YYYY-MM-DD), tasks:[TaskSummary], appURL}`; computed `open` (not done), `overdueCount` (open with dueDate < today; nil due counts as today), `dueTodayCount`.
- App writes snapshot in `AppState.publishWidgets()` (AppState.swift:911): tasks = `home.overdue + home.dueToday`; writes only if changed or snapshot >= 5 min old; reloads kind `"DueToday"` timelines only if tasks changed. Also `WidgetCenter.reloadAllTimelines()` on link/switch/saveManualToken/signOut; `SharedStore.clearSnapshot()` on unlink.
- Widget loading (`DueProvider.loadWithSource`): snapshot if `today == QuickAdd.today()` and < 10 min old -> fresh; else live fetch with `TaskeniSession().api().myTasks(due:.today)` (shared Keychain token), saves snapshot; else older snapshot; else nil (linked flag = snapshot != nil || session.isLinked). Timeline policy `.after(min(now + (fresh ? 60 : 30) min, tomorrow 00:01))`. Placeholder entry: 3 sample tasks (TSK-12, TSK-15, overdue TSK-9). `getSnapshot` uses placeholder in preview.

### DueToday widget (`kind "DueToday"`, "Due today", "See your tasks due today and overdue, and tick them off right here.")
- Families: `.systemSmall`, `.systemMedium`, `.systemLarge`. Container background `Theme.background`.
- Unsigned/no snapshot: mark + "Sign in to Taskeni to see what's due."; tap -> `taskeni://open?path=/home`.
- Small: big count (`open.count`, 40pt, accentable), mark; caption "N overdue" (danger) or "due today"; first open task title (2 lines) or "All clear" (success). `widgetURL` = first task (`DeepLink.openPath("/b/<boardId>/t/<id>")`) else `/home`.
- Medium (default): `ViewThatFits` rows 4/3/2/1. Large: rows 8..3. List layout: header = count + "due" + "· N overdue" + mark; empty: "Nothing due today" (check icon). Each row: **interactive circle button** `Button(intent: WidgetCompleteTaskIntent(key:))` (a11y "Mark <title> done", 32pt hit) + `Link` to task deep link with title, trailing "Late" (danger, due < today) or due time (`dueTime`). "+N more" when truncated. Whole-widget URL `/home`.
- `WidgetCompleteTaskIntent(key)` (iOS/Common/SharedIntents.swift): optimistic: sets `done=true` on the snapshot's task and saves; `TaskeniSession().requireAPI().setDone(key, true)`; `WidgetCenter.reloadAllTimelines()`. Runs in widget process using shared Keychain token. Not discoverable.

### DueCounts widget (`kind "DueCounts"`, "Due & overdue", Lock Screen)
- Families `.accessoryCircular` (count = due+overdue with caption "N late"/"due", falls back to count + symbol at large text), `.accessoryInline` ("N due · N overdue" with checklist symbol), `.accessoryRectangular` (default): "Taskeni" label, "N due today", "N overdue". `widgetURL` `/home`. a11y "N tasks due today, N overdue". Uses `dueTodayCount`/`overdueCount`; 0 when no snapshot.

### QuickAdd widget (`kind "QuickAdd"`, "Quick add", "Add a task in one tap.")
- Families `.systemSmall` (yellow `#FBE77C` card full-color only; mark, "Quick add" label with plus.circle.fill, hint "tomorrow !high #label"; ink `#1B1A14`) and `.accessoryCircular` (plus glyph). `widgetURL = taskeni://quick-add`. Static timeline `.never`.
- `QuickAddControl` (ControlWidget iOS 18+, kind `app.taskeni.ios.quickadd`, "Taskeni quick add"): `ControlWidgetButton(action: OpenQuickAddIntent())`, label "Quick add" (plus.circle).

### Live Activity (`TimerLiveActivity`; attributes `TimerActivityAttributes{taskKey, taskTitle, boardName?}`, state `{startedAt: Date}` in TaskeniKit/Shared/PushPayload.swift)
- Started/ended by app `TimerActivityController` (iOS/Taskeni/Support): `start(TimerInfo{taskKey,taskTitle,boardName,startedAt})` (skips if already running for that key; ends others), `endAll()`, called from `TimerStore` (App/Task/TimerStore.swift:182) and on sign-out. 
- Lock Screen: mark + "<KEY> · <board>", task title (2 lines), live `Text(timerInterval:)` count-up 30pt monospaced, round Stop button (`StopTimerIntent(taskKey:)`, a11y "Stop timer"); tint `Theme.background`; `widgetURL = taskeni://task?key=<KEY>`.
- Dynamic Island: expanded leading = timer glyph + key (yellow), trailing = live elapsed, bottom = title + "Stop" button (`StopTimerIntent`); compact leading = timer glyph; compact trailing = elapsed text (iOS 27: hides to ring when `isDynamicIslandLimitedInWidth`); minimal = `TimerRing` (progress ring over current hour with timer glyph; a11y "Timer for <title>"); keyline yellow; same widgetURL.
- `StopTimerIntent: LiveActivityIntent` (hidden): posts `Notification.Name.taskeniStopTimer` with the key on main, then ends matching `Activity<TimerActivityAttributes>` immediately. NOTE: grep found no iOS/App observer of `.taskeniStopTimer` (only `NativeBridge.swift:262` definition and the intent's post; macOS uses `StatusItemController.stopTimer`), so on iOS today the stop button ends the Live Activity but the server timer isn't visibly stopped by this code path. Rebuild must wire it (e.g. stop timer via API in the intent or handle the notification).

### Deep links (`DeepLink` in TaskeniKit/QuickAdd/TaskDraft.swift:50, scheme `taskeni`)
- `taskeni://add?title=&description=` (-> quick add with draft title), `taskeni://task?key=` (open task), `taskeni://open?path=` (web-style path -> `Router.openWebPath`), `taskeni://quick-add`. Other: `taskeni://auth-callback` and `taskeni://integration-done` (ignored by `AppState.open`). Non-taskeni URLs on app origin -> `openWebPath(url.path)`, else open externally. Entry: `.onOpenURL { state.open($0) }` and `.taskeniOpenURL` / `.taskeniShowQuickAdd` notifications (TaskeniApp.swift:16-22; quick add only if linked).

### Share extension (`ShareViewController` + `ShareModel`/`ShareView`, iOS/TaskeniShare)
- Input: first non-empty attributed title, content text, URL (`public.url`, also string URL) and plain text from `NSExtensionItem` attachments; file URLs ignored; single-line text + URL => text becomes title. `SharedContent.draft(title:text:url:)` -> title (fallbacks: first line of text, "Read <host>", URL string, "Shared item"; truncated to 500 chars) and description (URL, then remaining text).
- UI (NavigationStack "Add to Taskeni", Cancel -> cancels request): editable title (1-5 lines, autofocus), link chip (host) or details preview (4 lines); "Due" chips: No date / Today / Tomorrow / Next week (coming Monday; a week out if today is Monday) (`ShareModel.Due`, local YYYY-MM-DD); "Board" chips (only if > 1 board; `api.boards()`, lock icon for private, board tile) default `prefs.defaultBoardID`; status line (success/error); bottom button "Add to <board name>" (spinner "Adding…"), disabled unless linked && board chosen && title non-empty && not sending.
- Send: `session.api().createTask(NewTask(board, title, description?, dueDate?))` -> "Added <KEY>" then complete after 0.6s; errors shown inline. Not linked / no board: "Open Taskeni and link your account first, then share again." (if `SharedStore.isShared`) else "Sharing to Taskeni needs this build to be signed with an App Group (see apple/README.md)." Needs shared Keychain token (App Group + keychain group). Cannot open app from extension.

### App Intents (Shared/TaskeniIntents.swift, compiled in iOS + macOS; iOS/Common/SharedIntents.swift in app + widget)
- `BoardEntity` (AppEntity, id+name) with `BoardQuery` (EntityStringQuery over `api.boards()`), `TaskPriorityOption` (low/medium/high/urgent AppEnum).
- `AddTaskIntent` "Add Task": params Title (prompt "What's the task?"), Board (optional; default = `prefs.defaultBoardID` else first board; error "Pick a default board in Taskeni Settings first."), Due Date, Priority; uses `QuickAddService.create(title, boardID:, api:, dueDate: ymd, priority:)` (title understands quick-add syntax); returns task key + dialog "Added <KEY>: <title>".
- `ShowTasksDueTodayIntent` "Show Tasks Due Today": `api.myTasks(due:.today)`, open tasks; dialog "Nothing due today." / "1 task due today: …" / "N tasks due today: <up to 5 joined by ;>"; returns titles.
- `OpenTaskIntent` "Open Task" (`openAppWhenRun`): key (uppercased) -> `api.task(key)` -> posts `.taskeniOpenURL` with `server.taskURL(boardId:taskId:)`.
- `CompleteTaskIntent` "Complete Task": `api.setDone(key, true)`; dialog "Done: <KEY> <title>".
- `TaskeniShortcuts` (AppShortcutsProvider, tile yellow): Add Task ("Add a task in Taskeni", "New Taskeni task", "Add a task to <board> in Taskeni"; plus.circle), Due Today ("What's due today in Taskeni", "Show my Taskeni tasks due today"; calendar), Open Task ("Open a task in Taskeni"; arrow.up.forward.app), Complete Task ("Complete a task in Taskeni", "Mark a Taskeni task done"; checkmark.circle).
- `OpenQuickAddIntent` (`openAppWhenRun`): posts `.taskeniShowQuickAdd`. `StopTimerIntent`, `WidgetCompleteTaskIntent` described above.
- All use `TaskeniSession()` token (Keychain). Widget/extension need App Group + keychain group for token; otherwise placeholder.

---
## 5. Tests

Run settings: schemes `Taskeni-iOS`; env vars forwarded to the UI-test runner with `TEST_RUNNER_` prefix.

### iOS/TaskeniUITests/TaskeniUITests.swift
**`TaskeniUITests`** (live local backend; skips unless `TEST_RUNNER_TASKENI_TOKEN` set). Launch args: `--server local --token <tk>`. Helper REST: `http://127.0.0.1:3213/api/v1` with Bearer token (create task due today assigned `me`, PATCH done on teardown, search `q=`). Relies on tab bar buttons by label (Home, My tasks, Boards, Inbox, Search).
- `testMyTasksOpensTaskAndBack`: IDs `task.row.<KEY>`, `task.title`; checks My tasks tab hidden (not hittable) on task page; nav bar back (`navigationBars.buttons.element(boundBy:0)`) returns.
- `testDueDateSheetOpens`: `property.due date`, then static text "Due date", button label contains "Tomorrow".
- `testCompleteFromMyTasks`: `task.check.<KEY>` button; polls API until `done == true`.
- `testAddTaskOnBoard`: `board.card.<boardId>`, `board.newTaskButton`, `quickAdd.field`, `quickAdd.create`; waits for task on server by title.
- `testSearchFindsTasks`: Search tab, first `searchFields`, button label contains title.
- `testInboxAndSettings`: Inbox tab, static "Inbox"; `topbar.account` (onscreen hittable), button "Settings", nav bar "Settings", `settings.signOut` scrollable; back -> nav bar "Home".
**`LocalInteractionUITests`** (demo data, iPhone+iPad):
- `testQuickAddOpensFromHome` (`--demo-data --section home`): button "Add a task" -> `quickAdd.field`; attaches "Home before Quick Add".
- `testQuickAddRetainsDismissedDraft` (`--section quickadd`): types " audit draft", `quickAdd.close` closes and draft retained on reopen; `quickAdd.board` button -> "Website" -> label "Board: Website"; `quickAdd.cancel`; draft + board retained. Screenshots attached.
- `testTaskDetailOpensWithReadableControls` (`--section task`): `task.title`, `property.due date`, static "Due date".
- `testQuickAddAtLargestAccessibilityTextSize` (`-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityXXXL`, 3 iterations), `testQuickAddInLandscape`: `quickAdd.scroll` (scroll view) frame within window; `quickAdd.field` hittable, keyboard, `quickAdd.cancel`/`quickAdd.close` reachable and one tap dismisses; `waitUntilStill` helper (steady frame x3 over 0.2s samples).

### iOS/TaskeniUITests/PhonePolishUITests.swift (iPhone only, skipped on iPad; `--demo-data --section <s>`)
- `testBoardComposerKeepsFocusAcrossAdds` (board): button "Board" view toggle, buttons labelled "Add task" (leftmost on screen), `board.newTask` field; keyboard persists after Return and after tapping enabled "Add task" button.
- `testEdgeSwipeGoesBack` (account): row label contains "Profile", nav bar "Profile"; edge-swipe drag back lands on nav bar "Settings".
- `testSettingsOpensFromAccountMenu` (home): `topbar.account`, button "Settings", nav bar "Settings", tab bar still has "Home"; back -> nav bar "Home".
- `testSettingsTitleStaysReadableWhenScrolled` (account): nav bar "Settings", swipe up, back button hittable.
- `testRowMetaIsSmallerThanTitle` (mytasks): static texts "Send October invoices" and "TSK-9"; meta frame height < title height - 1.

### iOS/TaskeniUITests/IPadLayoutUITests.swift (iPad only)
Helper `launch(section:landscape:extra:)` with `--demo-data --section`; keyboard checks skip if software keyboard absent (suggestions bar 55pt allowance).
- Quick add: `testQuickAddDialogHugsItsContentInPortrait` ("Add a task", `quickAdd.field`, first switch, `quickAdd.cancel`; gap < 60), `testQuickAddInLandscapeKeepsFieldAndButtonsAboveKeyboard` (`quickAdd.field/cancel/create` above keyboard).
- Board: `testBoardAddTaskStaysAboveKeyboardIn{Landscape,Portrait}` ("Board" button, buttons "Add task", `board.newTask`, button "Cancel", button "Filter"); `testBoardHeaderInPortraitKeepsTheNameAndActions` (nav bar/text "Marketing", `board.newTaskButton` or "More").
- Settings: `testSettingsFieldClearsKeyboardInLandscape` (`--section settings`; `settings.profile` -> text field "Design lead"; above keyboard with 12pt margin).
- `testSearchAndReportsShowTheirTitleOnce` (nav bars "Search"/"Reports", no second title static text below the bar).
- `testInboxCardActionsStayOnOneRow` (button label BEGINSWITH "Activity", `inbox.card`, buttons "Reply"/"Archive" same midY).
- `testTeamBoardsSheetHasNoGapAndIsCentred` (`--section team --demo-many-boards`; button "Boards: All boards", `teamBoards.search`, title "Boards", width < 80% window).
- `testTaskCommentFieldAlignsWithTheCard` (landscape; `task.card`, `task.composer`, field "Add a comment…").
- `testTaskPropertiesAtLargeTextKeepWholeLabels` (AccessibilityL; static texts "Assignees"/"Priority" single line).
- `testTabBarSitsAtTheBottom` (tab bar min Y > 80% window height; buttons Home, My tasks, Boards, Inbox, Search; both orientations).

### iOS/TaskeniUITests/ScreenTourUITests.swift (opt-in: `TEST_RUNNER_TASKENI_TOUR=1`, else skip)
- Mechanics: each shot launches fresh (`app.terminate()`, set orientation, `--demo-data --section <s>` + extra, launch, sleep 2.5s), `XCTAttachment(screenshot:)` named, `lifetime = .keepAlways`, added to test; screenshots saved in the xcresult bundle attachments (no explicit file path; extract from `.xcresult`). `continueAfterFailure = true`; tearDown resets portrait.
- `testSectionsPortrait` / `testSectionsLandscape`: sections `home, mytasks, inbox, boards, board, task, search, activity, reports, team, keni, quickadd` + iPad: `settings, members, analytics`; iPhone: `account, searchsheet`; names "<section> portrait|landscape"; home/inbox/mytasks also captured after `swipeUp` ("… scrolled").
- `testBoardViews`: section `board`; taps buttons "List", "Table", "Calendar", "Timeline" (1s wait) -> "board <View> <orientation>"; button "Filter" -> "board filters <orientation>" (both orientations).
- `testTaskSheets`: section `task`; taps `property.due date`/`property.priority`/`property.labels`/`property.assignees` -> "task sheet due|priority|labels|assignees <orientation>"; button "More" -> "task more <orientation>".
- `testLargeText`: sections home, inbox, task, board with `-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityL` -> "AX-L <section>".

### Tests/InteractionTests.swift (unit tests, `@testable import Taskeni`; `@MainActor`)
- Private `Replies` actor mocks `URLRequest` responses by "METHOD /path" key (suspended continuations; `reply`, `finish`). `makeStore`: `TaskeniAPI(baseURL: https://test.invalid, token: tk_test) { replies.send }`, `BoardStore(boardId:"b1", state:.shared, api:)`, loads `GET /api/v1/boards/b1` JSON (lists l1/l2, tasks t1,t2 + subtask "sub" parentId t1).
- `testOpeningAnotherBoardClearsOldTask`: `Router.openBoard("new")` -> boardsPath `[.board("new")]`.
- `testLegacyDraftRecoveryRequiresMatchingUserAndWorkspace`, `testRelinkedAccountRecoversDraftsFromItsPreviousTokenSnapshot`: `AppState.recoverableDrafts(in:fileName:for:apiBase:)` with `HomeData`, `BoardStore.FailedAdd` (id, clientKey, due, listId); legacy file name `<host>-<ws>.json`; mismatch user/workspace/server -> nil.
- `testEveryIconNameInTheAppIsDrawn`: regex scan of `App/` and `iOS/` Swift for `TKIcon("name")`/`TKIconButton(...)`; each must exist in `TKIconLibrary.icon(name)` (TKIcons.json); expects > 50 matches.
- `testClearingDefaultBoardForgetsItsName`: `state.defaultBoardID = nil` clears `prefs.defaultBoardID` & `defaultBoardName`.
- `testCompactSearchOpensTheSearchTab`: `router.openWebPath("/search")` -> section `.search`, `showSearch` false.
- `testWorkspacePagesPushInsideTheCurrentTab`: `router.go(.settings)` pushes `[.section(.settings)]` onto `inboxPath` once (no duplicate); `go(.board("b1"))` -> section `.boards`, `boardsPath [.board("b1")]`.
- `testMyTasksHasItsOwnPath`: `openTask("TSK-1")` -> `myTasksPath`, home empty.
- `testBoardExcludesSubtasks`; `testFilteredMoveUsesPositionInFullList` (search filter, `store.move("t2", to:"l1", index:0)` -> `POST /api/v1/tasks/TSK-2/move`, optimistic order, reload on 500); `testPollCannotReplacePendingEditAndFailureKeepsOtherEdit` (`setDone` PATCH `/api/v1/tasks/TSK-1`,`TSK-2`; stale poll doesn't overwrite; rollback of one doesn't erase other; `pendingEdits`); `testFailedCreationRetainsTitleListAndDateForRetry` (`addTask(title, list:, due:)`, POST `/api/v1/tasks` 500 -> `failedAdds` holds title/listId/due; no `pending-` rows).
- No test covers Settings/AccountStore/SignInFlow logic, widgets, intents, or share extension (gaps for the rebuild). Accessibility IDs used anywhere in tests, collected: `topbar.account`, `settings.signOut`, `settings.profile`, `task.row.<KEY>`, `task.check.<KEY>`, `task.title`, `task.card`, `task.composer`, `property.due date|priority|labels|assignees`, `board.card.<id>`, `board.newTaskButton`, `board.newTask`, `quickAdd.field|create|cancel|close|board|scroll`, `inbox.card`, `teamBoards.search`; labels: tab bar buttons Home/My tasks/Boards/Inbox/Search; buttons "Add a task", "Add task", "Board"/"List"/"Table"/"Calendar"/"Timeline", "Filter", "More", "Settings", "Cancel", "Reply", "Archive", "Boards: All boards", "Board: <name>" (quickAdd.board label), text "Add a comment…", text field "Design lead", nav bar titles "Home", "Inbox", "Settings", "Profile", "Search", "Reports", "Marketing", static "Due date", "Assignees", "Priority".

---
## 6. Engine (non-UI) types and functions

### Depend on SwiftUI view types? Summary
- `AccountStore` (AccountStore.swift): `@MainActor @Observable` class; imports SwiftUI/UIKit but its API uses no view types except `PlatformImage` (UIImage/NSImage) and `Color`-free. Depends on `AppState.shared` (session, linkInfo, home, signOut, refreshHome, switchLink, server), `ConvexClient`, `JSONValue`, `DeviceIdentity`, `Platform`, `PushRegistrar`. Portable if AppState/session are kept; SwiftUI import only for Observation + `UIApplication` appearance.
- `SignInFlow` (SignInFlow.swift): `@Observable` state machine; depends on `NativeAuth` (TaskeniKit), `AppState`, `AccountStore.uid`, `BoardAdmin`, `BoardStyle`, AuthenticationServices; no view types (touches `ASAuthorizationAppleIDRequest`, `Platform.keyWindow()`).
- `IntegrationAuth`, `SystemSignInSheet`, `AppleIDSheet`: UIKit/AuthenticationServices presenters, no SwiftUI views.
- Everything else in the Settings folder is SwiftUI views or view modifiers.

### AccountStore.swift
- `enum AppearanceChoice: String, CaseIterable, Identifiable {system, light, dark}` :12 — label, `interfaceStyle` (iOS) / `appearance` (macOS).
- `AccountStore.shared` :46; nested Codable models: `Profile{id,name,email?,title?,color?,avatar?,timezone?,deleted?}` :48, `Workspace{id,name,icon?,avatar?,timezone?,defaultVisibility?,ownerId?,plan?,roles:[userId:role]?,memberIds?,invitedOnly?}` :59, `Invitation{id,wsId,email,role,status,invitedBy?,sentAt?,expiresAt?,emailStatus?,token?,boardId?}` :73, `TwoStep{enabled,backupLeft?}` :87, `Account{email,verified?,tfa?,sessionStartedAt?,hasPassword?}` :92.
- State (all `private(set)`): `me`, `users[id]`, `workspaces`, `myInvitations`, `account`, `prefs: [String:JSONValue]`, `invitations`, `boardCount`, `privateBoardCount`, `billing: JSONValue?`, `ai: JSONValue?`, `loadError`, `loaded`. `appearance` (didSet persists to `UserDefaults "appearance"` + `applyAppearance()`) :115.
- Computed: `wsId` (linkInfo.workspaceId ?? home.workspace.id) :135, `workspace` :136, `picture(of:)` :142, `workspacePicture`, `myRole`, `canManage` (owner/admin), `isOwner`, `members` (sorted by role rank then name) :153, `role(of:)` :167, `memberWorkspaces` (non-invitedOnly), `notify: [String:Bool]` :260.
- `reset()` :173 clears all state.
- `load() async` :187: query `app:bootstrap` (requires `signedIn == true` and not `mfaRequired`, else `client.signOut()` + signedOut error); decodes users, me (`userId`), workspaces (sorted by name), myInvitations, account, prefs; applies `prefs.theme`; then `loadWorkspace()`.
- `loadWorkspace() async` :211: queries `app:workspaceCore` (invitations, boardCount, privateBoardCount), `billing:status {wsId}`, `ai:status {wsId, now}`.
- `applyAppearance()` :228, `setAppearance(_:) async throws` :238.
- `setPref(_ key:_ value:) async throws` :246 (optimistic whole-prefs write via `sync.apply users/<me>` with rollback), `setNotify(_:_:)` :264.
- `saveProfile(name:title:timezone:)` :270; `setAvatar(_ image: PlatformImage?, workspace:)` :282; `static avatarDataURL(_:)` :295 (256px square JPEG, q 0.85/0.7/0.5, data URL < 380k chars).
- Security: `changePassword(current:new:)` :308 (`account:changePassword` action), `startTwoStep() -> (secret,url)` :312, `confirmTwoStep(_:) -> [String]` :317, `disableTwoStep(_:)` :323, `newBackupCodes() -> [String]` :328, `signOutOtherSessions()` :335, `deleteAccount(confirmEmail:)` :339.
- Workspace: `saveWorkspace(name:timezone:visibility:)` :347, `transferOwnership(to:)` :358, `setAI(_:)` :364, `createWorkspace(name:timezone:)` :371, `switchWorkspace(to:name:)` :383, `leaveWorkspace()` :400, `deleteWorkspace()` :406, private `moveToAnotherWorkspace(leaving:)` :412.
- Members/invites: `setRole(_:_:)` :423, `removeMember(_:)` :429, `invite(_:role:)` :435, `resend(_:)` :445, `revoke(_:)` :450, `inviteLink(_:) -> URL?` :455, `accept(_:)` :459, `decline(_:)` :465.
- Data: `exportWorkspace() -> URL` :473, `exportMyData() -> URL` :492, private `write(_:name:)` :518 (temp dir, `JSONValue.prettyData()`).
- Helpers: `static uid(_ prefix:)` :527 (`<prefix>_<ms base36>_<rand base36>`, same shape as web), `static slug(_:)` :533.
- Private: `app`, `client`, `requireClient()` (throws `ConvexClient.Failure.signedOut`), `rank(_:)`.

### SignInFlow.swift
- `SignInFlow` :12 (`@MainActor @Observable`): `Step` enum :13 (start, secondStep(email:), chooseWorkspace(_:current:), createWorkspace(name:), finishing); `step`, `busy`, `provider`, `error`; `reset()` :35; `signIn(email:password:)` :44; `signUp(name:email:password:)` :48; `requestReset(email:) -> Bool` :52; `reset(email:code:newPassword:)` :64; `oauth(_ provider:)` :69; `prepareApple(_:)` :84; `completeApple(_:)` :93; `apple()` :105; `verify(_:)` :117; `choose(_:)` :121; `createWorkspace(name:timezone:)` :125; private `run` :142, `advance` :157, `finish(_:name:isNew:)` :172, `setUpNewWorkspace()` :190, `nonce()` :202 (32 random bytes hex), `sha256` :208. Extension in WelcomeView.swift: `needsMore` (secondStep/chooseWorkspace/createWorkspace).
- `SystemSignInSheet` :216 — `run(_ url) async -> URL?` (ASWebAuthenticationSession, scheme `OAuthHandoff.callbackScheme` = "taskeni", non-ephemeral).
- `AppleIDSheet` :244 — `Credential{token,name}` with failable inits from `ASAuthorization`/`Result`; `run(hashedNonce:) async -> Credential?` (ASAuthorizationController, scopes fullName+email).
- TaskeniKit (not in scope but required): `NativeAuth` actor (Convex Auth `auth:signIn`), `NativeAuth.Stage {secondStep(email:), ready(workspaces:current:onboarding:name:)}`, `WorkspaceChoice{id,name}`, `Failure{message, cancelled}`; `OAuthHandoff` (`isStart`, `isCallback`, `startURL(for:appURL:)`, `returnURL(from:appURL:)`); `TaskeniSession` (`saveManualToken`, `relink`, `link`, `unlinkLocally`, `revokeAndUnlink`, `convex()`, `api()`, `requireAPI()`); `ServerConfig` (`Mode`, `production`, `localDev`, `parseBaseURL`, `appURL(path:)`, `taskURL`); `SharedStore`, `WidgetSnapshot`, `DeepLink`, `SharedContent`, `TimerActivityAttributes`, `ConvexClient` (`query/mutation/action/apply/op/deleteOp/signOut`, `Failure{function,signedOut,offline,server}`), `JSONValue`.

### SettingsComponents.swift (mostly view helpers; non-view engine items marked *)
- `func errorText(_ error: Error) -> String` :109 * (LocalizedError description else localizedDescription).
- `QRCode.image(_ text:) -> PlatformImage?` :204 * (CIQRCodeGenerator, level M, x8) — CoreImage, no SwiftUI.
- `Date.init(ms:)` :290 *.
- `TimeZonePicker.label(_:)` :175 / `.offset(_:)` :179 * statics ("America / New_York", "GMT+5:30 · name").
- `RoleTag.label(_ role:)` :232 * (owner/admin/guest/Member default).
- `WorkspaceTile.decode(_ dataURL:) -> PlatformImage?` :266 * (NSCache, countLimit 64, 8MB cost, key = length:hash:tail).
- `Notification.Name.taskeniRequestLink` (SettingsView.swift:~218) *.
- View types (depend on SwiftUI): `SettingsLabel`, `SettingsNavRow`, `SettingsStats`, `SettingsPage` modifier + `.settingsPage`, `.errorAlert`, `TimeZonePicker`, `TimeZoneRow`, `RoleTag` (view), `WorkspaceTile` (view), `SettingsAction`/`SettingsActionKind`/`HidesWhenDisabled`, `SettingsActionStyle`, `.settingsActions`, `TKDisclosure`, `.tkPageCover` (+ `TKPageSheet`), `TKStepper`, `StepPressStyle`, env keys `tkNativeRows`, `settingsActionsInHeader`.

### IntegrationHelpers.swift
- `IntegrationDates.relative(_ ms:) -> String` :101 * ("never" for nil/<=0, else relative named format).
- `IntegrationAuth.shared.run(_ url:) async -> String` :115 * (result word from `taskeni://integration-done?result=`; "cancelled" if no/invalid callback; "error" if session fails to start).
- Views: `IntegrationCopyRow`, `IntegrationSteps`, `IntegrationTag`; `Animation.tkGlyphSwap`, `AnyTransition.tkGlyphSwap`.

### View-local logic worth porting (inside view structs)
- IntegrationsView: `load()`, `disconnect(kind)`, `connectSlack()`, `connectGitHub()`, `createFeed()`, `summary(_:)`, `confirmMessage/Title` (Confirm enum: disconnectSlack, reconnectGitHub, disconnectGitHub, newFeed, feedOff); CalendarFeedSheet `webcal` conversion (scheme -> `webcal`).
- DevelopersView: `isDevice(_:)` (flag or name suffix), `isThisDevice(_:)` (prefix of Keychain token, first 9 chars), `tokenMeta`, `load()`, static endpoint table; sheets' `create()` calls.
- SecuritySettingsView: `TwoStepSetupSheet.grouped(_:)` (4-char groups); DeleteAccountSheet `blocking` workspaces.
- MembersView: `pending` filter/sort, `canRemove`, `inviteStatus`, InviteSheet `parsed` emails.
- PlanView: `statusLine`, `icon`, `tone`.
- SettingsView: autosave/dirty logic is in ProfileSettingsView/WorkspaceSettingsView (`dirty`, `save`, `fill`).
- EmailSignInSheet: `strong(_:)` password rule (static), `canSubmit`.
