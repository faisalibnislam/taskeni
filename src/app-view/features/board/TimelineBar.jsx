/*
 * One task's bar in a board's Timeline. Drag it to move the task, or drag either end to change its
 * start or due date; it snaps to whole days and shows the dates while it moves. From the keyboard,
 * Alt with ← or → moves it a day, and Alt Shift with ← or → moves the due date.
 */
import { useRef, useState } from 'react';

const DAYS = 28;

export function TimelineBar({ t }) {
  const bar = useRef(null);
  const press = useRef(null);
  const moved = useRef(false);
  const [drag, setDrag] = useState(null); // { from, to }: days the start and the due date have moved
  const from = drag ? drag.from : 0;
  const to = drag ? drag.to : 0;
  // Never shorter than a day.
  const clamp = (a, b) => (t.end + b < t.start + a ? null : { from: a, to: b });

  const down = (e) => {
    if (e.button !== 0 || !t.onDates) return;
    e.stopPropagation();
    e.preventDefault();
    const track = bar.current.parentElement.getBoundingClientRect();
    press.current = { mode: e.currentTarget.dataset.side || 'move', x: e.clientX, day: track.width / DAYS };
    moved.current = false;
    e.currentTarget.setPointerCapture(e.pointerId);
  };
  const move = (e) => {
    const p = press.current;
    if (!p) return;
    const n = Math.round((e.clientX - p.x) / p.day);
    if (Math.abs(e.clientX - p.x) > 4) moved.current = true;
    const next = clamp(p.mode === 'end' ? 0 : n, p.mode === 'start' ? 0 : n);
    if (next) setDrag((d) => (d && d.from === next.from && d.to === next.to ? d : next));
  };
  const up = () => {
    if (!press.current) return;
    press.current = null;
    if (drag && (drag.from || drag.to)) t.onDates(drag.from, drag.to);
    setDrag(null);
  };
  const cancel = () => { press.current = null; setDrag(null); };
  const key = (e) => {
    if (!e.altKey || (e.key !== 'ArrowLeft' && e.key !== 'ArrowRight') || !t.onDates) return;
    e.preventDefault();
    const n = e.key === 'ArrowLeft' ? -1 : 1;
    if (clamp(e.shiftKey ? 0 : n, n)) t.onDates(e.shiftKey ? 0 : n, n);
  };

  const pct = (n) => (n / DAYS) * 100;
  const left = Math.max(0, t.start + from);
  const right = Math.min(DAYS, t.end + to + 1);
  const width = Math.max(0, right - left);
  const label = t.outside ? null : t.barLabel;
  const handles = { onPointerMove: move, onPointerUp: up, onPointerCancel: cancel };
  return (
    <>
      <button
        ref={bar}
        type="button"
        className="tk-tlbar"
        data-dragging={drag ? '' : undefined}
        title={drag ? undefined : t.tip}
        aria-label={t.tip + (t.barLabel ? '. ' + t.barLabel : '')}
        aria-keyshortcuts="Alt+ArrowLeft Alt+ArrowRight"
        onClick={() => { if (moved.current) { moved.current = false; return; } t.onOpen(); }}
        onKeyDown={key}
        onPointerDown={down}
        {...handles}
        style={{
          position: 'absolute', top: '50%', height: 24, marginTop: -12, left: `calc(${pct(left)}% + 2px)`, width: `calc(${pct(width)}% - 3px)`, minWidth: 10,
          borderRadius: 'var(--radius-md)', border: '1px solid ' + t.border, background: t.bg, padding: '0 10px', cursor: drag ? 'grabbing' : 'pointer', touchAction: 'pan-y',
          overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap', textAlign: 'left', font: 'var(--type-label-sm)', color: 'var(--text-primary)',
        }}
      >
        {t.onDates && t.start >= 0 ? <span aria-hidden="true" className="tk-tlgrip" data-side="start" onPointerDown={down} {...handles} /> : null}
        {label}
        {t.onDates && t.end < DAYS ? <span aria-hidden="true" className="tk-tlgrip" data-side="end" onPointerDown={down} {...handles} /> : null}
      </button>
      {drag ? (
        <span role="status" style={{ position: 'absolute', zIndex: 3, bottom: 'calc(50% + 17px)', left: `${pct(left + width / 2)}%`, transform: 'translateX(-50%)', padding: '4px 8px', borderRadius: 'var(--radius-md)', background: 'var(--surface-inverse)', color: 'var(--text-inverse)', font: 'var(--type-label-sm)', whiteSpace: 'nowrap', pointerEvents: 'none' }}>
          {t.datesLabel(from, to)}
        </span>
      ) : t.outside && t.barLabel ? (
        <span aria-hidden="true" style={{ position: 'absolute', top: '50%', transform: 'translateY(-50%)', ...(t.outside === 'after' ? { left: `calc(${pct(right)}% + 6px)` } : { right: `calc(${100 - pct(left)}% + 6px)` }), font: 'var(--type-label-sm)', color: 'var(--text-secondary)', whiteSpace: 'nowrap', pointerEvents: 'none' }}>{t.barLabel}</span>
      ) : null}
    </>
  );
}
