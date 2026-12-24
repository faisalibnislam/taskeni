/*
 * Feature layer: screens and overlays added on top of the design's views. Each export is a slot
 * the views (or the controller's render) mount; the components read the controller passed as
 * `v.ctrl` / `app` and call Convex directly where they need server data.
 */
import { lazyScreen } from './lazyScreen';

export { GlobalLayer } from './GlobalLayer';
export { preloadScreens } from './lazyScreen';
// Screens most visits never open load on their own (lazyScreen.jsx).
export const SettingsPage = lazyScreen(() => import('./settings/SettingsPage'), 'SettingsPage');
export { BoardCalendar } from './board/BoardCalendar';
export { QuickFilters } from './board/QuickFilters';
export { LabelRows } from './board/LabelRows';
export { TimelineBar } from './board/TimelineBar';
export { BoardScrollbar } from './board/BoardScrollbar';
export { BoardGuide, GuideFirstVisit } from './board/BoardGuide';
export { Swimlanes } from './board/Swimlanes';
export { PresenceFaces } from './Presence';
export { TaskExtras, TaskLinks, TaskMarkdown, CommentComposer } from './task/TaskExtras';
export { SyncStatus } from './SyncStatus';
export { HomeExtras, PeopleLoad, TeamBreakdown, CatchUpButton, TeamInsights, DeepDive, TeamSignals } from './home/HomeExtras';
export { AtAGlance } from './home/AtAGlance';
export { MyHome, HomeInbox } from './home/MyHome';
export const ActivityPage = lazyScreen(() => import('./activity/ActivityPage'), 'ActivityPage');
export { InboxPage } from './inbox/InboxPage';
export { TaskFocus } from './task/TaskFocus';
export const Workload = lazyScreen(() => import('./people/Workload'), 'Workload');
export { ServerSearch, SmartResults } from './people/ServerSearch';
export const Reports = lazyScreen(() => import('./reports/Reports'), 'Reports');
export const TeamPage = lazyScreen(() => import('./team/TeamPage'), 'TeamPage');
export { ProofImage, PinTag } from './task/ProofImage';
