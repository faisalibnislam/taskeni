'use client';

/* The five views of one board, switched by the visitor (no autoplay). Styles: ./compare.css. */
import { useState } from 'react';
import { Shot } from './Shots';

const VIEWS = [
  ['board', 'Board', 'Board view: cards move between lists'],
  ['list', 'List', 'List view: every task in rows, grouped by list'],
  ['table', 'Table', 'Table view: estimates on every task, totalled'],
  ['calendar', 'Calendar', 'Calendar view: due dates across the month'],
  ['timeline', 'Timeline', 'Timeline view: work laid out over the weeks'],
];

export function ViewsShowcase() {
  const [v, setV] = useState(0);
  const [id, , caption] = VIEWS[v];
  return (
    <div className="cp-views">
      <div className="cp-seg" role="group" aria-label="Board view">
        {VIEWS.map(([key, label], k) => <button key={key} type="button" aria-pressed={k === v} onClick={() => setV(k)}>{label}</button>)}
      </div>
      <div className="cp-views-stage">
        <div className="cp-diff-shot" key={id}><Shot id={id} label={`Taskeni ${caption}`} /></div>
      </div>
      <p className="cp-diff-cap" aria-live="polite">{caption}</p>
    </div>
  );
}
