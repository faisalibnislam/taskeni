'use client';

/*
 * The scraps: bits of work sitting in other tools. Each one is a real button (click, Enter or
 * Space pulls it in); with a mouse or pen it can also be dragged onto the Taskeni window.
 */
import { useRef } from 'react';
import { Icon } from '@/site/ui';
import { Avatars } from '../bits';
import { SourceMark } from './Views';

function Body({ id }) {
  switch (id) {
    case 'chat':
      return (
        <>
          <span className="ps-s-line"><Avatars who={['DF']} /><b>Dana Fisk</b><em>9:12</em></span>
          <span className="ps-s-text">Can someone write the launch brief by Friday 3pm? Marco?</span>
        </>
      );
    case 'email':
      return (
        <>
          <span className="ps-s-line"><b>Amara Cole</b><em>Yesterday</em></span>
          <span className="ps-s-text">Fwd: Confirm the venue for launch day</span>
          <span className="ps-s-foot"><Icon name="paperclip" size={12} />floorplan.pdf</span>
        </>
      );
    case 'slack':
      return (
        <>
          <span className="ps-s-line"><b>#launch</b><em>Marco Ruiz</em></span>
          <span className="ps-s-text">Pricing page still shows the old plan names</span>
          <span className="ps-s-foot"><Icon name="ellipsis" size={12} />Create task in Taskeni</span>
        </>
      );
    case 'github':
      return (
        <>
          <span className="ps-s-line"><b>Pull request #214</b><span className="ps-s-state">Open</span></span>
          <span className="ps-s-text">Fix sign-up redirect for invited users</span>
          <span className="ps-s-foot ps-s-code">tsk-61-signup-redirect</span>
        </>
      );
    case 'sheet':
      return (
        <>
          <span className="ps-s-line"><b>Q4 plan v7 FINAL (2)</b><em>Row 14</em></span>
          <span className="ps-s-grid">
            <span>Task</span><span>Owner</span><span>Due</span><span className="ps-s-opt">Status</span>
            <b>Send the launch email</b><b>Marco</b><b>Oct 16</b><b className="ps-s-opt">In progress</b>
          </span>
        </>
      );
    case 'notes':
      return (
        <>
          <span className="ps-s-line"><b>Launch sync notes</b><em>Mon</em></span>
          <span className="ps-s-bullets"><span>Amara drafts the pricing FAQ by Tuesday</span><span>Jun books the photographer today</span></span>
        </>
      );
    case 'trello':
      return (
        <>
          <span className="ps-s-line"><b>Press kit board</b><em>Doing</em></span>
          <span className="ps-s-labels" aria-hidden="true"><i /><i /></span>
          <span className="ps-s-text">Press kit screenshots</span>
          <span className="ps-s-foot"><Icon name="circle-check" size={12} />2/4<Icon name="clock" size={12} />Oct 28</span>
        </>
      );
    default:
      return null;
  }
}

/**
 * @param {{ s: object, pulled: boolean, onPull: (id: string, from?: DOMRect) => void, hitWindow: (x: number, y: number) => boolean, onDrag: (over: boolean | null) => void, i: number }} props
 */
export function Scrap({ s, pulled, onPull, hitWindow, onDrag, i }) {
  const drag = useRef(null);
  const swallow = useRef(false);

  const down = (e) => {
    if (pulled || e.pointerType === 'touch' || e.button !== 0) return;
    drag.current = { x: e.clientX, y: e.clientY, on: false };
    e.currentTarget.setPointerCapture(e.pointerId);
  };
  const move = (e) => {
    const d = drag.current;
    if (!d) return;
    const dx = e.clientX - d.x, dy = e.clientY - d.y;
    if (!d.on && Math.hypot(dx, dy) < 6) return;
    d.on = true;
    d.dx = dx; d.dy = dy;
    const el = e.currentTarget;
    el.dataset.drag = '';
    el.style.translate = `${dx}px ${dy}px`;
    onDrag(hitWindow(e.clientX, e.clientY));
  };
  const up = (e) => {
    const d = drag.current;
    drag.current = null;
    if (!d || !d.on) return;
    swallow.current = true;
    const el = e.currentTarget;
    const from = el.getBoundingClientRect();
    const over = hitWindow(e.clientX, e.clientY);
    el.style.translate = '';
    delete el.dataset.drag;
    onDrag(null);
    if (over) onPull(s.id, from);
    else if (el.animate) el.animate([{ translate: `${d.dx}px ${d.dy}px` }, { translate: '0 0' }], { duration: 420, easing: 'cubic-bezier(0.22, 1, 0.36, 1)' });
  };
  const cancel = (e) => {
    if (!drag.current) return;
    drag.current = null;
    e.currentTarget.style.translate = '';
    delete e.currentTarget.dataset.drag;
    onDrag(null);
  };
  const click = () => {
    if (swallow.current) { swallow.current = false; return; }
    if (!pulled) onPull(s.id);
  };

  return (
    <button type="button" className="ps-scrap" data-scrap={s.id} data-pulled={pulled ? '' : undefined} aria-disabled={pulled || undefined}
      style={{ '--x': s.x + '%', '--y': s.y + '%', '--r': s.r + 'deg', '--i': i }}
      onPointerDown={down} onPointerMove={move} onPointerUp={up} onPointerCancel={cancel} onClick={click}>
      <span className="lp-sr">{pulled ? '' : 'Pull into Taskeni: '}</span>
      <span className="ps-s-head"><SourceMark id={s.id} size={22} /><span className="ps-s-tool">{s.tool}</span></span>
      <Body id={s.id} />
      <span className="ps-s-done" aria-hidden={!pulled}><Icon name="check" size={12} />{s.landed}</span>
      {!pulled ? <span className="ps-s-hint" aria-hidden="true">Pull in<Icon name="arrow-right" size={12} /></span> : null}
    </button>
  );
}
