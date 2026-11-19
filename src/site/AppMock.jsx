'use client';

/*
 * A static picture of the app for the marketing site, from design-reference/Taskeni App Mock.dc.html
 * (markup generated into src/site/generated/mock by scripts/port-site.mjs). It draws a 1120px-wide
 * canvas and scales it to the container, so it stays sharp at any size. Sample data only.
 */
import { useEffect, useRef, useState } from 'react';
import { DS } from '@/ds';
import MockView from './generated/mock/MockView';
import './mock.css';

const P = { dana: { name: 'Dana Fisk', color: 'orange' }, priya: { name: 'Priya Raman', color: 'teal' }, marco: { name: 'Marco Ruiz', color: 'blue' }, amara: { name: 'Amara Cole', color: 'lavender' }, jun: { name: 'Jun Wei', color: 'amber' } };
const card = (title, key, labels, priority, due, dueStatus, who, checklist, comments) => ({ title, key, labels: labels.map((l) => ({ label: l[0], tone: l[1] })), priority, due, dueStatus, assignees: who.map((w) => P[w]), assignee: P[who[0]], checklist, comments });
const COLUMNS = [
  { name: 'Ideas', cards: [card('How teams use board templates', 'TSK-270', [['Blog', 'blue']], 'low', null, null, ['dana'], null, 2), card('Recurring work without the noise', 'TSK-271', [['Blog', 'blue']], 'medium', 'Oct 2', 'later', ['priya'], null, null), card('Customer story: Northlight', 'TSK-276', [['Case study', 'leaf']], 'none', null, null, ['amara'], null, 1)] },
  { name: 'Drafting', cards: [card('September product notes', 'TSK-272', [['Newsletter', 'amber']], 'high', 'Tomorrow', 'soon', ['marco', 'dana'], '2/3', 3), card('Onboarding checklist copy', 'TSK-277', [['Docs', 'gray']], 'medium', 'Sep 29', 'soon', ['jun'], '1/4', null)] },
  { name: 'Editing', cards: [card('Permissions guide rewrite', 'TSK-273', [['Docs', 'gray']], 'high', 'Sep 20', 'overdue', ['jun'], null, 4), card('Pricing page FAQ', 'TSK-278', [['Web', 'melon']], 'urgent', 'Today', 'today', ['priya'], '3/5', 2)] },
  { name: 'Scheduled', cards: [card('Launch email for the calendar view', 'TSK-274', [['Email', 'melon']], 'medium', 'Sep 30', 'soon', ['marco'], null, 1)] },
].map((c) => ({ ...c, count: c.cards.length }));
const ALL = COLUMNS.reduce((a, c) => a.concat(c.cards.map((x) => ({ list: c.name, ...x }))), []);
const WD = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];
const TL = [['Permissions guide rewrite', 'TSK-273 · Editing', 1, 3, 'overdue', 'Jun'], ['Pricing page FAQ', 'TSK-278 · Editing', 5, 3, 'today', 'Priya'], ['September product notes', 'TSK-272 · Drafting', 6, 3, 'soon', 'Marco, Dana'], ['Onboarding checklist copy', 'TSK-277 · Drafting', 7, 4, 'soon', 'Jun'], ['Launch email for the calendar view', 'TSK-274 · Scheduled', 9, 3, 'soon', 'Marco'], ['Recurring work without the noise', 'TSK-271 · Ideas', 12, 5, 'later', 'Priya']];
const FILLS = { overdue: ['#F0CDBF', '#C68577'], today: ['#F7E6DE', 'rgba(27,26,20,.16)'], soon: ['#F7E6DE', 'rgba(27,26,20,.16)'], later: ['#A9D0D4', '#7AB5BA'] };

const BRAND = (
  <div style={{ display: 'flex', flexDirection: 'column', gap: 10, width: '100%' }}>
    {/* eslint-disable-next-line @next/next/no-img-element */}
    <img src="/brand/taskeni-logo.svg" alt="" style={{ display: 'block', height: 26, width: 'auto', margin: '2px 4px 0' }} />
    <div style={{ display: 'flex', alignItems: 'center', gap: 9, padding: '6px 8px', border: '1px solid var(--border-subtle)', borderRadius: "var(--radius-card)", background: 'var(--surface-subtle)' }}>
      <span style={{ display: 'inline-flex', alignItems: 'center', justifyContent: 'center', width: 24, height: 24, borderRadius: "var(--radius-control)", background: '#A9D0D4', font: '500 12px/1 var(--font-display)' }}>T</span>
      <span style={{ flex: 1, font: '500 14px/24px var(--font-core)' }}>Taskeni Team</span>
      <DS.Icon name="chevron-down" size={14} color="var(--text-tertiary)" />
    </div>
  </div>
);
const NAV_FOOTER = (
  <div style={{ display: 'flex', alignItems: 'center', gap: 10, padding: '10px 8px', borderTop: '1px solid var(--border-subtle)' }}>
    <DS.Avatar name="Dana Fisk" color="orange" size="sm" />
    <span style={{ flex: 1, minWidth: 0 }}>
      <span style={{ display: 'block', font: '500 13px/1.3 var(--font-core)' }}>Dana Fisk</span>
      <span style={{ display: 'block', font: 'var(--type-meta)', color: 'var(--text-tertiary)' }}>Owner · Design lead</span>
    </span>
    <DS.Icon name="settings" size={15} color="var(--text-tertiary)" />
  </div>
);

