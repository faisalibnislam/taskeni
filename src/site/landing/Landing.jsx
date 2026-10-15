'use client';

/*
 * The landing page's behaviour, ported from the design's script (design-reference/Taskeni
 * Landing.dc.html). The markup is generated into src/site/generated/landing by
 * scripts/port-site.mjs; this supplies its `v` values and runs the motion. The first render is
 * deterministic (no clock reads), so the server HTML and the browser agree; timers start after mount.
 */
import { useCallback, useEffect, useMemo, useState } from 'react';
import LandingView from '../generated/landing/LandingView';

const SHOTS = [['board', 'Board view'], ['list', 'List view'], ['table', 'Table view'], ['timeline', 'Timeline view']];
const TOASTS = [
  { who: 'Priya', initials: 'PR', bg: '#F2AE9F', text: 'moved "Pricing page" to In review' },
  { who: 'Marco', initials: 'MR', bg: '#AED8DC', text: 'completed "Fix sign-up redirect"' },
  { who: 'Dana', initials: 'DF', bg: '#FBE77C', text: 'mentioned you on "Launch email"' },
  { who: 'Amara', initials: 'AC', bg: '#BEDC8C', text: 'logged 1h 30m on "Product tour"' },
  { who: 'Jun', initials: 'JW', bg: '#ECEAD9', text: 'added 3 subtasks to "Press kit"' },
];
const VIEWS = [
  { label: 'Board', icon: 'columns-3', view: 'board', chip: '#FBE77C', desc: 'Lists as columns. Drag cards between them and set a completion list that closes tasks for you.' },
  { label: 'List', icon: 'list', view: 'list', chip: '#BEDC8C', desc: 'Every task in rows, grouped by list, sorted by due date, priority, or title.' },
  { label: 'Table', icon: 'table-2', view: 'table', chip: '#AED8DC', desc: 'Columns for assignees, due dates, time tracked, and your custom fields, sorted by due date, priority, or title.' },
  { label: 'Timeline', icon: 'calendar-days', view: 'timeline', chip: '#F2AE9F', desc: 'Four weeks at a time, with a line for today. See what overlaps before it collides.' },
  { label: 'My tasks', icon: 'circle-check', view: 'mytasks', chip: '#FBE77C', desc: 'Everything assigned to you across every board, split into overdue, today, and upcoming.' },
  { label: 'Team activity', icon: 'message-square', view: 'activity', chip: '#BEDC8C', desc: 'A day-by-day record of moves, edits, and comments, filtered by person or board.' },
];
const COLS = [{ id: 'todo', name: 'To do', dot: '#8A8672' }, { id: 'doing', name: 'In progress', dot: '#7AB5BA' }, { id: 'done', name: 'Done', dot: '#92A96B' }];
const START_CARDS = [
  { id: 'c1', col: 'todo', title: 'Write the launch email', tag: 'Marketing', tagBg: '#F2AE9F', who: 'MR', avBg: '#AED8DC', key: 'TSK-301', done: false },
  { id: 'c2', col: 'todo', title: 'Final pass on pricing page', tag: 'Design', tagBg: '#AED8DC', who: 'PR', avBg: '#F2AE9F', key: 'TSK-302', done: false },
  { id: 'c3', col: 'doing', title: 'Fix sign-up redirect', tag: 'Dev', tagBg: '#BEDC8C', who: 'DF', avBg: '#FBE77C', key: 'TSK-298', done: false },
  { id: 'c4', col: 'doing', title: 'Record the product tour', tag: 'Marketing', tagBg: '#F2AE9F', who: 'AC', avBg: '#BEDC8C', key: 'TSK-296', done: false },
  { id: 'c5', col: 'done', title: 'Press kit screenshots', tag: 'Design', tagBg: '#AED8DC', who: 'JW', avBg: '#ECEAD9', key: 'TSK-290', done: true },
];
const RX = [['agree', 'check', 'Agree'], ['great', 'star', 'Great'], ['seen', 'eye', 'Seen']];
const UC = [
  { title: 'Design reviews that close', team: 'Product design team of 6', icon: 'layout-grid', bg: '#AED8DC', challenge: 'Feedback arrived in chat, email, and comments on three different files. Nobody knew which version was approved or who still owed a review.', steps: [{ n: 1, title: 'One board per project', body: 'Lists for Exploring, In review, Changes, and Approved, with Approved set as the completion list.' }, { n: 2, title: 'Review on the task', body: 'Designers attach the file, tag reviewers with @mentions, and collect Agree reactions instead of threads.' }, { n: 3, title: 'Share with the client', body: 'Clients join as guests on that one board and see only the work meant for them.' }], tags: ['Board view', 'Attachments', 'Mentions', 'Guests'] },
  { title: 'Sprints without the spreadsheet', team: 'Engineering team of 12', icon: 'table-2', bg: '#BEDC8C', challenge: 'Standups ran long because nobody could see what was blocked, and estimates lived in a spreadsheet that drifted from the board.', steps: [{ n: 1, title: 'Break work down', body: 'Each feature gets subtasks and blocked-by links, so anyone can see what a task is waiting on before standup.' }, { n: 2, title: 'Estimate and track', body: 'Engineers log time against an estimate with the built-in timer. Table view shows tracked hours for every task.' }, { n: 3, title: 'Cap work in progress', body: 'A task limit on In progress turns the count red when the team takes on too much.' }], tags: ['Table view', 'Dependencies', 'Time tracking', 'Task limits'] },
  { title: 'Launches that land on time', team: 'Marketing team of 8', icon: 'calendar-days', bg: '#F2AE9F', challenge: 'Campaign dates lived in a calendar, tasks lived on a board, and weekly posts had to be recreated by hand every Monday.', steps: [{ n: 1, title: 'Plan on a timeline', body: 'Every campaign task gets a start and due date, so overlaps show up in Timeline view weeks ahead.' }, { n: 2, title: 'Automate the routine', body: 'Weekly posts and monthly reports repeat on their own schedule and land on the board on time.' }, { n: 3, title: 'Never miss a date', body: 'Reminders go out a day or a week before each deadline to whoever owns the task.' }], tags: ['Timeline view', 'Recurring tasks', 'Reminders', 'Custom fields'] },
];
const SECURITY = [
  { icon: 'lock', title: 'Two-step verification', body: 'Authenticator codes plus ten single-use backup codes.' },
  { icon: 'users', title: 'Guest access', body: 'Invite outside people to one board, nothing else.' },
  { icon: 'eye', title: 'Private boards', body: 'Only the people on the board can open its tasks.' },
  { icon: 'link', title: 'One-time links', body: 'Invite and reset links use secret tokens that expire.' },
  { icon: 'triangle-alert', title: 'Sign-in protection', body: 'After ten wrong passwords in an hour, sign-in makes you wait.' },
  { icon: 'download', title: 'Your data, yours', body: 'Export a workspace or your personal data any time.' },
];
const CTA_CARDS = [
  { i: 0, label: 'Launch email sent', x: '6%', y: '18%', r: '-6deg' },
  { i: 1, label: 'Pricing page approved', x: '72%', y: '12%', r: '5deg' },
  { i: 2, label: 'Tour recorded', x: '10%', y: '72%', r: '4deg' },
  { i: 3, label: 'Press kit shipped', x: '74%', y: '70%', r: '-4deg' },
];
const TIMER_START = 72 * 60 + 14; // the hero timer reads 01:12:14 and counts up
const pad = (n) => String(n).padStart(2, '0');
const ease = (t) => 1 - Math.pow(1 - t, 3);

