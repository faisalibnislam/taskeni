'use client';

/*
 * The grid of comparisons: each tool's tile, name and the one-line difference
 * (src/site/content/compare/taglines.ts). With `quick`, a switch above the grid shows one row from
 * every tool's own dated table (free plan, time tracking or AI) on each card at once.
 * Styles: ./compare.css (.cp-pick*).
 */
import { useState } from 'react';
import { Icon } from '@/site/ui';
import { Cell, Mono } from './bits';
import { QUICK } from './match';

export function Picker({ items, quick = false, small = false }) {
  const [topic, setTopic] = useState(QUICK[0].id);
  const label = QUICK.find((q) => q.id === topic).label;
  return (
    <>
      {quick ? (
        <div className="cp-pick-tools">
          <span className="cp-meta" id="cp-pick-l">Side by side on</span>
          <div className="cp-seg" role="group" aria-labelledby="cp-pick-l">
            {QUICK.map((q) => <button key={q.id} type="button" aria-pressed={q.id === topic} onClick={() => setTopic(q.id)}>{q.label}</button>)}
          </div>
        </div>
      ) : null}
      <ul className="cp-pick" data-small={small ? '' : undefined}>
        {items.map((c) => {
          const row = quick ? c.quick[topic] : null;
          return (
            <li key={c.slug}>
              <a className="cp-pick-card" href={`/compare/${c.slug}`}>
                <span className="cp-pick-top">
                  <Mono name={c.name} i={c.i} size={small ? 32 : 40} />
                  <span className="cp-pick-name"><span className="cp-pick-vs">Taskeni vs</span>{c.name}</span>
                </span>
                {!small ? <span className="cp-pick-line">{c.tagline}</span> : null}
                {quick ? (
                  row ? (
                    <span className="cp-pick-quick"><span className="sr-only">{label}: </span>
                      <span className="cp-pick-k">Taskeni</span><Cell v={row.taskeni} />
                      <span className="cp-pick-k">{c.name}</span><Cell v={row.them} />
                    </span>
                  ) : (
                    <span className="cp-pick-quick cp-pick-none">{label}: see the full comparison.</span>
                  )
                ) : null}
                <span className="cp-pick-go">{small ? 'Compare' : `Full comparison, checked ${c.asOf}`}<Icon name="arrow-right" size={14} /></span>
              </a>
            </li>
          );
        })}
      </ul>
    </>
  );
}
