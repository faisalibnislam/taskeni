/*
 * Home's first card: how much of the work assigned to you is done, as a dial, and what needs
 * attention under it.
 *
 * The dial is drawn from one circle, so everything on it lines up by construction: the arc covers
 * 240° of a circle centred on (120, 116), its two ends sit at the same height, the number is centred
 * on the circle's own centre, and the two counts sit in the opening under it.
 */
import { DS } from '@/ds';
import { CatchUpButton } from './HomeExtras';

const C = { x: 120, y: 116, r: 100, w: 18 };
const SWEEP = 240;
const at = (deg) => {
  const a = (deg * Math.PI) / 180;
  return [C.x + C.r * Math.cos(a), C.y - C.r * Math.sin(a)];
};
const [x0, y0] = at(90 + SWEEP / 2);
const [x1, y1] = at(90 - SWEEP / 2);
const ARC = `M ${x0.toFixed(2)} ${y0.toFixed(2)} A ${C.r} ${C.r} 0 1 1 ${x1.toFixed(2)} ${y1.toFixed(2)}`;
// Down to the round ends of the arc.
const H = Math.ceil(y1 + C.w / 2);

function Dial({ pct, done, total }) {
  const p = Math.max(0, Math.min(1, pct));
  return (
    <span style={{ position: 'relative', display: 'block', width: '100%', maxWidth: 256 }}>
      <svg viewBox={`0 0 240 ${H}`} aria-hidden="true" style={{ display: 'block', width: '100%', height: 'auto' }}>
        <path d={ARC} fill="none" strokeWidth={C.w} strokeLinecap="round" style={{ stroke: 'color-mix(in srgb, var(--text-primary) 14%, transparent)' }} />
        {p > 0 ? <path className="tk-dial-value" d={ARC} fill="none" strokeWidth={C.w} strokeLinecap="round" pathLength="100" strokeDasharray={`${p * 100} 200`} style={{ stroke: 'var(--text-primary)' }} /> : null}
        {/* The knob rides at the end of the value, turned about the circle's centre. */}
        <g className="tk-dial-knob" opacity={total ? 1 : 0} style={{ transformOrigin: `${C.x}px ${C.y}px`, transform: `rotate(${p * SWEEP - SWEEP / 2}deg)` }}>
          <circle cx={C.x} cy={C.y - C.r} r="5" style={{ fill: p > 0 ? 'var(--surface-default)' : 'var(--text-primary)' }} />
        </g>
      </svg>
      <span style={{ position: 'absolute', left: 0, right: 0, top: `${(C.y / H) * 100}%`, transform: 'translateY(-50%)', display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 6 }}>
        {/* The % hangs to the right of a centred figure, at half size, so the digits hold the middle. */}
        <span style={{ position: 'relative', font: '300 60px/.8 var(--font-core)', letterSpacing: '-.05em', fontVariantNumeric: 'tabular-nums' }}>
          {Math.round(p * 100)}
          <span style={{ position: 'absolute', left: '100%', top: 1, marginLeft: 4, font: '400 20px/1 var(--font-core)', letterSpacing: 0, color: 'var(--tk-hero-soft-ink)' }}>%</span>
        </span>
        <span style={{ marginTop: 4, font: '400 13px/1.2 var(--font-core)', color: 'var(--tk-hero-soft-ink)', fontVariantNumeric: 'tabular-nums' }}>{total ? `${done} of ${total} done` : 'No tasks yet'}</span>
      </span>
    </span>
  );
}

const Key = ({ fill, children }) => (
  <span style={{ display: 'inline-flex', alignItems: 'center', gap: 6, whiteSpace: 'nowrap', fontVariantNumeric: 'tabular-nums' }}>
    <span aria-hidden="true" style={{ width: 8, height: 8, borderRadius: '50%', background: fill }} />{children}
  </span>
);

export function AtAGlance({ v }) {
  const g = (v.charts && v.charts.gauge) || {};
  const open = g.openMine || 0;
  const done = g.value || 0;
  return (
    <div style={{ flex: '1 1 270px', minWidth: 0, minHeight: 460, boxSizing: 'border-box', display: 'flex', flexDirection: 'column', padding: '16px 20px 20px', borderRadius: 'var(--radius-3xl)', background: 'var(--tk-hero)', border: '1px solid transparent' }}>
      <div style={{ display: 'flex', alignItems: 'center', gap: 8, minHeight: 30 }}>
        <span style={{ flex: 1, minWidth: 0, font: 'var(--type-section)', textTransform: 'uppercase', letterSpacing: 'var(--tracking-section)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>At a glance</span>
        <CatchUpButton v={v} />
      </div>
      <button type="button" onClick={g.onOpen} className="tk-glance" title="Open My tasks"
        style={{ flex: '1 1 auto', display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', gap: 14, margin: '8px 0 12px', padding: '8px', border: 'none', borderRadius: 'var(--radius-xl)', background: 'transparent', color: 'var(--text-primary)', cursor: 'pointer' }}>
        <Dial pct={done + open ? done / (done + open) : 0} done={done} total={done + open} />
        <span style={{ display: 'flex', justifyContent: 'center', gap: 20, font: '400 13px/1 var(--font-core)' }}>
          <Key fill="var(--text-primary)">{done} done</Key>
          <Key fill="color-mix(in srgb, var(--text-primary) 30%, transparent)">{open} open</Key>
        </span>
      </button>
      <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
        {((v.home && v.home.stats) || []).map((st) => (
          <button key={st.label} type="button" onClick={st.onOpen} title={st.hint} className="tkh4"
            style={{ minWidth: 0, height: 40, display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 12, padding: '0 12px', border: 'none', borderRadius: 'var(--radius-xl)', background: 'color-mix(in srgb, var(--surface-default) 40%, transparent)', color: 'var(--text-primary)', textAlign: 'left', cursor: 'pointer' }}>
            <span style={{ minWidth: 0, display: 'flex', alignItems: 'center', gap: 8, font: 'var(--type-chip)', textTransform: 'uppercase', whiteSpace: 'nowrap', overflow: 'hidden' }}>
              <DS.Icon name={st.icon} size={14} color="currentColor" />{st.label}
            </span>
            <span style={{ flex: '0 0 auto', whiteSpace: 'nowrap', font: '400 15px/1 var(--font-core)', fontVariantNumeric: 'tabular-nums' }}>{st.value} {st.unit}</span>
          </button>
        ))}
      </div>
    </div>
  );
}
