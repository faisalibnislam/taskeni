/* Generated from Taskeni Main App.dc.html by scripts/convert-dc.mjs. Edit the generator or regenerate rather than hand-editing structure. */
/* eslint-disable */
import { Fragment } from 'react';
import { DS } from '@/ds';

export default function Booting({ v }) {
  return (
    <div style={{ minHeight: "100vh", background: "var(--surface-page)", padding: "20px 24px" }}>
        <DS.SkeletonKeyframes />
        <div style={{ display: "flex", alignItems: "center", gap: "12px", marginBottom: "26px" }}>
          <img src="/brand/taskeni-mark.svg" alt="Taskeni" style={{ display: "block", width: "28px", height: "28px" }} />
          <DS.Skeleton width="160px" height="14px" />
          <div style={{ flex: "1" }} />
          <DS.Skeleton width="220px" height="32px" radius="var(--radius-lg)" />
        </div>
        <DS.Skeleton width="320px" height="34px" />
        <div style={{ display: "flex", gap: "12px", marginTop: "26px", overflow: "hidden" }}>
          {(v.skeletonColumns || []).map((s, i0) => (
            <Fragment key={s != null && typeof s === 'object' && (s.id ?? s.key) != null ? String(s.id ?? s.key) + ':' + i0 : i0}>
              <div style={{ width: "var(--board-column-width)", flex: "0 0 auto", padding: "10px", borderRadius: "var(--radius-2xl)", background: "var(--surface-sunken)" }}>
                <DS.Skeleton width="110px" height="12px" />
                <div style={{ display: "flex", flexDirection: "column", gap: "10px", marginTop: "14px" }}>
                  <DS.SkeletonCard />
                  <DS.SkeletonCard />
                </div>
              </div>
            </Fragment>
          ))}
        </div>
        <span style={{ display: "block", marginTop: "26px", font: "var(--type-body-sm)", color: "var(--text-tertiary)" }}>
          Loading your workspace…
        </span>
      </div>
  );
}
