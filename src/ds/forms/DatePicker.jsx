import React from 'react';
import { Icon } from '../icon/Icon.jsx';
import { IconButton } from '../buttons/IconButton.jsx';
import { Button } from '../buttons/Button.jsx';
import { Popover } from '../overlays/Popover.jsx';
import { fieldShellStyle } from './Input.jsx';

const MONTHS = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
const DOW = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

const pad = (n) => String(n).padStart(2, '0');
const isoOf = (y, m, d) => { const x = new Date(y, m, d); return x.getFullYear() + '-' + pad(x.getMonth() + 1) + '-' + pad(x.getDate()); };
const parse = (iso) => { const [y, m, d] = iso.split('-').map(Number); return new Date(y, m - 1, d); };
const addDays = (iso, n) => { const d = parse(iso); d.setDate(d.getDate() + n); return isoOf(d.getFullYear(), d.getMonth(), d.getDate()); };
const short = (iso) => { const d = parse(iso); return MONTHS[d.getMonth()].slice(0, 3) + ' ' + d.getDate(); };

/** The first day of the week the person chose (<html data-week-start>, set by the app): 1 Monday, 0 Sunday. */
const weekStart = () => (typeof document !== 'undefined' && document.documentElement.dataset.weekStart === '0' ? 0 : 1);

/** Six rows of days, with the neighbouring months' days at the edges. */
function gridFor(y, m, start) {
  const startCol = (new Date(y, m, 1).getDay() - start + 7) % 7;
  return Array.from({ length: 42 }, (_, i) => {
    const d = new Date(y, m, 1 - startCol + i);
    return { iso: isoOf(d.getFullYear(), d.getMonth(), d.getDate()), d: d.getDate(), outside: d.getMonth() !== m, weekend: d.getDay() === 0 || d.getDay() === 6 };
  });
}

function slots(step, from, to) {
  const out = [];
  for (let m = from * 60; m <= to * 60; m += step) {
    const h = Math.floor(m / 60), mm = m % 60;
    out.push((h % 12 === 0 ? 12 : h % 12) + ':' + pad(mm) + ' ' + (h < 12 ? 'AM' : 'PM'));
  }
  return out;
}

/** The month's days in rows of seven, so a screen reader hears weeks (a grid needs its rows). */
const weeksOf = (cells) => Array.from({ length: Math.ceil(cells.length / 7) }, (_, i) => cells.slice(i * 7, i * 7 + 7));

/**
 * Pick a date (and optionally a time) inside a Popover. One panel: quick picks, the month (one
 * header, arrows on the right), and — when `onTime` is given — a time column beside it. The footer
 * says what's chosen and clears it. Dates are ISO strings (YYYY-MM-DD); times are labels ("9:00 AM").
 * Days from the neighbouring months are shown and can be picked too.
 */