const STATIC = {
  viewOptions: [{ value: 'board', label: 'Board' }, { value: 'list', label: 'List' }, { value: 'table', label: 'Table' }, { value: 'timeline', label: 'Timeline' }],
  boardName: 'Content calendar', boardDesc: 'Everything published under the Taskeni name, from first idea to live.',
  people: [P.dana, P.priya, P.marco, P.amara, P.jun],
  brand: BRAND, navFooter: NAV_FOOTER,
  navProps: { style: { width: '100%', height: '100%', border: 'none' } },
  nav: [
    { title: 'Taskeni Team', items: [{ id: 'home', label: 'Home', icon: 'house' }, { id: 'my', label: 'My tasks', icon: 'circle-check', count: 8 }, { id: 'inbox', label: 'Notifications', icon: 'bell', count: 3 }, { id: 'activity', label: 'Team activity', icon: 'message-square' }] },
    { title: 'Boards', items: [{ id: 'b1', label: 'Content calendar', icon: 'calendar', count: 8 }, { id: 'b2', label: 'Customer support', icon: 'inbox', count: 5 }, { id: 'b3', label: 'Design studio', icon: 'layout-grid', count: 5 }, { id: 'b4', label: 'Product launch', icon: 'flag', count: 6 }, { id: 'b5', label: 'Hiring pipeline', icon: 'users', count: 4 }, { id: 'b6', label: 'Marketing campaigns', icon: 'star', count: 7 }, { id: 'b7', label: 'All boards', icon: 'layout-grid' }] },
    { title: 'Workspace', items: [{ id: 'm', label: 'Members', icon: 'users', count: 6 }, { id: 's', label: 'Settings', icon: 'settings' }] },
  ],
  darkBtn: { style: { background: 'var(--surface-inverse)', borderColor: 'var(--surface-inverse)', color: 'var(--text-inverse)' } },
  columns: COLUMNS,
  tableCols: [{ key: 'key', label: 'Key', width: 90 }, { key: 'title', label: 'Title', sortable: true }, { key: 'list', label: 'List', width: 110 }, { key: 'who', label: 'Assignees', width: 130 }, { key: 'prio', label: 'Priority', width: 90, sortable: true }, { key: 'due', label: 'Due', width: 90, sortable: true }, { key: 'time', label: 'Tracked', width: 90, align: 'right' }],
  tableRows: ALL.map((c, i) => ({ id: c.key, key: c.key, title: c.title, list: c.list, who: c.assignees.map((a) => a.name.split(' ')[0]).join(', '), prio: c.priority === 'none' ? '—' : c.priority.charAt(0).toUpperCase() + c.priority.slice(1), due: c.due || '—', time: ['1h 20m', '—', '45m', '2h 15m', '30m', '3h', '1h', '15m'][i % 8] })),
  tableSort: { key: 'due', dir: 'asc' },
  // A fixed three weeks (Sep 19 – Oct 9, 2026) so the server and browser draw the same days.
  tlDays: Array.from({ length: 21 }, (_, i) => { const d = new Date(Date.UTC(2026, 8, 19 + i)); const we = d.getUTCDay() === 0 || d.getUTCDay() === 6; return { wd: WD[d.getUTCDay()], n: String(d.getUTCDate()), bg: we ? 'var(--surface-muted)' : 'transparent', color: i === 7 ? 'var(--text-danger)' : 'var(--text-primary)' }; }),
  tlRows: TL.map((r) => ({ title: r[0], meta: r[1], left: (r[2] / 21 * 100) + '%', width: (r[3] / 21 * 100) + '%', bg: FILLS[r[4]][0], border: FILLS[r[4]][1], who: r[5] })),
  rowProps: { style: { background: 'var(--surface-default)', border: '1px solid var(--border-subtle)', borderRadius: "var(--radius-card)", padding: '0 14px' } },
  myGroups: [
    { title: 'Overdue', dot: 'var(--state-danger)', rows: [ALL[5]] },
    { title: 'Today', dot: 'var(--tk-hero, #F7E6DE)', rows: [ALL[6]] },
    { title: 'Upcoming', dot: 'var(--state-info)', rows: [ALL[3], ALL[4], ALL[7], ALL[1]] },
  ].map((g) => ({ ...g, count: g.rows.length })),
  actDays: [
    { label: 'Today', items: [{ name: 'Priya Raman', color: 'teal', text: 'moved', target: 'Pricing page FAQ', when: '10:42 AM' }, { name: 'Marco Ruiz', color: 'blue', text: 'commented on', target: 'September product notes', when: '10:15 AM' }, { name: 'Jun Wei', color: 'amber', text: 'logged 1h 30m on', target: 'Onboarding checklist copy', when: '9:58 AM' }, { name: 'Dana Fisk', color: 'orange', text: 'completed', target: 'Press kit screenshots', when: '9:20 AM' }] },
    { label: 'Yesterday', items: [{ name: 'Marco Ruiz', color: 'blue', text: 'moved', target: 'Launch email for the calendar view', when: '6:12 PM' }, { name: 'Dana Fisk', color: 'orange', text: 'mentioned Priya on', target: 'Pricing page FAQ', when: '5:40 PM' }, { name: 'Amara Cole', color: 'lavender', text: 'added 3 subtasks to', target: 'Customer story: Northlight', when: '5:04 PM' }, { name: 'Priya Raman', color: 'teal', text: 'set a reminder on', target: 'Launch email for the calendar view', when: '3:31 PM' }, { name: 'Jun Wei', color: 'amber', text: 'attached 2 files to', target: 'Permissions guide rewrite', when: '2:05 PM' }, { name: 'Amara Cole', color: 'lavender', text: 'completed', target: 'Case study interview notes', when: '11:18 AM' }] },
  ],
  homePct: 27,
  glance: [['Content calendar', '8 tasks · 29% done', 29, 1], ['Customer support', '7 tasks · 29% done', 29, 3], ['Design studio', '8 tasks · 38% done', 38, 0], ['Product launch', '9 tasks · 44% done', 44, 2], ['Hiring', '5 tasks · 20% done', 20, 1]].map((g) => ({ name: g[0], meta: g[1], pct: g[2] + '%', od: String(g[3]), odColor: g[3] ? 'var(--text-danger)' : 'var(--text-tertiary)' })),
  taskComments: [{ author: { name: 'Priya Raman', color: 'teal' }, time: '2 hours ago', body: 'Support gets this question weekly. Can we add a short table of who sees what?' }, { author: { name: 'Jun Wei', color: 'amber' }, time: '41 minutes ago', body: 'Added it under Guests. Ready for review once the screenshots are in.' }],
  dueTabs: [{ value: 'all', label: 'All' }, { value: 'overdue', label: 'Overdue' }, { value: 'soon', label: 'Due soon' }, { value: 'none', label: 'No date' }],
  homeRows: [ALL[5], ALL[6], ALL[3], ALL[4]],
  taskPeople: [P.jun, P.dana],
  subs: [{ title: 'Audit current permission roles', done: true }, { title: 'Draft guest access section', done: true }, { title: 'Review with support team', done: false }],
};

