'use client';

/*
 * The Product launch board drawn five ways, plus Home. Each task keeps the same data-flip id in
 * every view, so ProblemStory can slide a card from where it was to where it is now.
 */
import { Icon } from '@/site/ui';
import { TINT, Avatars } from '../bits';
import { LISTS, LIST_NAME, TODAY, PEOPLE, SCRAP_BY, addDays, dayNum, weekday, shortDate, longDate, daysBetween, lateLabel, dueState } from './data';

export function SourceMark({ id, size = 18 }) {
  const s = SCRAP_BY[id];
  if (!s) return null;
  if (id === 'notes') {
    // eslint-disable-next-line @next/next/no-img-element
    return <span className="ps-mark" style={{ width: size, height: size, background: TINT.amber[0] }}><img src="/brand/keni-ai-mark.svg" alt="" width={size - 6} height={size - 6} /></span>;
  }
  return (
    <span className="ps-mark" style={{ width: size, height: size, background: TINT[s.tint][0], color: TINT[s.tint][1] }}>
      {s.icon === '#' ? <b style={{ fontSize: Math.round(size * 0.62) }}>#</b> : <Icon name={s.icon} size={Math.round(size * 0.6)} />}
    </span>
  );
}

const Chip = ({ tint = 'sage', children, flip }) => (
  <span className="ps-chip" data-flip={flip} style={{ background: TINT[tint][0], color: TINT[tint][1] }}>{children}</span>
);

function DueChip({ t, withTime }) {
  const d = dueState(t);
  if (!d) return null;
  return (
    <Chip tint={d.tint}>
      {d.late ? <Icon name="circle-alert" size={11} /> : <Icon name="calendar" size={11} />}
      {d.text}{withTime && t.time && !d.late ? ' · ' + t.time : ''}
    </Chip>
  );
}

const LabelChips = ({ t }) => t.labels.map((l) => <Chip key={l} tint={l === 'bug' ? 'melon' : 'blue'}>{l}</Chip>);

function PrChip({ t }) {
  if (!t.pr) return null;
  return <Chip tint={t.pr === 'Merged' ? 'lilac' : 'leaf'} flip="pr"><Icon name="git-pull-request" size={11} />#214 {t.pr}</Chip>;
}

/* ───────── Board ───────── */

function Card({ t, fresh, ran }) {
  return (
    <div className="ps-card" data-flip={t.id} data-fresh={fresh ? '' : undefined} data-done={t.done ? '' : undefined}>
      {t.via ? <span className="ps-card-src"><SourceMark id={t.via} size={18} /></span> : null}
      <span className="ps-card-title">{t.title}</span>
      <span className="ps-card-meta">
        <DueChip t={t} />
        {t.priority ? <Chip tint="amber"><Icon name="flag" size={11} />{t.priority}</Chip> : null}
        <LabelChips t={t} />
        {t.files ? <Chip><Icon name="paperclip" size={11} />{t.files}</Chip> : null}
        <PrChip t={t} />
        {t.who.length ? <span className="ps-card-who"><Avatars who={t.who} /></span> : null}
      </span>
      {ran ? <span className="ps-card-ran"><Icon name="zap" size={12} />Review handoff ran</span> : null}
    </div>
  );
}

export function BoardView({ tasks, fresh, ran }) {
  return (
    <div className="ps-board">
      {LISTS.map(([id, name]) => {
        const here = tasks.filter((t) => t.list === id);
        return (
          <div key={id} className="ps-col" data-list={id}>
            <div className="ps-col-head"><i data-list={id} />{name}<span>{here.length}</span></div>
            {here.map((t) => <Card key={t.id} t={t} fresh={fresh.includes(t.id)} ran={ran && t.id === 'qa'} />)}
          </div>
        );
      })}
    </div>
  );
}

/* ───────── List ───────── */

export function ListView({ tasks, fresh }) {
  return (
    <div className="ps-list">
      {LISTS.map(([id, name]) => {
        const here = tasks.filter((t) => t.list === id).sort((a, b) => (a.due || '9').localeCompare(b.due || '9'));
        if (!here.length) return null;
        return (
          <div key={id} className="ps-list-group">
            <div className="ps-list-head"><i data-list={id} />{name}<span>{here.length}</span></div>
            {here.map((t) => (
              <div key={t.id} className="ps-row" data-flip={t.id} data-fresh={fresh.includes(t.id) ? '' : undefined} data-done={t.done ? '' : undefined}>
                <span className="ps-check" aria-hidden="true">{t.done ? <Icon name="check" size={11} /> : null}</span>
                <span className="ps-row-title">{t.title}</span>
                <span className="ps-row-meta">
                  <DueChip t={t} />
                  {t.priority ? <Chip tint="amber">{t.priority}</Chip> : null}
                  <PrChip t={t} />
                </span>
                <span className="ps-row-who">{t.who.length ? <Avatars who={t.who} /> : null}</span>
              </div>
            ))}
          </div>
        );
      })}
    </div>
  );
}

/* ───────── Table ───────── */

export function TableView({ tasks, fresh }) {
  return (
    <div className="ps-table">
      <div className="ps-tr ps-th"><span>Key</span><span>Title</span><span className="ps-c-list">List</span><span>Assignees</span><span className="ps-c-pri">Priority</span><span>Due</span></div>
      {tasks.map((t) => {
        const d = dueState(t);
        return (
          <div key={t.id} className="ps-tr" data-flip={t.id} data-fresh={fresh.includes(t.id) ? '' : undefined}>
            <span className="ps-key">{t.key}</span>
            <span className="ps-td-title">{t.title}</span>
            <span className="ps-c-list"><i data-list={t.list} />{LIST_NAME[t.list]}</span>
            <span>{t.who.length ? <Avatars who={t.who} /> : <span className="ps-dash">–</span>}</span>
            <span className="ps-c-pri">{t.priority || <span className="ps-dash">–</span>}</span>
            <span className={d && d.late ? 'ps-late' : undefined}>{t.due ? (d.late ? shortDate(t.due) : d.text === 'Today' ? 'Today' : shortDate(t.due)) : <span className="ps-dash">–</span>}</span>
          </div>
        );
      })}
    </div>
  );
}

/* ───────── Calendar: two weeks, Monday first ───────── */

const CAL_START = '2026-10-12';
export function CalendarView({ tasks, fresh }) {
  const days = Array.from({ length: 14 }, (_, i) => addDays(CAL_START, i));
  return (
    <div className="ps-cal">
      <div className="ps-cal-wd" aria-hidden="true">{days.slice(0, 7).map((d) => <span key={d}>{weekday(d)}</span>)}</div>
      <div className="ps-cal-grid">
        {days.map((d) => {
          const here = tasks.filter((t) => t.due === d);
          return (
            <div key={d} className="ps-cal-day" data-today={d === TODAY ? '' : undefined} data-past={d < TODAY ? '' : undefined} data-empty={here.length ? undefined : ''}>
              <span className="ps-cal-n"><b>{dayNum(d)}</b><em>{longDate(d)}</em></span>
              {here.map((t) => {
                const s = dueState(t);
                return (
                  <span key={t.id} className="ps-pill" data-flip={t.id} data-fresh={fresh.includes(t.id) ? '' : undefined} data-done={t.done ? '' : undefined}
                    style={{ background: TINT[t.done ? 'sage' : s.late ? 'melon' : t.via ? 'blue' : 'leaf'][0], color: TINT[t.done ? 'sage' : s.late ? 'melon' : t.via ? 'blue' : 'leaf'][1] }}>
                    {t.title}
                  </span>
                );
              })}
            </div>
          );
        })}
      </div>
    </div>
  );
}

/* ───────── Timeline: four weeks, start to due ───────── */

const TL_START = '2026-10-05';
const TL_DAYS = 28;
export function TimelineView({ tasks, fresh }) {
  const dated = tasks.filter((t) => t.due);
  const todayAt = (daysBetween(TL_START, TODAY) + 0.5) / TL_DAYS;
  return (
    <div className="ps-tl">
      <div className="ps-tl-head">
        <span />
        <span className="ps-tl-weeks">{[0, 7, 14, 21].map((o) => <span key={o}>{shortDate(addDays(TL_START, o))}</span>)}</span>
      </div>
      <div className="ps-tl-body">
        {dated.map((t) => {
          const from = Math.max(0, daysBetween(TL_START, t.start || t.due));
          const to = Math.min(TL_DAYS, daysBetween(TL_START, t.due) + 1);
          const s = dueState(t);
          return (
            <div key={t.id} className="ps-tl-row">
              <span className="ps-tl-name">{t.title}</span>
              <span className="ps-tl-track">
                <span className="ps-tl-bar" data-flip={t.id} data-fresh={fresh.includes(t.id) ? '' : undefined} data-done={t.done ? '' : undefined} data-late={s.late ? '' : undefined}
                  style={{ left: (from / TL_DAYS * 100) + '%', width: (Math.max(1, to - from) / TL_DAYS * 100) + '%' }}>
                  {t.who.length ? <Avatars who={t.who.slice(0, 1)} /> : null}
                </span>
              </span>
            </div>
          );
        })}
        <span className="ps-tl-today" style={{ '--f': todayAt }}><b>Today</b></span>
      </div>
    </div>
  );
}

/* ───────── Home: every board at a glance, and what needs a look ───────── */

export function HomeView({ tasks, trello }) {
  const open = tasks.filter((t) => !t.done);
  const overdue = open.filter((t) => t.due && t.due < TODAY);
  const today = open.filter((t) => t.due === TODAY);
  const done = tasks.filter((t) => t.done);
  const boards = [
    ['Product launch', overdue.length ? 'Needs attention' : 'On track', overdue.length ? 'amber' : 'leaf', overdue.length ? `${overdue.length} of ${open.length} open ${overdue.length === 1 ? 'is' : 'are'} overdue` : 'nothing overdue', Math.round(done.length / tasks.length * 100)],
    ['Content calendar', 'On track', 'leaf', 'nothing overdue', 64],
    ['Customer support', 'On track', 'leaf', 'nothing overdue', 58],
    ...(trello ? [['Press kit', 'On track', 'leaf', 'imported from Trello', 50]] : []),
  ];
  return (
    <div className="ps-home">
      <div className="ps-home-score">
        {[[open.length, 'Open', 'sage'], [overdue.length, 'Overdue', 'melon'], [today.length, 'Due today', 'amber'], [done.length, 'Done', 'leaf']].map(([n, label, tint]) => (
          <span key={label} className="ps-score" style={{ background: TINT[tint][0] }}><b style={{ color: TINT[tint][1] }}>{n}</b><small>{label}</small></span>
        ))}
      </div>
      <div className="ps-home-grid">
        <div className="ps-home-panel">
          <b className="ps-home-h">Every board at a glance</b>
          {boards.map(([name, status, tint, why, pct]) => (
            <div key={name} className="ps-health" data-flip={'b-' + name}>
              <span className="ps-health-top"><b>{name}</b><Chip tint={tint}>{status}</Chip></span>
              <small data-warn={tint === 'amber' ? '' : undefined}>{why}</small>
              <span className="ps-health-track"><i style={{ width: pct + '%' }} /></span>
            </div>
          ))}
        </div>
        <div className="ps-home-panel">
          <b className="ps-home-h">Needs a look</b>
          {overdue.map((t) => (
            <div key={t.id} className="ps-look" data-flip={t.id}>
              <Icon name="circle-alert" size={14} color="#96391F" />
              <span><b>{t.title}</b><small>{LIST_NAME[t.list]} · {PEOPLE[t.who[0]] || 'Unassigned'}</small></span>
              <Chip tint="melon">{lateLabel(t.due)}</Chip>
            </div>
          ))}
          {today.map((t) => (
            <div key={t.id} className="ps-look" data-flip={t.id}>
              <Icon name="clock" size={14} color="#7A5A12" />
              <span><b>{t.title}</b><small>{LIST_NAME[t.list]} · {PEOPLE[t.who[0]] || 'Unassigned'}</small></span>
              <Chip tint="amber">Due today</Chip>
            </div>
          ))}
          <div className="ps-home-foot"><Icon name="mail" size={13} />Your own overdue and due-today work also comes in the 8:00 digest.</div>
        </div>
      </div>
    </div>
  );
}