export function DatePicker({ value = null, today, shortcuts = true, onSelect, onClear, time, onTime, timeStep = 30, emptyLabel = 'No date', style = {} }) {
  const now = today || isoOf(new Date().getFullYear(), new Date().getMonth(), new Date().getDate());
  const base = parse(value || now);
  const [view, setView] = React.useState({ y: base.getFullYear(), m: base.getMonth() });
  const step = (n) => setView((v) => { const d = new Date(v.y, v.m + n, 1); return { y: d.getFullYear(), m: d.getMonth() }; });
  const pick = (iso) => { const d = parse(iso); setView({ y: d.getFullYear(), m: d.getMonth() }); if (onSelect) onSelect(iso); };
  const start = weekStart();
  const cells = gridFor(view.y, view.m, start);
  const dow = parse(now).getDay();
  const quick = [
    { label: 'Today', iso: now },
    { label: 'Tomorrow', iso: addDays(now, 1) },
    { label: 'Next week', iso: addDays(now, ((8 - dow) % 7) || 7) }, // next Monday
  ];
  const withTime = !!onTime;
  const times = withTime ? slots(timeStep, 7, 21) : [];
  const list = React.useRef(null);
  // Open the time column at the chosen time (or 9:00 AM).
  React.useEffect(() => {
    if (!list.current) return;
    const el = list.current.querySelector('[data-on="1"]') || list.current.querySelector('[data-t="9:00 AM"]');
    if (el) list.current.scrollTop = el.offsetTop - 8;
  }, []); // eslint-disable-line react-hooks/exhaustive-deps

  const chip = { flex: 1, minWidth: 0, display: 'flex', flexDirection: 'column', alignItems: 'flex-start', gap: 2, padding: '8px 8px', border: '1px solid var(--border-subtle)', borderRadius: 'var(--radius-md)', background: 'var(--surface-default)', cursor: 'pointer', textAlign: 'left', transition: 'var(--transition-control)' };
  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 12, ...style }}>
      <div style={{ display: 'flex', alignItems: 'stretch', gap: 12 }}>
        <div style={{ flex: '1 1 auto', minWidth: 252, display: 'flex', flexDirection: 'column', gap: 12 }}>
          {shortcuts ? (
            <div style={{ display: 'flex', gap: 8 }}>
              {quick.map((q) => {
                const on = value === q.iso;
                return (
                  <button key={q.label} type="button" onClick={() => pick(q.iso)} className="tkhb" aria-pressed={on}
                    style={{ ...chip, borderColor: on ? 'var(--text-primary)' : 'var(--border-subtle)' }}>
                    <span style={{ font: 'var(--weight-medium) var(--text-xs)/1.2 var(--font-core)', color: 'var(--text-primary)', whiteSpace: 'nowrap' }}>{q.label}</span>
                    <span style={{ font: 'var(--type-meta)', color: 'var(--text-tertiary)', whiteSpace: 'nowrap' }}>{DOW[parse(q.iso).getDay()]} {short(q.iso)}</span>
                  </button>
                );
              })}
            </div>
          ) : null}
          <div style={{ display: 'flex', alignItems: 'center', gap: 2, padding: '0 2px' }}>
            <span style={{ flex: 1, font: 'var(--weight-medium) var(--text-sm)/1 var(--font-core)', color: 'var(--text-primary)' }}>{MONTHS[view.m]} {view.y}</span>
            <IconButton icon="chevron-left" label="Previous month" size="sm" variant="subtle" onClick={() => step(-1)} />
            <IconButton icon="chevron-right" label="Next month" size="sm" variant="subtle" onClick={() => step(1)} />
          </div>
          <div role="grid" aria-label={MONTHS[view.m] + ' ' + view.y} style={{ display: 'grid', gridTemplateColumns: 'repeat(7, 1fr)', rowGap: 2 }}>
            {Array.from({ length: 7 }, (_, i) => DOW[(i + start) % 7][0]).map((w, i) => (
              <span key={i} aria-hidden="true" style={{ textAlign: 'center', padding: '0 0 8px', font: 'var(--type-label-sm)', color: 'var(--text-tertiary)' }}>{w}</span>
            ))}
            {weeksOf(cells).map((week) => (
            <div key={week[0].iso} role="row" style={{ display: 'contents' }}>
            {week.map((c) => {
              const on = value === c.iso;
              const isToday = now === c.iso;
              return (
                <button key={c.iso} type="button" role="gridcell" aria-selected={on} aria-label={DOW[parse(c.iso).getDay()] + ', ' + short(c.iso) + ', ' + parse(c.iso).getFullYear() + (isToday ? ', today' : '')} onClick={() => pick(c.iso)}
                  className={on ? undefined : 'tkhb'}
                  style={{
                    height: 34, border: 'none', borderRadius: 'var(--radius-md)', cursor: 'pointer',
                    background: on ? 'var(--text-primary)' : 'transparent',
                    color: on ? 'var(--surface-default)' : c.outside ? 'var(--text-tertiary)' : 'var(--text-primary)',
                    font: (on || isToday ? 'var(--weight-semibold, 600)' : 'var(--weight-regular)') + ' var(--text-sm)/1 var(--font-core)',
                    boxShadow: isToday && !on ? 'inset 0 0 0 1.5px var(--text-primary)' : 'none',
                  }}><span style={{ fontVariantNumeric: 'tabular-nums' }}>{c.d}</span></button>
              );
            })}
            </div>
            ))}
          </div>
        </div>
        {withTime ? (
          <div style={{ flex: '0 0 124px', display: 'flex', flexDirection: 'column', borderLeft: '1px solid var(--border-subtle)', paddingLeft: 12, minHeight: 0 }}>
            <span style={{ display: 'flex', alignItems: 'center', gap: 8, padding: '2px 4px 8px', font: 'var(--type-label-sm)', color: 'var(--text-tertiary)' }}>
              <Icon name="clock" size={13} color="currentColor" /> Time
            </span>
            <div ref={list} className="tkscroll" style={{ position: 'relative', flex: '1 1 0', minHeight: 0, maxHeight: shortcuts ? 300 : 252, overflowY: 'auto', display: 'flex', flexDirection: 'column', gap: 1 }}>
              <button type="button" onClick={() => onTime(null)} className={!time ? undefined : 'tkhb'} data-on={!time ? '1' : undefined}
                style={{ flex: '0 0 auto', padding: '8px 8px', border: 'none', borderRadius: 'var(--radius-md)', textAlign: 'left', cursor: 'pointer', background: !time ? 'var(--surface-muted)' : 'transparent', color: 'var(--text-secondary)', font: 'var(--type-body-sm)' }}>No time</button>
              {times.map((t) => {
                const on = t === time;
                return (
                  <button key={t} type="button" data-t={t} data-on={on ? '1' : undefined} onClick={() => onTime(t)} className={on ? undefined : 'tkhb'}
                    style={{ flex: '0 0 auto', padding: '8px 8px', border: 'none', borderRadius: 'var(--radius-md)', textAlign: 'left', cursor: 'pointer', background: on ? 'var(--text-primary)' : 'transparent', color: on ? 'var(--surface-default)' : 'var(--text-primary)', font: (on ? 'var(--weight-medium)' : 'var(--weight-regular)') + ' var(--text-sm)/1.2 var(--font-core)', fontVariantNumeric: 'tabular-nums', whiteSpace: 'nowrap' }}>{t}</button>
                );
              })}
            </div>
          </div>
        ) : null}
      </div>
      <div style={{ display: 'flex', alignItems: 'center', gap: 8, paddingTop: 12, borderTop: '1px solid var(--border-subtle)' }}>
        <Icon name="calendar" size={14} color="var(--text-tertiary)" />
        <span style={{ flex: 1, minWidth: 0, font: 'var(--type-body-sm)', color: value ? 'var(--text-primary)' : 'var(--text-tertiary)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>
          {value ? DOW[parse(value).getDay()] + ', ' + short(value) + ', ' + parse(value).getFullYear() + (withTime && time ? ' · ' + time : '') : emptyLabel}
        </span>
        {onClear ? <Button variant="subtle" size="sm" flush="end" disabled={!value} onClick={onClear}>Clear</Button> : null}
      </div>
    </div>
  );
}

