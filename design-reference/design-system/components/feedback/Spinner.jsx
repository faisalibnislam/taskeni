import React from 'react';
import { Icon } from '../icon/Icon.jsx';

const SPIN_ID = 'taskeni-spin-keyframes';

/** Injects the one keyframe rule Taskeni motion needs. Safe to render many times. */
export function SpinKeyframes() {
  return <style id={SPIN_ID}>{'@keyframes taskeni-spin{to{transform:rotate(360deg)}}@keyframes taskeni-pulse{0%,100%{opacity:1}50%{opacity:.55}}'}</style>;
}

export function Spinner({ size = 16, color = 'currentColor', strokeWidth = 1.75, style = {} }) {
  return (
    <>
      <SpinKeyframes />
      <Icon
        name="loader-circle"
        size={size}
        color={color}
        strokeWidth={strokeWidth}
        style={{ animation: 'taskeni-spin var(--duration-slower) linear infinite', ...style }}
      />
    </>
  );
}
