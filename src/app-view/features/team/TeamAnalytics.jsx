/* The team analytics that used to sit on Home (moved here with the Team page): Every board at a
   glance, Team overview, Team insights, the deep dive, signals, By person and Team activity. The
   markup came from the generated Home screen and is maintained by hand. */
import { Fragment } from 'react';
import { DS } from '@/ds';
import { HomeExtras, PeopleLoad, TeamBreakdown, TeamInsights, DeepDive, TeamSignals } from '../home/HomeExtras';

export function TeamAnalytics({ v }) {
  return (
    <>
      <div style={{ marginBottom: "16px" }}>
        <HomeExtras v={v} />
      </div>
      <div style={{ padding: "var(--pad-card-roomy)", borderRadius: "var(--radius-3xl)", background: "var(--surface-default)", border: "1px solid var(--border-subtle)", boxShadow: "var(--shadow-xs)", marginBottom: "16px" }}>
        <div style={{ display: "flex", alignItems: "center", gap: "8px", flexWrap: "wrap", marginBottom: "20px" }}>
          <span style={{ flex: "1", minWidth: "0" }}>
            <span style={{ display: "block", font: "var(--type-section)", textTransform: "uppercase", letterSpacing: "var(--tracking-section)" }}>
              Team overview
            </span>
            <span style={{ display: "block", font: "var(--type-meta)", color: "var(--text-tertiary)", marginTop: "3px" }}>
              {v.ov?.subtitle}
            </span>
          </span>
          <DS.IconButton icon="arrow-right" label="Open all boards" variant="subtle" size="sm" onClick={v.ov?.onBoards} />
        </div>
        <span style={{ display: "flex", alignItems: "baseline", gap: "8px" }}>
          <span style={{ font: "var(--type-metric)", letterSpacing: "var(--tracking-display)" }}>
            {v.ov?.comp?.total}
          </span>
          <span style={{ font: "var(--type-label)", color: "var(--text-tertiary)" }}>
            {v.ov?.comp?.totalUnit} · {v.ov?.comp?.donePct} done
          </span>
        </span>
        <div style={{ marginTop: "16px" }}>
          <TeamBreakdown v={v} />
        </div>
      </div>
      <TeamInsights v={v} />
      <DeepDive v={v} />
      <TeamSignals v={v} />
      <div data-home-pair="" style={{ display: "grid", gap: "16px", gridTemplateColumns: "repeat(auto-fit, minmax(360px, 1fr))", marginBottom: "16px" }}>
        <section data-by-person="" style={{ display: "flex", flexDirection: "column", overflow: "hidden", padding: "20px 20px 0", borderRadius: "var(--radius-3xl)", background: "var(--surface-default)", border: "1px solid var(--border-subtle)", boxShadow: "var(--shadow-xs)" }}>
          <div style={{ display: "flex", alignItems: "flex-start", gap: "12px", flexWrap: "wrap", marginBottom: "16px" }}>
            <div style={{ flex: "1", minWidth: "160px" }}>
              <h2 style={{ font: "var(--type-section)", textTransform: "uppercase", letterSpacing: "var(--tracking-section)", margin: "0" }}>
                By person
              </h2>
              <p style={{ font: "var(--type-meta)", color: "var(--text-tertiary)", margin: "4px 0 0" }}>
                {v.ov?.loadNote}
              </p>
            </div>
          </div>
          <PeopleLoad v={v} />
        </section>
        {(v.home?.sections || []).map((sec, i0) => (
          <Fragment key={sec != null && typeof sec === 'object' && (sec.id ?? sec.key) != null ? String(sec.id ?? sec.key) + ':' + i0 : i0}>
            <section style={{ display: "flex", flexDirection: "column", overflow: "hidden", padding: "20px 20px 0", borderRadius: "var(--radius-3xl)", background: "var(--surface-default)", border: "1px solid var(--border-subtle)", boxShadow: "var(--shadow-xs)" }}>
              <div style={{ display: "flex", alignItems: "center", gap: "12px", marginBottom: "12px", minHeight: "30px" }}>
                <h2 style={{ font: "var(--type-section)", textTransform: "uppercase", letterSpacing: "var(--tracking-section)", margin: "0" }}>
                  {sec.title}
                </h2>
                <span style={{ font: "var(--type-label-sm)", color: "var(--text-tertiary)" }}>
                  {sec.count}
                </span>
                <div style={{ flex: "1" }} />
                {sec.hasMore ? (
                  <DS.Button variant="subtle" size="sm" iconRight="arrow-right" onClick={sec.onMore}>
                    {sec.moreLabel}
                  </DS.Button>
                ) : null}
              </div>
              {sec.empty ? (
                <div style={{ padding: "20px", borderRadius: "var(--radius-3xl)", background: "var(--surface-default)", border: "1px dashed var(--border-default)" }}>
                  <DS.EmptyState icon={sec.emptyIcon} title={sec.emptyTitle} description={sec.emptyBody} />
                </div>
              ) : null}
              <div data-cut-lines="top" style={{ display: "flex", flexDirection: "column", gap: "8px", maxHeight: "490px", overflowY: "auto", margin: "0 -20px", padding: "0 20px 32px" }} className={"tkscroll"}>
                {(sec.boards || []).map((b, i1) => (
                  <Fragment key={b != null && typeof b === 'object' && (b.id ?? b.key) != null ? String(b.id ?? b.key) + ':' + i1 : i1}>
                    <button data-ctx={b.ctx} type="button" onClick={b.onOpen} style={{ position: "relative", overflow: "hidden", display: "flex", alignItems: "center", justifyContent: "space-between", gap: "12px", flex: "0 0 auto", padding: "16px", border: "none", borderRadius: "7px", background: "var(--tk-row)", color: "var(--text-primary)", cursor: "pointer", textAlign: "left" }} className={"tkhd"}>
                      <span style={{ position: "absolute", left: "0", top: "0", bottom: "0", width: b.pct, background: b.fill ? `light-dark(${b.fill}, color-mix(in srgb, ${b.fill} 28%, var(--surface-page)))` : undefined }} />
                      <span style={{ position: "relative", minWidth: "0", display: "flex", flexDirection: "column", gap: "4px" }}>
                        <span style={{ font: "500 14px/1.2 var(--font-core)", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
                          {b.name}
                        </span>
                        <span style={{ font: "400 10.5px/1.2 var(--font-core)", textTransform: "uppercase", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
                          {b.meta}
                        </span>
                      </span>
                      <span style={{ position: "relative", flex: "0 0 auto", font: "300 30px/1 var(--font-core)", letterSpacing: "-.04em" }}>
                        {b.pct}
                      </span>
                    </button>
                  </Fragment>
                ))}
                {(sec.tasks || []).map((t, i1) => (
                  <Fragment key={t != null && typeof t === 'object' && (t.id ?? t.key) != null ? String(t.id ?? t.key) + ':' + i1 : i1}>
                    <DS.TaskListRow title={t.title} done={t.done} priority={t.priority} due={t.due} dueStatus={t.dueStatus} assignee={t.assignee} onToggle={t.onToggle} onClick={t.onOpen} {...v.rowProps} />
                  </Fragment>
                ))}
                {(sec.activity || []).map((a, i1) => (
                  <Fragment key={a != null && typeof a === 'object' && (a.id ?? a.key) != null ? String(a.id ?? a.key) + ':' + i1 : i1}>
                    <div data-ctx={a.ctx} style={{ display: "flex", gap: "12px", alignItems: "stretch", flex: "0 0 auto" }}>
                      <span style={{ flex: "0 0 28px", display: "flex", flexDirection: "column", alignItems: "center", gap: "4px" }}>
                        <span style={{ flex: "0 0 28px", width: "28px", borderRadius: "7px", background: a.iconBg, display: "inline-flex", alignItems: "center", justifyContent: "center" }}>
                          <DS.Icon name={a.icon} size={14} color="#1B1A14" />
                        </span>
                        <span style={{ flex: "1", width: "2px", minHeight: "8px", background: "var(--surface-muted)", borderRadius: "1px" }} />
                      </span>
                      <span style={{ flex: "1", minWidth: "0", display: "flex", flexDirection: "column", gap: "4px", padding: "3px 0 12px" }}>
                        <span style={{ font: "400 13px/1.4 var(--font-core)", color: "var(--text-secondary)", textWrap: "pretty" }}>
                          <strong style={{ fontWeight: "500", color: "var(--text-primary)" }}>
                            {a.first}
                          </strong>
                          {" "}{a.text}{" "}
                          <button className="tk-textlink" type="button" onClick={a.onOpen} style={{ border: "none", background: "none", padding: "0", color: "var(--text-primary)", font: "500 13px/1.4 var(--font-core)", cursor: "pointer", textAlign: "left" }}>
                            {a.target}
                          </button>
                        </span>
                        <span style={{ font: "400 10.5px/1.2 var(--font-core)", textTransform: "uppercase", color: "var(--text-tertiary)" }}>
                          {a.board} · {a.when}
                        </span>
                      </span>
                    </div>
                  </Fragment>
                ))}
              </div>
            </section>
          </Fragment>
        ))}
      </div>
    </>
  );
}
