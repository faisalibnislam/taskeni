'use client';

/*
 * The app screens the compare pages show, by id (see ./match.ts): the coded desktop app from
 * ../home/AppScreens.jsx in a plain window, scaled to fit. Sample data only; the screens animate
 * while on screen and rest, finished, with prefers-reduced-motion.
 */
import { Icon } from '@/site/ui';
import { CAPS } from '../keni/data';
import { BoardScreen, DesktopWindow, HomeScreen, KeniDesk, TaskScreen, ViewScreen } from '../home/AppScreens';

const ASK = CAPS.find((c) => c.id === 'ask');

/** Keni AI docked beside the board, finished: the question, what it read, and the answer. */
function KeniPanel() {
  if (!ASK) return null;
  return (
    <div className="cp-keni">
      <div className="cp-keni-top">
        {/* eslint-disable-next-line @next/next/no-img-element */}
        <img src="/brand/keni-ai-mark.svg" alt="" width={22} height={22} />
        <b>{ASK.place}</b><span>{ASK.sub}</span>
      </div>
      <div className="cp-keni-body">
        <p className="cp-keni-ask">{ASK.input}</p>
        <div className="cp-keni-read"><Icon name="eye" size={14} />Read{ASK.sources.map((s) => <span key={s}>{s}</span>)}</div>
        <div className="cp-keni-answer">
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img src="/brand/keni-ai-mark.svg" alt="" width={24} height={24} />
          <p>{ASK.answer}</p>
        </div>
      </div>
      <div className="cp-keni-foot">
        <div className="cp-keni-input">Ask about your boards, or type / for actions<Icon name="arrow-up" size={16} /></div>
        <p>{ASK.foot}</p>
      </div>
    </div>
  );
}

const SCREENS = {
  board: () => <BoardScreen />,
  list: () => <ViewScreen view="List" />,
  table: () => <ViewScreen view="Table" />,
  calendar: () => <ViewScreen view="Calendar" />,
  timeline: () => <ViewScreen view="Timeline" />,
  home: () => <HomeScreen />,
  task: () => <TaskScreen />,
  keni: () => <KeniDesk><KeniPanel /></KeniDesk>,
};

/** One screen in a desktop window. `label` describes it for screen readers. */
export function Shot({ id, label }) {
  const Screen = SCREENS[id] || SCREENS.board;
  return <DesktopWindow label={label}><Screen /></DesktopWindow>;
}