function useMotionAllowed() {
  const [ok, setOk] = useState(false);
  useEffect(() => {
    const mq = window.matchMedia ? window.matchMedia('(prefers-reduced-motion: reduce)') : null;
    const set = () => setOk(!(mq && mq.matches));
    set();
    if (mq) mq.addEventListener('change', set);
    return () => { if (mq) mq.removeEventListener('change', set); };
  }, []);
  return ok;
}

function confetti(colId) {
  const col = document.querySelector('[data-col="' + colId + '"]');
  if (!col) return;
  const r = col.getBoundingClientRect();
  const colors = ['#FBE77C', '#BEDC8C', '#AED8DC', '#F2AE9F', '#1B1A14'];
  for (let i = 0; i < 26; i++) {
    const s = document.createElement('span');
    Object.assign(s.style, { position: 'fixed', left: r.left + r.width / 2 + 'px', top: r.top + 40 + 'px', width: '8px', height: 6 + Math.random() * 8 + 'px', borderRadius: '2px', background: colors[i % colors.length], pointerEvents: 'none', zIndex: 99 });
    document.body.appendChild(s);
    const dx = (Math.random() - 0.5) * 320;
    const dy = -80 - Math.random() * 160;
    s.animate([
      { transform: 'translate(0,0) rotate(0)', opacity: 1 },
      { transform: 'translate(' + dx + 'px,' + dy + 'px) rotate(' + Math.random() * 540 + 'deg)', opacity: 1, offset: 0.55 },
      { transform: 'translate(' + dx * 1.2 + 'px,' + (dy + 260) + 'px) rotate(' + Math.random() * 900 + 'deg)', opacity: 0 },
    ], { duration: 1300 + Math.random() * 500, easing: 'cubic-bezier(.2,.8,.3,1)' }).onfinish = () => s.remove();
  }
}

