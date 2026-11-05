/*
 * Feature layer: screens and overlays added on top of the design's views. Each export is a slot
 * the views (or the controller's render) mount; the components read the controller passed as
 * `v.ctrl` / `app` and call Convex directly where they need server data.
 */
export { GlobalLayer } from './GlobalLayer';
export { SettingsPage } from './settings/SettingsPage';
export { BoardCalendar } from './board/BoardCalendar';
export { QuickFilters } from './board/QuickFilters';
export { BoardScrollbar } from './board/BoardScrollbar';
export { BoardGuide, GuideFirstVisit } from './board/BoardGuide';
export { Swimlanes } from './board/Swimlanes';
export { PresenceFaces } from './Presence';
export { TaskExtras, TaskMarkdown, CommentComposer } from './task/TaskExtras';
export { SyncStatus } from './SyncStatus';
export { HomeExtras, PeopleLoad, TeamBreakdown, CatchUpButton, TeamInsights, DeepDive, TeamSignals } from './home/HomeExtras';
export { MyHome, HomeInbox } from './home/MyHome';
export { ActivityPage } from './activity/ActivityPage';
export { InboxPage } from './inbox/InboxPage';
export { TaskFocus } from './task/TaskFocus';
export { Workload } from './people/Workload';
export { ServerSearch, SmartResults } from './people/ServerSearch';
export { Reports } from './reports/Reports';
export { TeamPage } from './team/TeamPage';
export { ProofImage, PinTag } from './task/ProofImage';
