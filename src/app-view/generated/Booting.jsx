/* Generated from Taskeni Main App.dc.html by scripts/convert-dc.mjs, and maintained by hand since.
   The loading screen is the app's own outline, so nothing jumps when the real page arrives: the
   sage sidebar, the white top bar with a small "Loading your workspace" status, and either a board's
   columns (when opening a board) or Home's cards. The shimmer stops for reduced motion. */
import { DS } from '@/ds';

const S = DS.Skeleton;
const card = { borderRadius: 'var(--radius-3xl)', background: 'var(--surface-default)', border: '1px solid var(--border-subtle)', boxShadow: 'var(--shadow-xs)' };

function SidebarOutline() {
  const row = (w, i) => (
    <span key={i} style={{ display: 'flex', alignItems: 'center', gap: 12, height: 34, padding: '0 12px' }}>
      <S variant="circle" width={16} />
      <S width={w} height={10} radius="var(--radius-xs)" />
    </span>
  );
  return (
    <aside className="tk-sidebar tk-boot-side" aria-hidden="true" style={{ width: 'var(--sidebar-width)', flex: '0 0 auto', alignSelf: 'flex-start', display: 'flex', flexDirection: 'column', gap: 8, padding: '20px 12px 16px', borderRadius: 'var(--radius-3xl)', background: 'var(--surface-default)', boxShadow: 'var(--shadow-card)' }}>
      <span style={{ display: 'flex', alignItems: 'center', gap: 12, padding: '0 8px 12px' }}>
        <img src="/brand/taskeni-mark.svg" alt="" style={{ display: 'block', width: 26, height: 26 }} />
        <span style={{ font: 'var(--weight-medium) var(--text-md)/1 var(--font-core)', color: 'var(--text-primary)' }}>Taskeni</span>
      </span>
      <S height={36} radius="var(--radius-lg)" style={{ margin: '0 0 12px' }} />
      <S width={84} height={8} radius="var(--radius-xs)" style={{ margin: '4px 12px 8px' }} />
      {[70, 84, 96, 92, 60].map(row)}
      <span style={{ height: 1, margin: '12px -12px', background: 'var(--border-subtle)' }} />
      <S width={52} height={8} radius="var(--radius-xs)" style={{ margin: '4px 12px 8px' }} />
      {[118, 104, 92, 128].map(row)}
    </aside>
  );
}

function TopBarOutline() {
  return (
    <div style={{ ...card, display: 'flex', alignItems: 'center', gap: 12, minHeight: 52, padding: '8px 12px' }}>
      <span className="tk-boot-wide" style={{ flex: '0 1 300px', minWidth: 0 }}><S height={36} radius="var(--radius-lg)" /></span>
      <span role="status" aria-live="polite" style={{ display: 'inline-flex', alignItems: 'center', gap: 8, margin: '0 auto', padding: '0 12px', height: 30, borderRadius: 'var(--radius-pill)', background: 'var(--tk-row)', font: 'var(--type-label-sm)', color: 'var(--text-secondary)', whiteSpace: 'nowrap' }}>
        <DS.Spinner size={14} color="var(--text-tertiary)" />
        Loading your workspace…
      </span>
      <span className="tk-boot-wide" style={{ flex: '0 0 120px' }}><S height={36} radius="var(--radius-lg)" /></span>
      <S width={36} height={36} radius="var(--radius-lg)" style={{ flex: '0 0 auto' }} />
    </div>
  );
}

function HomeOutline() {
  return (
    <>
      <div style={{ display: 'flex', flexWrap: 'wrap', gap: 16 }}>
        <div className="tk-boot-hero" style={{ flex: '1 1 270px', minHeight: 340, display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 16, padding: 16, borderRadius: 8, background: 'var(--tk-hero)' }}>
          <S width={110} height={10} radius="var(--radius-xs)" style={{ alignSelf: 'flex-start' }} />
          <S variant="circle" width={150} style={{ marginTop: 8 }} />
          <S height={34} radius="var(--radius-md)" style={{ marginTop: 'auto' }} />
          <S height={34} radius="var(--radius-md)" />
        </div>
        <div style={{ ...card, flex: '2 1 340px', minHeight: 340, display: 'flex', flexDirection: 'column', gap: 16, padding: 20 }}>
          <S width={110} height={10} radius="var(--radius-xs)" />
          <S width={260} height={30} radius="var(--radius-md)" />
          <S height={170} radius="var(--radius-2xl)" />
          <S height={30} radius="var(--radius-md)" />
        </div>
      </div>
      <div style={{ ...card, display: 'flex', flexDirection: 'column', gap: 16, padding: 20 }}>
        <S width={180} height={10} radius="var(--radius-xs)" />
        <div style={{ display: 'grid', gap: 8, gridTemplateColumns: 'repeat(auto-fit, minmax(120px, 1fr))' }}>
          {[0, 1, 2, 3].map((i) => <S key={i} height={68} radius="var(--radius-2xl)" />)}
        </div>
        <S height={92} radius="var(--radius-xl)" />
      </div>
    </>
  );
}

function BoardOutline() {
  return (
    <>
      <S width={280} height={32} radius="var(--radius-md)" />
      <div style={{ display: 'flex', gap: 'var(--gap-board-column)', overflow: 'hidden' }}>
        {[3, 2, 2, 1].map((n, i) => (
          <div key={i} style={{ width: 'var(--board-column-width)', flex: '0 0 auto', display: 'flex', flexDirection: 'column', gap: 12, padding: 12, borderRadius: 'var(--radius-2xl)', background: 'var(--tk-column)' }}>
            <S width={110} height={12} radius="var(--radius-xs)" style={{ margin: '4px 8px' }} />
            {Array.from({ length: n }, (_, k) => <DS.SkeletonCard key={k} />)}
          </div>
        ))}
      </div>
    </>
  );
}

export default function Booting() {
  const onBoard = typeof window !== 'undefined' && /^\/b\//.test(window.location.pathname);
  return (
    <div style={{ minHeight: '100vh', display: 'flex', gap: 12, padding: 12, background: 'var(--tk-page-bg, var(--surface-page))' }}>
      <DS.SkeletonKeyframes />
      <style>{'.tk-boot-side,.tk-boot-hero{--sage-150:color-mix(in srgb,var(--text-primary) 11%,transparent);--sage-100:color-mix(in srgb,var(--text-primary) 5%,transparent)} @media (max-width: 767px){.tk-boot-side,.tk-boot-wide{display:none!important}} @media (prefers-reduced-motion: reduce){[style*="taskeni-shimmer"]{animation:none!important}}'}</style>
      <SidebarOutline />
      <main style={{ flex: 1, minWidth: 0, display: 'flex', flexDirection: 'column', gap: 16, padding: '0 var(--pad-page-x, 12px)' }}>
        <TopBarOutline />
        {onBoard ? <BoardOutline /> : <HomeOutline />}
      </main>
    </div>
  );
}
