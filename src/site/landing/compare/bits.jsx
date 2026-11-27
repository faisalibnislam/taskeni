/*
 * Small pieces shared by the compare pages: a table cell with a plain check or cross, and the
 * lettered tile that stands for each tool (the site carries no third-party logos).
 * Styles: ./compare.css (.cp-*).
 */
import { Icon } from '@/site/ui';

// Cells that open with a plain yes or no get the matching mark; everything else is text as written.
const YES = /^(yes|built in|every plan|included)\b/i;
const NO = /^(no|none|not)\b/i;

export function Cell({ v }) {
  if (v === true) return <span className="cp-cell cp-cell-yes"><Icon name="check" size={16} strokeWidth={2} />Yes</span>;
  if (v === false) return <span className="cp-cell cp-cell-no"><Icon name="x" size={16} strokeWidth={2} />No</span>;
  if (YES.test(v)) return <span className="cp-cell cp-cell-yes"><Icon name="check" size={16} strokeWidth={2} /><span>{v}</span></span>;
  if (NO.test(v)) return <span className="cp-cell cp-cell-no"><Icon name="x" size={16} strokeWidth={2} /><span>{v}</span></span>;
  return <span className="cp-cell">{v}</span>;
}

const TINTS = ['blue', 'peach', 'lavender', 'green', 'yellow', 'red'];

/** A tool's lettered tile; `i` picks its tint so neighbours differ. */
export function Mono({ name, i = 0, size = 36 }) {
  const tint = TINTS[i % TINTS.length];
  return (
    <span className="cp-mono" aria-hidden="true" style={{ width: size, height: size, fontSize: Math.round(size * 0.44), background: `var(--tint-${tint}-bg)`, color: `var(--tint-${tint}-fg)` }}>
      {name.charAt(0).toUpperCase()}
    </span>
  );
}

/** Taskeni's own mark at the same size. */
export function TaskeniMark({ size = 36 }) {
  return (
    // eslint-disable-next-line @next/next/no-img-element
    <img className="cp-mono cp-mono-us" src="/brand/taskeni-mark.svg" alt="" aria-hidden="true" width={size} height={size} />
  );
}