/** A form field that opens the date picker: "Fri, Dec 25, 2026" instead of typing YYYY-MM-DD. */
export function DateField({ label, value, today, placeholder = 'Pick a date', onChange, onClear, ariaLabel, style = {} }) {
  const [open, setOpen] = React.useState(false);
  const [hover, setHover] = React.useState(false);
  const ok = /^\d{4}-\d{2}-\d{2}$/.test(value || '');
  return (
    <div style={{ width: '100%', ...style }}>
      {label ? <span style={{ display: 'block', marginBottom: 8, font: 'var(--type-label)', color: 'var(--text-secondary)' }}>{label}</span> : null}
      <Popover width={300} open={open} onOpenChange={setOpen} style={{ width: '100%' }} block trigger={(
        <button type="button" aria-label={(ariaLabel || label || 'Date') + ': ' + (ok ? short(value) + ', ' + parse(value).getFullYear() : placeholder)}
          onMouseEnter={() => setHover(true)} onMouseLeave={() => setHover(false)}
          style={{ ...fieldShellStyle({ focused: open, hover }), font: 'var(--type-body-sm)', color: ok ? 'var(--text-primary)' : 'var(--text-placeholder)', cursor: 'pointer', textAlign: 'left', whiteSpace: 'nowrap' }}>
          <Icon name="calendar" size={15} color="var(--text-tertiary)" />
          <span style={{ flex: 1, minWidth: 0, overflow: 'hidden', textOverflow: 'ellipsis' }}>{ok ? DOW[parse(value).getDay()] + ', ' + short(value) + ', ' + parse(value).getFullYear() : placeholder}</span>
        </button>
      )}>
        <DatePicker value={ok ? value : null} today={today} shortcuts={false} onSelect={(iso) => { setOpen(false); if (onChange) onChange(iso); }} onClear={onClear ? () => { setOpen(false); onClear(); } : undefined} />
      </Popover>
    </div>
  );
}