export function AppMock({ view = 'board', chrome = true, fill = false, style = undefined }) {
  const rootRef = useRef(null);
  const [box, setBox] = useState(null); // { scale, h } once measured
  useEffect(() => {
    const el = rootRef.current;
    if (!el) return undefined;
    const fit = () => { if (el.clientWidth) setBox({ scale: el.clientWidth / 1120, h: el.clientHeight }); };
    fit();
    const ro = typeof ResizeObserver !== 'undefined' ? new ResizeObserver(fit) : null;
    if (ro) ro.observe(el);
    return () => { if (ro) ro.disconnect(); };
  }, []);
  const scale = box ? box.scale : 0.8;
  const v = {
    ...STATIC,
    chrome: chrome !== false,
    isBoard: view === 'board', isList: view === 'list', isTable: view === 'table', isTimeline: view === 'timeline', isMy: view === 'mytasks', isActivity: view === 'activity', isHome: view === 'home', isTask: view === 'task',
    view: ['board', 'list', 'table', 'timeline'].includes(view) ? view : 'board',
    active: view === 'mytasks' ? 'my' : view === 'activity' ? 'activity' : view === 'home' ? 'home' : 'b1',
    scale, rootRef,
    outerH: fill ? '100%' : 'auto', ratio: fill ? 'auto' : '1120 / 660',
    canvasH: fill && box && box.h ? Math.max(660, Math.round(box.h / scale)) : 660,
  };
  return (
    <div style={{ ...style, opacity: box ? 1 : 0, transition: 'opacity 200ms' }} aria-hidden="true" inert>
      <MockView v={v} />
    </div>
  );
}
