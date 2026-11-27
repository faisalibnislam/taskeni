'use client';

/*
 * The live app screens the feature and team pages show: the coded desktop app from
 * ./landing/home/AppScreens.jsx in a plain window, scaled to fit. Sample data only. The screens
 * animate while on screen and rest, finished, with prefers-reduced-motion.
 */
import { BoardScreen, DesktopWindow, HomeScreen, TaskScreen, ViewScreen } from './landing/home/AppScreens';

const SCREENS = {
  board: () => <BoardScreen />,
  list: () => <ViewScreen view="List" />,
  table: () => <ViewScreen view="Table" />,
  calendar: () => <ViewScreen view="Calendar" />,
  timeline: () => <ViewScreen view="Timeline" />,
  home: () => <HomeScreen />,
  mytasks: () => <HomeScreen />,
  task: () => <TaskScreen />,
  activity: () => <ViewScreen view="List" />,
};

/** One app screen by MockView name. `label` describes it for screen readers. */
export function FeatureShot({ view, label }) {
  const Screen = SCREENS[view] || SCREENS.board;
  return <DesktopWindow label={label}><Screen /></DesktopWindow>;
}
