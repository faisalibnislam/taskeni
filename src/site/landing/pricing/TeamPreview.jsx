'use client';

/*
 * The home page's Team monitoring screen (../home/TeamScreen.jsx), for the pricing page's "on every
 * plan" section. A client wrapper so the server page doesn't depend on that screen's props.
 */
import { TeamScreen } from '../home/TeamScreen';

export function TeamPreview() {
  return <TeamScreen />;
}