export default function Landing() {
  const motion = useMotionAllowed();
  const [tick, setTick] = useState(0); // seconds since mount
  const [hero, setHero] = useState({ view: 0, auto: true });
  const [toastIdx, setToastIdx] = useState(0);
  const [cad, setCad] = useState(0);
  const [view, setView] = useState({ idx: 0, t: 0, auto: true });
  const [keys, setKeys] = useState({ cmd: false, k: false });
  const [search, setSearch] = useState({ open: false, step: 0 });
  const [otp, setOtp] = useState({ code: '482 913', left: 30 });
  const [react, setReact] = useState({ agree: { n: 4, on: false }, great: { n: 2, on: false }, seen: { n: 7, on: false } });
  const [bump, setBump] = useState(null);
  const [statT, setStatT] = useState(0);
  const [uc, setUc] = useState(0);
  const [cards, setCards] = useState(START_CARDS);
  const [drag, setDrag] = useState(null);
  const [over, setOver] = useState(null);
  const [draft, setDraft] = useState('');
  const [you, setYou] = useState(null);

  // One clock for the hero, toasts, cadences, the OTP countdown, and the view auto-advance.
  useEffect(() => {
    let heroBucket = Math.floor(Date.now() / 3800);
    let toastBucket = Math.floor(Date.now() / 3200);
    const id = setInterval(() => {
      const now = Date.now();
      setTick((t) => t + 1);
      if (Math.floor(now / 3800) !== heroBucket) { heroBucket = Math.floor(now / 3800); setHero((h) => (h.auto ? { ...h, view: (h.view + 1) % 4 } : h)); }
      if (Math.floor(now / 3200) !== toastBucket) { toastBucket = Math.floor(now / 3200); setToastIdx((i) => (i + 1) % 5); setCad((c) => (c + 1) % 4); }
      setOtp((o) => (o.left - 1 <= 0 ? { code: String(Math.floor(Math.random() * 1e6)).padStart(6, '0').replace(/(\d{3})/, '$1 '), left: 30 } : { ...o, left: o.left - 1 }));
      setView((vw) => (vw.auto ? (vw.t + 1 >= 6 ? { idx: (vw.idx + 1) % 6, t: 0, auto: true } : { ...vw, t: vw.t + 1 }) : vw));
    }, 1000);
    return () => clearInterval(id);
  }, []);

  // Stats count up once they scroll into view.
  useEffect(() => {
    const el = document.querySelector('[aria-label="Taskeni in numbers"]');
    if (!el || !('IntersectionObserver' in window)) { const id = requestAnimationFrame(() => setStatT(1.3)); return () => cancelAnimationFrame(id); }
    let fast = null;
    const io = new IntersectionObserver((ents) => {
      if (!ents.some((e) => e.isIntersecting)) return;
      io.disconnect();
      fast = setInterval(() => setStatT((t) => { if (t >= 1.3) { clearInterval(fast); return t; } return t + 0.1; }), 100);
    }, { threshold: 0.1 });
    io.observe(el);
    return () => { io.disconnect(); if (fast) clearInterval(fast); };
  }, []);

  const pressK = useCallback(() => {
    setKeys({ cmd: true, k: true });
    setSearch({ open: true, step: 0 });
    setTimeout(() => setKeys({ cmd: false, k: false }), 220);
  }, []);

  // "launch" types itself into the search box, one letter every 120 ms.
  useEffect(() => {
    if (!search.open || search.step >= 6) return undefined;
    const id = setTimeout(() => setSearch((s) => ({ ...s, step: s.step + 1 })), 120);
    return () => clearTimeout(id);
  }, [search]);

  useEffect(() => {
    const down = (e) => {
      const k = (e.key || '').toLowerCase();
      if (e.key === 'Meta' || e.key === 'Control') setKeys((x) => ({ ...x, cmd: true }));
      if (k === 'k' && (e.metaKey || e.ctrlKey)) { e.preventDefault(); pressK(); }
      if (e.key === 'Escape') setSearch((s) => ({ ...s, open: false }));
    };
    const up = (e) => { if (e.key === 'Meta' || e.key === 'Control') setKeys((x) => ({ ...x, cmd: false })); };
    window.addEventListener('keydown', down);
    window.addEventListener('keyup', up);
    return () => { window.removeEventListener('keydown', down); window.removeEventListener('keyup', up); };
  }, [pressK]);

  // The toast pops in each time it changes.
  useEffect(() => {
    if (!motion) return;
    const el = document.querySelector('[data-toast]');
    if (el) el.animate([{ opacity: 0, transform: 'translateY(10px) scale(.97)' }, { opacity: 1, transform: 'none' }], { duration: 420, easing: 'cubic-bezier(.2,.8,.3,1)' });
  }, [toastIdx, motion]);

  // Scroll reveals, ambient motion, parallax, and the reading progress bar.
  useEffect(() => {
    const anims = [];
    let io = null;
    if ('IntersectionObserver' in window) {
      io = new IntersectionObserver((ents) => ents.forEach((en) => {
        if (!en.isIntersecting) return;
        const el = en.target;
        io.unobserve(el);
        el.setAttribute('data-seen', '');
        if (motion) el.animate([{ opacity: 0, transform: 'translateY(26px)' }, { opacity: 1, transform: 'none' }], { duration: 700, easing: 'cubic-bezier(.2,.8,.3,1)', fill: 'backwards', delay: Number(el.dataset.d) || 0 });
      }), { threshold: 0.12 });
      document.querySelectorAll('[data-reveal]:not([data-seen])').forEach((el) => io.observe(el));
    }
    if (!motion) return () => { if (io) io.disconnect(); };
    const A = (sel, kf, opt) => document.querySelectorAll(sel).forEach((el) => anims.push(el.animate(kf, { iterations: Infinity, easing: 'ease-in-out', ...opt })));
    const box = document.querySelector('[data-cursor="a"]');
    const W = box ? box.parentElement.clientWidth : 900;
    const H = box ? box.parentElement.clientHeight : 520;
    const path = (pts) => pts.concat([pts[0]]).map((p) => ({ transform: 'translate(' + Math.round(p[0] * W) + 'px,' + Math.round(p[1] * H) + 'px)' }));
    A('[data-cursor="a"]', path([[0.42, 0.62], [0.55, 0.78], [0.72, 0.6], [0.5, 0.45]]), { duration: 11000 });
    A('[data-cursor="b"]', path([[0.7, 0.3], [0.62, 0.55], [0.84, 0.7], [0.88, 0.4]]), { duration: 13000 });
    A('[data-float="1"]', [{ transform: 'translateY(0) rotate(-3deg)' }, { transform: 'translateY(-14px) rotate(-1deg)' }, { transform: 'translateY(0) rotate(-3deg)' }], { duration: 6000 });
    A('[data-float="2"]', [{ transform: 'translateY(0) rotate(3deg)' }, { transform: 'translateY(12px) rotate(1deg)' }, { transform: 'translateY(0) rotate(3deg)' }], { duration: 7000 });
    document.querySelectorAll('[data-drift]').forEach((el, i) => anims.push(el.animate([{ translate: '0 0' }, { translate: (i % 2 ? '-' : '') + '10px -12px' }, { translate: '0 0' }], { duration: 5000 + i * 900, iterations: Infinity, easing: 'ease-in-out' })));
    const onScroll = () => {
      const d = document.documentElement;
      const p = d.scrollHeight > innerHeight ? scrollY / (d.scrollHeight - innerHeight) : 0;
      const pb = document.querySelector('[data-progress]');
      if (pb) pb.style.transform = 'scaleX(' + p.toFixed(4) + ')';
      document.querySelectorAll('[data-parallax]').forEach((el) => {
        const r = el.parentElement.getBoundingClientRect();
        const q = (r.top + r.height / 2 - innerHeight / 2) / innerHeight;
        el.style.transform = 'translateY(' + (q * 40).toFixed(1) + 'px) rotate(' + (q * -3).toFixed(2) + 'deg)';
      });
    };
    window.addEventListener('scroll', onScroll, { passive: true });
    onScroll();
    return () => { if (io) io.disconnect(); anims.forEach((a) => a.cancel()); window.removeEventListener('scroll', onScroll); };
  }, [motion]);

  const moveCard = useCallback((id, col) => {
    setCards((cur) => {
      const was = cur.find((c) => c.id === id);
      if (col === 'done' && was && was.col !== 'done' && motion) setTimeout(() => confetti('done'), 0);
      return cur.map((c) => (c.id === id ? { ...c, col, done: col === 'done' ? true : c.col === 'done' ? false : c.done } : c));
    });
    setDrag(null);
    setOver(null);
  }, [motion]);

  const v = useMemo(() => {
    const el = TIMER_START + tick;
    const cnt = (n) => Math.round(n * ease(Math.min(1, statT / 1.2)));
    const doneN = cards.filter((c) => c.done).length;
    const q = 'launch'.slice(0, search.step);
    const typed = search.open ? q : '';
    return {
      stats: [
        { value: '5', unit: 'views', label: 'Board, List, Table, Calendar, and Timeline on every board, on every plan.' },
        { value: cnt(60), unit: 'seconds', label: 'From sign-up to your first board with lists, labels, and a template.' },
        { value: cnt(10), unit: 'built in', label: 'Subtasks, dependencies, time tracking, custom fields, reminders, recurring tasks, templates, saved filters, guests, two-step sign-in.' },
        { value: '0', unit: 'add-ons', label: 'Nothing to install, license, or keep updated to get the features above.' },
      ],
      you: you ? { display: 'flex', x: you.x + 'px', y: you.y + 'px', cursor: 'none' } : { display: 'none', x: '0px', y: '0px', cursor: 'default' },
      onYouMove: (e) => { const r = e.currentTarget.getBoundingClientRect(); setYou({ x: Math.round(e.clientX - r.left - 3), y: Math.round(e.clientY - r.top - 3) }); },
      onYouLeave: () => setYou(null),
      heroShots: SHOTS.filter((x, i) => i === hero.view || i === (hero.view + 1) % 4).map((x) => { const i = SHOTS.indexOf(x); return { view: x[0], alt: 'Taskeni ' + x[1], opacity: hero.view === i ? 1 : 0, scale: hero.view === i ? 1 : 1.03 }; }),
      timer: pad(Math.floor(el / 3600)) + ':' + pad(Math.floor(el / 60) % 60) + ':' + pad(el % 60),
      toast: TOASTS[toastIdx],
      views: VIEWS.map((x, i) => ({
        label: x.label, icon: x.icon, chip: x.chip, desc: x.desc,
        bg: view.idx === i ? '#FFFFFF' : 'transparent', border: view.idx === i ? 'rgba(27,26,20,.1)' : 'transparent',
        descDisplay: view.idx === i ? 'block' : 'none',
        progress: view.idx === i ? (view.auto ? ((view.t + 1) / 6) * 100 + '%' : '100%') : '0%',
        onClick: () => setView({ idx: i, t: 0, auto: false }),
      })),
      viewShots: VIEWS.filter((x, i) => i === view.idx || i === (view.idx + 1) % 6).map((x) => { const i = VIEWS.indexOf(x); return { view: x.view, alt: 'Taskeni ' + x.label, opacity: view.idx === i ? 1 : 0, y: view.idx === i ? '0px' : '14px' }; }),
      demo: {
        summary: cards.length + ' tasks · ' + doneN + ' done',
        pct: (cards.length ? (doneN / cards.length) * 100 : 0) + '%',
        pctLabel: (cards.length ? Math.round((doneN / cards.length) * 100) : 0) + '%',
        draft,
        onDraft: (e) => setDraft(e.target.value),
        onAdd: (e) => { e.preventDefault(); const t = draft.trim(); if (!t) return; const n = cards.length + 303; setDraft(''); setCards(cards.concat([{ id: 'n' + n, col: 'todo', title: t.slice(0, 80), tag: 'New', tagBg: '#FBE77C', who: 'YOU', avBg: '#FBE77C', key: 'TSK-' + n, done: false }])); },
        cols: COLS.map((c, ci) => {
          const list = cards.filter((x) => x.col === c.id);
          const isOver = over === c.id;
          return {
            id: c.id, name: c.name, dot: c.dot, count: list.length, isFirst: ci === 0,
            bg: isOver ? '#FBF6D4' : '#F5F4E9', dash: isOver ? '#C9B33A' : 'transparent',
            onOver: (e) => { e.preventDefault(); if (over !== c.id) setOver(c.id); },
            onLeave: () => setOver((o) => (o === c.id ? null : o)),
            onDrop: (e) => { e.preventDefault(); const id = drag || (e.dataTransfer && e.dataTransfer.getData('text/plain')); if (id) moveCard(id, c.id); },
            cards: list.map((x) => ({
              id: x.id, title: x.title, tag: x.tag, tagBg: x.tagBg, who: x.who, avBg: x.avBg, key: x.key, done: x.done,
              color: x.done ? '#8A8672' : '#1B1A14', deco: x.done ? 'line-through' : 'none', opacity: drag === x.id ? 0.45 : 1,
              nextDisplay: ci < 2 ? 'inline-flex' : 'none', nextLabel: ci < 2 ? 'Move to ' + COLS[ci + 1].name : '',
              onNext: () => moveCard(x.id, COLS[ci + 1] ? COLS[ci + 1].id : c.id),
              onDragStart: (e) => { if (e.dataTransfer) { e.dataTransfer.setData('text/plain', x.id); e.dataTransfer.effectAllowed = 'move'; } setDrag(x.id); },
              onDragEnd: () => { setDrag(null); setOver(null); },
              onToggle: () => {
                const nd = !x.done;
                setCards(cards.map((y) => (y.id === x.id ? { ...y, done: nd, col: nd ? 'done' : y.col === 'done' ? 'doing' : y.col } : y)));
                if (nd && x.col !== 'done' && motion) setTimeout(() => confetti('done'), 0);
              },
            })),
          };
        }),
      },
      keycaps: [['cmd', '⌘'], ['k', 'K']].map((k) => ({ label: k[1], bg: keys[k[0]] ? '#FBE77C' : '#2A2921', color: keys[k[0]] ? '#1B1A14' : '#F5F4E9', y: keys[k[0]] ? '3px' : '0px', shadow: keys[k[0]] ? '0 1px 0 #3A382F' : '0 4px 0 #3A382F', onClick: pressK })),
      search: {
        query: typed || 'Search boards and tasks',
        qColor: typed ? '#1B1A14' : '#8A8672',
        groups: [
          { title: 'Boards', items: [{ icon: 'columns-3', title: 'Launch week', meta: '6 tasks', bg: 'transparent' }] },
          { title: 'Tasks', items: [{ icon: 'circle-check', title: 'Write the launch email', meta: 'TSK-301', bg: '#FBF6D4' }, { icon: 'circle-check', title: 'Launch week checklist', meta: 'TSK-296', bg: 'transparent' }] },
        ],
      },
      otp: { code: otp.code, offset: (125.66 * (1 - otp.left / 30)).toFixed(2) },
      cadences: ['Every Monday', 'Weekdays', '1st of the month', 'Every 2 weeks'].map((l, i) => ({ label: l, bg: cad === i ? '#FFFFFF' : 'rgba(255,255,255,.45)' })),
      reactions: RX.map((r) => {
        const st = react[r[0]];
        return {
          icon: r[1], label: r[2], count: st.n, bg: st.on ? '#FBE77C' : '#FFFFFF', border: st.on ? 'rgba(27,26,20,.2)' : 'rgba(27,26,20,.1)', scale: bump === r[0] ? 1.12 : 1,
          onClick: () => { setReact({ ...react, [r[0]]: { n: st.n + (st.on ? -1 : 1), on: !st.on } }); setBump(r[0]); setTimeout(() => setBump(null), 180); },
        };
      }),
      ucTabs: ['Design', 'Development', 'Marketing'].map((l, i) => ({ label: l, on: uc === i, bg: uc === i ? '#FFFFFF' : 'transparent', shadow: uc === i ? '0 1px 3px rgba(27,26,20,.14)' : 'none', onClick: () => setUc(i) })),
      uc: UC[uc],
      ucViews: ['board', 'table', 'timeline'].filter((x, i) => i === uc).map((x) => ({ view: x, alt: 'Taskeni ' + x + ' view', display: 'block' })),
      security: SECURITY,
      ctaCards: CTA_CARDS,
    };
  }, [tick, hero, toastIdx, view, keys, search, otp, react, bump, statT, uc, cards, drag, over, draft, you, cad, pressK, moveCard, motion]);

  return <LandingView v={v} />;
}
