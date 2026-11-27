'use client';

/*
 * The feature table on a comparison page, Taskeni beside the other tool, with a switch to hide the
 * rows where both say the same. On phones each row becomes a small card with the two answers side
 * by side, so nothing scrolls sideways. Styles: ./compare.css (.cp-table*).
 */
import { useState } from 'react';
import { Cell, Mono, TaskeniMark } from './bits';
import { sameCell } from './match';

export function CompareTable({ name, rows, pricing, tint = 0 }) {
  const [only, setOnly] = useState(false);
  const all = [...rows, { feature: 'Price', taskeni: pricing.taskeni, them: pricing.them }];
  const shown = only ? all.filter((r) => !sameCell(r.taskeni, r.them)) : all;
  const hidden = all.length - shown.length;
  return (
    <>
      <div className="cp-table-tools">
        <div className="cp-seg" role="group" aria-label="Rows to show">
          <button type="button" aria-pressed={!only} onClick={() => setOnly(false)}>All rows</button>
          <button type="button" aria-pressed={only} onClick={() => setOnly(true)}>Only differences</button>
        </div>
        <p className="cp-meta" aria-live="polite">{only && hidden ? `${hidden} ${hidden === 1 ? 'row is' : 'rows are'} the same on both and hidden.` : `${all.length} rows`}</p>
      </div>
      <div className="cp-table-wrap">
        <table className="cp-table">
          <thead>
            <tr>
              <th scope="col"><span className="sr-only">Feature</span></th>
              <th scope="col"><span className="cp-th"><TaskeniMark size={24} />Taskeni</span></th>
              <th scope="col"><span className="cp-th"><Mono name={name} i={tint} size={24} />{name}</span></th>
            </tr>
          </thead>
          <tbody>
            {shown.map((r) => (
              <tr key={r.feature}>
                <th scope="row">{r.feature}{r.note ? <span className="cp-note">{r.note}</span> : null}</th>
                <td data-label="Taskeni"><Cell v={r.taskeni} /></td>
                <td data-label={name}><Cell v={r.them} /></td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    </>
  );
}
