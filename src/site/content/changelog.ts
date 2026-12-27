import type { ChangelogEntry } from "./types";

/** Release notes, newest first. Written for people using Taskeni, not for developers. */
export const CHANGELOG: ChangelogEntry[] = [
  {
    date: "2026-12-27",
    version: "1.7.09",
    release: "update",
    releasedAt: "2026-12-27T06:56:08+06:00",
    gitTag: "v1.7.09",
    title: "Drag dates on the timeline, and a tidier web app",
    tags: ["New", "Improved", "Fixed"],
    body: `**Added**

- Drag a bar on the timeline to move a task, or drag its end to change the due date.
- Tasks that run over several days show as one bar in the calendar.
- In List view, add a task directly inside any list.
- Reschedule all your overdue work at once from My tasks.
- A Follow button on tasks, so you can get updates on work that isn't yours.
- Pick a colour for each board label.
- Choose which day your week starts on.

**Improved**

- Undo now covers completing, moving and rescheduling tasks, and editing labels.
- Buttons, spacing and headers line up across the web app, in light and dark, on phones and on wide monitors.
- Everything you can click responds when you point at it, and menus work with the keyboard.
- The board menu is grouped, so settings are easier to find.
- Changing or resetting your password, or signing out everywhere, now disconnects your linked phones, tablets and computers too.
- If someone else signed up with your email address before it was confirmed, their access ends when you sign in with Google or Apple or reset the password.

**Fixed**

- Board filters apply when you choose them, and the calendar follows them.
- Dragging tasks in List view works again, and dropped cards stay where you put them.
- The density setting works again.
- Ticking a task off no longer opens it.
- Changing a due date no longer moves the start date.
- Revoking a device in Settings signs its app out completely.`,
  },
  {
    date: "2026-12-24",
    version: "1.6.09",
    release: "update",
    releasedAt: "2026-12-24T13:36:56+06:00",
    gitTag: "v1.6.09",
    title: "The iPhone and iPad app, rebuilt",
    tags: ["New", "Improved", "Fixed"],
    body: `**Added**

- On iPhone and iPad: board automations, and imports from Trello, CSV and Taskeni files.
- On iPhone and iPad: every Settings page from the web, including integrations, API keys, webhooks and the audit log.
- On iPhone and iPad: workload in Members, and setting up a workspace or joining one from an invite link.
- On iPad: your tasks can stay open beside My tasks, Inbox and Activities on wide screens.

**Improved**

- Every iPhone and iPad screen is redrawn to match the web app, in light and dark.
- Text on iPhone and iPad stays readable at large text sizes.

**Fixed**

- Signing in to the iPhone and iPad app works again.
- The iPhone and iPad app no longer crashes when you sign out.
- The iPhone and iPad app reconnects after you open it offline.
- If a change can't be saved, the iPhone and iPad app now tells you why.`,
  },
  {
    date: "2026-12-16",
    version: "1.5.09",
    release: "patch",
    releasedAt: "2026-12-16T12:55:13+06:00",
    gitTag: "v1.5.09",
    title: "Plainer wording everywhere",
    tags: ["Improved", "Fixed"],
    body: `**Improved**

- Clearer, plainer text on the website, in the help centre and across the web, iPhone and iPad apps.
- Keni AI answers in plain, shorter sentences.
- Error messages now say what went wrong and what to do next.

**Fixed**

- A help article now says you also follow tasks you create.`,
  },
  {
    date: "2026-12-03",
    version: "1.5.08",
    release: "update",
    releasedAt: "2026-12-03T19:36:15+06:00",
    gitTag: "v1.5.08",
    title: "A native iPhone and iPad app",
    body: `**Added**

- A new, fully native iPhone and iPad app that looks and works like the web app: Home, My tasks, Inbox, every board view, task details, Quick add, Search, Members, Activities, Reports, Team monitoring, Keni AI and Settings.
- On iPad, the web's sidebar layout, with Keni AI docked beside the page on wide screens.
- The iPhone and iPad app keeps working offline and sends your edits when you're back online.
- New Keni AI, Pricing, Compare and Team monitoring pages on taskeni.app.

**Improved**

- Signing in on iPhone and iPad shows an error after a short wait instead of hanging.
- A redesigned taskeni.app, with shorter copy and better search results.
- The Mac app downloads in a new, designed installer window.
- Crash and error reports from the web, Mac and iPhone apps now reach us automatically, so we can fix problems faster.

**Fixed**

- Layout fixes in the web app on iPad.
- Old links to the sitemap and app manifest no longer show a missing page.`,
  },
  {
    date: "2026-11-25",
    version: "1.4.08",
    release: "patch",
    releasedAt: "2026-11-25T09:34:05+06:00",
    gitTag: "v1.4.08",
    title: "Faster everywhere, and a new taskeni.app",
    tags: ["New", "Improved", "Fixed"],
    body: `**Added**

- The iPhone and iPad app is in public beta on TestFlight, linked from the download page.

**Improved**

- Typing and dragging in big workspaces are much faster: a save now takes about 5 ms instead of about 90 ms on 3,000 tasks.
- Opening or creating a task no longer makes the whole team's apps reload their data.
- The app loads less code at start, and Settings, Team, Reports and Keni AI load in the background.
- A new home page and marketing site, with pages for every app: Mac, Windows, Linux, iPhone, iPad and Android.

**Fixed**

- Deleting your account now also removes your offline edit records.
- Security update to the web framework (Next.js 16.4.6).`,
  },
  {
    date: "2026-11-24",
    version: "1.4.07",
    release: "update",
    releasedAt: "2026-11-24T20:08:09+06:00",
    gitTag: "v1.4.07",
    title: "Taskeni on every screen",
    tags: ["New", "Improved"],
    body: `**Added**

- Taskeni for Windows: a desktop app with a tray icon, a global quick-add shortcut (Ctrl+Alt+Space), notifications, taskeni:// links and automatic updates
- New iPhone and iPad app built on the web app, with widgets, the timer Live Activity, push notifications, the share sheet, quick actions and links that open in the app
- New Android app built on the web app, with a Today widget, board shortcuts, sharing into Taskeni, quick add, the timer notification and push notifications
- The web app works offline: it opens without a connection, shows your workspaces as you last saw them, and sends edits made offline when you reconnect

**Improved**

- The web app adapts to phones, tablets, foldables and iPhone Duo, with a bottom tab bar on small screens and content kept clear of the fold
- Download Taskeni for Mac, Windows, iPhone, iPad, Android and the web from the home, download and pricing pages`,
  },
  {
    date: "2026-11-24",
    version: "1.3.07",
    release: "patch",
    releasedAt: "2026-11-24T12:47:21+06:00",
    gitTag: "v1.3.07",
    title: "The Mac app matches the web again",
    tags: ["Improved"],
    body: `**Improved**

- **Mac:** Taskeni for Mac is back to showing Taskeni exactly as on the web, so every new web feature is on the Mac the day it ships. The menu bar panel, quick add bar and global shortcut work as before.`,
  },
  {
    date: "2026-11-24",
    version: "1.3.06",
    release: "update",
    releasedAt: "2026-11-24T12:19:56+06:00",
    gitTag: "v1.3.06",
    title: "Native apps for Mac, iPhone and iPad",
    tags: ["New", "Improved"],
    body: `**Added**

- **Mac:** Taskeni for Mac is rebuilt as a native Mac app, with a sidebar, toolbar and full menu bar. Windows and tabs reopen where you left them, and most commands have a keyboard shortcut: ⌘K finds anything, ⌘F searches the page you're on.
- **Mac:** My Tasks, Search and boards work like Mac lists. Select several tasks with ⌘ or ⇧ and act on them at once, drag tasks between lists and boards, copy and paste them, and undo any change with ⌘Z. Edit › Undo names what it will undo.
- **Mac:** Press Space to preview an attachment with Quick Look, reply to a comment from its notification, and check for updates from the Taskeni menu.
- **iPhone and iPad:** The app is rebuilt in Apple's native design: a tab bar on iPhone that becomes a sidebar on iPad, native lists, sheets and menus, and Liquid Glass on navigation and controls.

**Improved**

- **Mac, iPhone and iPad:** Every dialog is redesigned, with its title at the top and Cancel and the main button at the bottom. Text is lighter and follows one type scale on every device.
- **Mac, iPhone and iPad:** Light or Dark appearance is now chosen on each device.
- **Inbox:** Long inboxes load faster, and undoing Mark all read brings back every notification.`,
  },
  {
    date: "2026-11-16",
    version: "1.2.06",
    release: "patch",
    releasedAt: "2026-11-16T12:32:33+06:00",
    gitTag: "v1.2.06",
    title: "Fields above the keyboard and tidier screens on iPad",
    tags: ["Fixed", "Improved"],
    body: `- **iPad:** Typing a new task into a board list keeps the field and its Add task and Cancel buttons above the keyboard, also in landscape. Settings fields stay clear of the keyboard too.
- **iPad:** Sheets such as Boards, Labels and Assignees open as centred cards sized to their content, without blank space.
- **iPad:** Inbox cards keep their actions on one row; Mark read and Archive become icon buttons when space is short.
- **iPad:** On a task, the comment field lines up with the task, and the sidebar runs to the bottom of the screen instead of stopping short.
- **iPad:** A board's name and buttons no longer get cut short in portrait, Search and Reports show their title once, and New task is only as tall as its form.
- **iPhone and iPad:** At the largest text sizes, task details, titles and buttons no longer break mid-word.`,
  },
  {
    date: "2026-11-15",
    version: "1.2.05",
    release: "patch",
    releasedAt: "2026-11-15T21:51:22+06:00",
    gitTag: "v1.2.05",
    title: "Offline tasks that stay with their account, and steadier saving",
    tags: ["Improved", "Fixed"],
    body: `- **iPhone and iPad:** Tasks you add offline stay with the account and workspace that made them and are only sent with that account. Tasks saved offline by an older version wait until you confirm which account should send them.
- **iPhone and iPad:** If a task can't be saved on the device, Quick Add keeps your text and says so instead of reporting it saved. Trying a failed task again never creates it twice.
- **iPhone and iPad:** Quick Add keeps Close, Cancel and Create within reach at the largest text sizes and with the keyboard open.
- **Accounts:** Signing in as someone else never shows the previous person's saved tasks, and signing out while another account signs in no longer signs the new account out.
- **Mac:** Switching account or server clears the previous account's lists, and a late reply can't bring them back. A refresh no longer undoes a task you just completed, and a double click completes it once.
- **Web and Mac:** Changes made while a large import is still saving are saved after it, in order.`,
  },
  {
    date: "2026-11-15",
    version: "1.2.04",
    release: "patch",
    releasedAt: "2026-11-15T15:23:00+06:00",
    gitTag: "v1.2.04",
    title: "A new Mac menu bar, and no duplicate tasks after a dropped connection",
    tags: ["New", "Improved", "Fixed"],
    body: `- **Mac:** A new menu bar window: one quick-add field that shows what it understood (dates, priority, labels, people) with a board picker, Today, Upcoming and Inbox tabs (⌘1, ⌘2, ⌘3), and actions on each task: complete, open, reschedule, copy its key or link.
- **iPhone, iPad and Mac:** A task you add while the connection drops is never created twice. If the app retries after a timeout and the first try had in fact gone through, you get that task back instead of a copy.
- **API:** \`POST /tasks\` takes a \`client_key\` (or an \`Idempotency-Key\` header) so scripts can retry a create safely.
- **Website:** A new home page, dark mode that follows your system, and one download page for iPhone, iPad and Mac.`,
  },
  {
    date: "2026-11-15",
    version: "1.2.03",
    release: "patch",
    releasedAt: "2026-11-15T13:35:38+06:00",
    gitTag: "v1.2.03",
    title: "Steadier boards, cleaner account switching and an easier Quick Add",
    tags: ["Improved", "Fixed"],
    body: `- **iPhone:** Add a task from the + in the top bar on any page. Quick Add keeps your draft and board when you close it, and no longer freezes when you change boards.
- **Boards:** A change you just made no longer jumps back when the board refreshes, and if one fails only that task is put back. A new task that couldn't be saved stays on the board with Retry.
- **Offline:** Tasks you add offline are sent only once when you're back online.
- **Accounts:** Switching workspace or signing out clears the previous workspace's data, including the default board shown in Quick Add and the share sheet.
- **iPad:** ⌘K opens Quick Find, and opening another board from the sidebar closes the previous board's task.
- **Web:** Dialogs and the open task keep keyboard focus inside, give it back when they close, and Escape closes one layer at a time.`,
  },
  {
    date: "2026-10-23",
    version: "1.2.02",
    release: "patch",
    releasedAt: "2026-10-23T12:52:01+06:00",
    commit: "e336ef5",
    title: "Google and Apple sign-in go straight there on the Mac",
    tags: ["Fixed"],
    body: `- **Mac:** Continue with Google and Continue with Apple open Google's or Apple's own sign-in in a window over Taskeni, and bring you back signed in. Your default browser (or a browser picker) no longer gets in between.`,
  },
  {
    date: "2026-10-23",
    version: "1.2.01",
    release: "patch",
    releasedAt: "2026-10-23T10:21:55+06:00",
    commit: "4378ca8",
    title: "No more keychain prompt on the Mac",
    tags: ["Fixed"],
    body: `- **Mac:** Taskeni no longer asks for your login keychain password when it opens.
- The About window says © Taskeni.`,
  },
  {
    date: "2026-10-23",
    version: "1.2.00",
    release: "update",
    releasedAt: "2026-10-23T09:57:52+06:00",
    commit: "a3d96f5",
    title: "The apps look like Taskeni on the web",
    tags: ["Improved"],
    body: `- **Mac:** Taskeni for Mac shows the web app again, so every screen matches the browser exactly. The menu bar with today's tasks and the running timer, quick add (⌃⌥Space), notifications, the Share menu and Shortcuts are still there.
- **iPad:** the web's layout, in a native app: the sidebar with your starred boards and categories, the top bar with search, Ask Keni AI and Add a task, and the same Home with At a glance and Your tasks.
- **iPhone and iPad:** the web's typeface (Geist), its boards, cards, task page, My tasks, All boards, Search, Settings and New task dialog. Keni AI opens beside your work on iPad.
- Dark mode follows the web's dark theme.`,
  },
  {
    date: "2026-10-23",
    version: "1.1.00",
    release: "update",
    releasedAt: "2026-10-23T08:11:02+06:00",
    commit: "6f397a7",
    title: "Taskeni for Mac is now a native app",
    tags: ["New", "Improved"],
    body: `- **Built for the Mac.** Taskeni for Mac no longer shows the website in a window. Every screen is a real Mac screen, and it uses about a fifth of the memory it did before.
- **Everything is there:** boards in Board, List, Calendar, Timeline and Table, task details, Home with the team's analytics, Reports, Inbox, Search, Settings, Keni AI, time tracking (with the running timer in the menu bar), Trash, and importing from Trello or a Taskeni file.
- **Windows and tabs** remember where you were. Menus and keyboard shortcuts cover the essentials, and quick add still lives in the menu bar (⌃⌥Space).
- **Sign in without a web page:** email and password, Continue with Google, or Continue with Apple, in your Mac's own sign-in window.
- Already have the Mac app? Choose Taskeni › Check for Updates…, or wait for it to update by itself. You stay signed in.`,
  },
  {
    date: "2026-10-23",
    version: "1.0.01",
    release: "patch",
    releasedAt: "2026-10-23T06:31:31+06:00",
    commit: "22733d2",
    title: "One version number everywhere",
    tags: ["Improved"],
    body: `- **Taskeni now has one version number** on the web, the Mac app, and the coming iPhone and iPad app, so it's easy to tell what you're running. You'll find it at the bottom of Settings, in the Mac app's About window, and next to each release here.
- **Taskeni for Mac** downloads as a simply named file, and the About window shows just the version.`,
  },
  {
    date: "2026-10-22",
    version: "1.0.00",
    release: "major",
    releasedAt: "2026-10-23T05:16:28+06:00",
    commit: "5418bb5",
    title: "Taskeni for Mac is available to download",
    tags: ["New"],
    body: `- **[Download Taskeni for Mac](/download).** Every board in its own window or tab, quick add from the menu bar (⌃⌥Space), today's tasks and the running timer in the menu bar, notifications with a badge on the Dock icon, the Share menu, and Shortcuts. It's signed and notarized by Apple, runs on Apple silicon and Intel Macs with macOS 15 Sequoia or later, and checks for updates by itself.
- **Continue with Apple** on the website, in the Mac app, and in the coming iPhone and iPad app (with Face ID, in Apple's own sheet). You can keep your email private with Hide My Email.
- **Continue with Google** works in the Mac app (in your default browser) and in the coming iPhone and iPad app (in the system sign-in sheet), and no longer fails in Safari.`,
  },
  {
    date: "2026-10-17",
    title: "Team analytics on Home",
    tags: ["New", "Improved"],
    body: `Home now shows how the whole team is doing, built from the tasks you already track. Every number opens the tasks behind it.

- **Every board at a glance** folds in this week's review: done, missed, started and new, then one row per board with its week, its last 14 days, and a status: **On track**, **Needs attention** or **At risk**. Hover the status to see why.
- **Team overview** answers when open work is due and how urgent it is.
- **Team insights**: tasks finished per week for 8 weeks, the median days from created to done, how the backlog moved, the oldest and stuck work, and the on-time rate by board or person.
- **Productivity deep dive**: who is finishing work week by week, the stages where tasks wait longest, and quality signals such as reopened tasks, rescheduled due dates, and whether urgent work really goes first.
- **Team signals**: people juggling six or more tasks at once, @mentions with no reply after 48 hours, boards growing faster than they finish, and which weekdays work gets done.
- **Person scorecards**: open, overdue, in progress, done, on-time rate and days to done against the team average. Owners and admins can open anyone's; members can open their own.
- **Filter by board** to look at one team's boards, and **Catch me up** now sits on At a glance.
- **Built for big teams**: long lists show the top few with **View all**, search and sort, and Home stays quick with 1,000 people and hundreds of boards.`,
  },
  {
    date: "2026-10-16",
    title: "Pro and Business are here",
    tags: ["New"],
    body: `- **Paid plans are on sale.** Pro is $6 per member a month billed yearly, or $7.50 month to month. Business is $12 billed yearly, or $15 month to month. Payments are handled by Polar, our merchant of record, which also takes care of sales tax and VAT. See [pricing](/pricing).
- **A 14-day free trial of Pro**, once per workspace. Checkout asks for a card, and you aren't charged until the trial ends. Cancel before then and you pay nothing.
- **Billing that follows your team.** You pay per member, and guests are free. When someone joins, they're added for the rest of the period; when someone leaves, the difference comes back as a credit on your next bill.
- **Settings → Plan & billing.** Owners and admins can upgrade, switch between monthly and yearly, change plans, or cancel. Invoices, receipts, and card changes are under **Billing details**. See [Upgrading to Pro or Business](/help/plans-and-billing/upgrading).
- **Keni AI credit packs** on every plan: 1,000 credits for $4, 5,000 for $20, or 10,000 for $40. Pack credits are used after the monthly allowance and don't expire.`,
  },
  {
    date: "2026-10-15",
    title: "Rolling out: share links, reports, Keni AI search, Ask Keni AI, and native apps",
    tags: ["New", "Rolling out"],
    body: `These are rolling out over the coming weeks. We'll note here when each one is available to everyone.

- **Client share links** (Pro and Business): anyone who can edit a board can create a read-only link (\`app.taskeni.app/s/…\`). Visitors see the board's lists and tasks as a board or a list, with titles, due dates, labels, checklist progress, and optionally assignee names. Comments, files, time logs, and private boards are never shown. Links can expire after 7, 30, or 90 days or never, can be revoked at any time, show a view count, and are hidden from search engines. Visitors don't need to sign in.
- **Reports** (Pro and Business): cycle time (median and 85th percentile), throughput, and the overdue trend, per board or for the whole workspace, over the last 4, 12, or 26 weeks. Filter by board, assignee, and label, and download any chart as CSV.
- **Keni AI search** (every plan, when Keni AI is on): search finds tasks and comments by meaning as well as by words, in ⌘K and on the search page. While Keni AI is off, search stays keyword-only and nothing is sent to the model provider.
- **Ask Keni AI** (every plan, uses Keni AI credits): press ⌘J and ask in plain language. Keni AI answers questions about work you can see and proposes changes. Nothing changes until you review the list and click Apply, and one Undo reverts the whole batch. It never deletes anything or changes permissions or settings.
- **iPhone, iPad, and Mac apps** are built and coming soon, with a native Home (overdue, today, and the next 7 days), task details, Inbox, search, offline quick add, widgets, Siri and Shortcuts, the Share sheet, push notifications, and a Live Activity for the running timer on iPhone. The Mac app adds a menu bar quick add. Until they're in the App Store, [install Taskeni from your browser](/features/apps).`,
  },
  {
    date: "2026-10-15",
    title: "Plans and Keni AI credits",
    tags: ["New", "Improved"],
    body: `- **Plans.** Free is available now: up to 10 members (guests don't count), 3 guests per board, unlimited boards and tasks, and every view and integration. Pro and Business are coming soon. See [pricing](/pricing).
- **Keni AI credits.** Keni AI is now measured in credits that follow what each request actually costs, instead of a fixed token cap. Free workspaces get 100 credits a month to try it. Owners and admins see this month's use in Settings → Workspace. We explain the details in [how we price Keni AI](/blog/how-we-price-ai).
- **Faster workspaces.** Boards with long histories load faster: live updates now cover current work, and comments and history load separately.
- **Fixed:** the daily digest email no longer stops some people from signing in.`,
  },
  {
    date: "2026-10-15",
    title: "Groundwork for the iPhone, iPad, and Mac apps",
    tags: ["Improved"],
    body: `- The coming native apps can link to your account after you tap **Allow** once in the app. Each linked device is listed in Settings and can be removed at any time.
- Notifications can now be delivered to Apple devices, and the apps can show your unread count and the timer you have running.`,
  },
  {
    date: "2026-10-14",
    title: "Work faster: shortcuts, ⌘K, bulk actions, Undo, and Calendar view",
    tags: ["New"],
    body: `- **Keyboard shortcuts**, with a sheet of all of them behind **?**.
- **⌘K command palette** for actions, boards, and tasks, including matches in descriptions and comments.
- **Select several tasks** with X or ⇧/⌘-click and move, assign, label, or reschedule them at once.
- **Undo** with ⌘Z or from the toast after a change. Deleted tasks go to Trash for 30 days.
- **Smart quick add:** type "Review launch email tomorrow 3pm @lena #email !high" and the date, time, assignee, label, and priority are filled in as chips you can turn back into text. Paste several lines to create one task per line.
- **Calendar view** for every board, with month, week, and agenda layouts. Drag a task to another day to reschedule it.
- **Quick filters** (Mine, Due this week, Hide done), and each board remembers your last view, filters, and sort.
- **Task details:** Markdown in descriptions and comments, an @mention picker, pasted screenshots, feedback pins on images, move or copy to another board, and Copy as brief.
- **Home:** a This week review of what was done, what went overdue, and what's due next. **Members:** a Workload view by person and week.
- The search field now sits on the left of the top bar, with results opening under it.`,
  },
  {
    date: "2026-10-14",
    title: "Integrations, the MCP server, and the REST API",
    tags: ["New"],
    body: `- **MCP server** for Claude, ChatGPT, Cursor, and Claude Code: ten tools, five reads and five writes, and nothing can delete. Approve each assistant on a consent page, or create an agent API key. See [MCP](/features/mcp).
- **REST API** with personal tokens, scoped to one workspace and to read or read & write.
- **Webhooks** signed with HMAC-SHA256, retried for about 15 hours, with a delivery log.
- **Slack:** post board updates to a channel, unfurl task links, and turn a message into a task.
- **GitHub:** pull requests that mention a task key show on the task, and can mark it done when they merge.
- **Email to task:** every board can have its own address.
- **Request forms:** a public page per board where anyone can submit a request, no account needed.
- **Calendar feed:** subscribe to your assigned tasks in Apple Calendar, Google Calendar, or Outlook.
- **Board automations:** simple rules with one trigger and up to three actions, with ready-made recipes.
- **Import from Trello** (a board's JSON export) and **CSV import and export**.`,
  },
  {
    date: "2026-10-14",
    title: "Email, notifications, Keni AI, dark theme, and the installable app",
    tags: ["New", "Security"],
    body: `- **Email:** invitations, email confirmation, a daily digest at 8:00 in your time zone (or every notification, or off), and one-click unsubscribe.
- **Forgot password** now emails an eight-digit code. Resetting your password signs out your other sessions.
- **Push notifications** in the browser and an unread badge on the app icon.
- **Install Taskeni as an app** from your browser, with an offline shell.
- **Dark theme**, following your system setting or chosen per person, with readable contrast in both themes.
- **Keni AI** (off until a workspace owner or admin turns it on): Catch me up on a task or on Home, Suggest steps, notes into tasks, and a weekly recap. Keni AI shows results for you to review before anything changes.`,
  },
  {
    date: "2026-10-13",
    title: "Taskeni opens: boards, tasks, and two-step sign-in",
    tags: ["New"],
    body: `The first version of Taskeni.

- **Workspaces and boards** with Board, List, Table, and Timeline views, templates, labels, completion lists, and task limits.
- **Tasks** with keys like TSK-12, checklists, subtasks, blocked-by links, custom fields, time tracking with estimates, reminders, recurring tasks, comments with reactions, and file uploads.
- **Home, My tasks, notifications, and team activity.**
- **Members and guests**, with invitations by email or link, and private boards.
- **Two-step sign-in** with an authenticator app and ten backup codes.`,
  },
  {
    date: "2026-10-13",
    title: "Polish and accessibility",
    tags: ["Improved", "Fixed"],
    body: `- Better contrast for status text, priority labels, and the notification badge.
- Dialogs are labeled and keep keyboard focus; Escape closes previews and the task view.
- Layouts adjust better on small screens, and motion respects your reduced-motion setting.
- A reconnecting banner appears when you're offline, and your edits are sent when the connection returns.
- Sign-in and account fields work with password managers and one-time code autofill.
- Fixed task tabs, the two-step sign-in QR code, and onboarding after accepting an invitation.`,
  },
];
