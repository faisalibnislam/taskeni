/* Generated from Taskeni Main App.dc.html by scripts/convert-dc.mjs, and maintained by hand since. */
import { Fragment } from 'react';
import { DS } from '@/ds';

export default function Onboarding({ v }) {
  return (
    <div style={{ minHeight: "100vh", display: "flex", flexDirection: "column", alignItems: "center", gap: "28px", padding: "48px 20px 60px", background: "var(--surface-page)" }}>
        <div style={{ display: "flex", alignItems: "center", gap: "12px" }}>
          <img src="/brand/taskeni-logo.svg" alt="Taskeni" style={{ display: "block", height: "32px", width: "auto" }} />
        </div>
        <div style={{ width: "100%", maxWidth: "560px", display: "flex", flexDirection: "column", gap: "16px" }}>
          <div>
            <div style={{ display: "flex", gap: "8px" }}>
              {(v.ob?.steps || []).map((st, i0) => (
                <Fragment key={st != null && typeof st === 'object' && (st.id ?? st.key) != null ? String(st.id ?? st.key) + ':' + i0 : i0}>
                  <span style={{ flex: "1", height: "4px", borderRadius: "2px", background: st.bg }} />
                </Fragment>
              ))}
            </div>
            <div style={{ marginTop: "12px", font: "var(--type-meta)", color: "var(--text-tertiary)" }}>
              {v.ob?.stepLabel}
            </div>
          </div>
          <div style={{ width: "100%", padding: "32px", borderRadius: "8px", background: "var(--surface-default)", border: "1px solid var(--border-subtle)", boxShadow: "var(--shadow-card)" }}>
            <h1 style={{ font: "var(--type-h2)", letterSpacing: "var(--tracking-display)", margin: "0" }}>
              {v.ob?.title}
            </h1>
            <p style={{ font: "var(--type-body-sm)", color: "var(--text-secondary)", margin: "8px 0 24px", textWrap: "pretty" }}>
              {v.ob?.subtitle}
            </p>
            {v.ob?.hasError ? (
              <div role="alert" style={{ marginBottom: "16px", padding: "12px 12px", borderRadius: "5px", background: "var(--surface-danger-subtle)", color: "var(--text-danger)", font: "var(--type-body-sm)", textWrap: "pretty" }}>
                {v.ob?.error}
              </div>
            ) : null}
            <form onSubmit={v.ob?.onNext} style={{ display: "flex", flexDirection: "column", gap: "16px", margin: "0" }}>
              {v.ob?.isBoard ? (
                <div style={{ display: "grid", gap: "8px", gridTemplateColumns: "repeat(auto-fill, minmax(220px, 1fr))" }}>
                  {(v.ob?.templates || []).map((tp, i0) => (
                    <Fragment key={tp != null && typeof tp === 'object' && (tp.id ?? tp.key) != null ? String(tp.id ?? tp.key) + ':' + i0 : i0}>
                      <button type="button" onClick={tp.onSelect} aria-pressed={tp.selected} style={{ display: "flex", flexDirection: "column", gap: "4px", padding: "12px 16px", borderRadius: "6px", border: `1.5px solid ${tp.border ?? ''}`, background: tp.bg, cursor: "pointer", textAlign: "left", transition: "var(--transition-control)" }} className={"tkh1"}>
                        <span style={{ font: "var(--weight-medium) var(--text-sm)/1.3 var(--font-core)", color: "var(--text-primary)" }}>
                          {tp.name}
                        </span>
                        <span style={{ font: "var(--type-meta)", color: "var(--text-secondary)", textWrap: "pretty" }}>
                          {tp.description}
                        </span>
                      </button>
                    </Fragment>
                  ))}
                  <button type="button" onClick={() => v.ctrl?.importTrello()} style={{ display: "flex", flexDirection: "column", gap: "4px", padding: "12px 16px", borderRadius: "6px", border: "1.5px dashed var(--border-default)", background: "transparent", textAlign: "left", cursor: "pointer" }}>
                    <span style={{ font: "var(--weight-medium) var(--text-sm)/1.3 var(--font-core)", color: "var(--text-primary)" }}>
                      Import from Trello
                    </span>
                    <span style={{ font: "var(--type-meta)", color: "var(--text-secondary)", textWrap: "pretty" }}>
                      Bring a board over from its JSON export (board menu → Print, export and share → Export as JSON).
                    </span>
                  </button>
                </div>
              ) : null}
              {(v.ob?.fields || []).map((fl, i0) => (
                <Fragment key={fl != null && typeof fl === 'object' && (fl.id ?? fl.key) != null ? String(fl.id ?? fl.key) + ':' + i0 : i0}>
                  <DS.Input label={fl.label} type={fl.type} value={fl.value} placeholder={fl.placeholder} hint={fl.hint} onChange={fl.onChange} size="lg" autoFocus={i0 === 0 && !v.ob?.isBoard && window.matchMedia("(hover: hover)").matches} />
                </Fragment>
              ))}
              {v.ob?.isInvite ? (
                <div>
                  <div style={{ font: "var(--type-label)", color: "var(--text-secondary)", marginBottom: "8px" }}>
                    Email addresses
                  </div>
                  <DS.Textarea size="lg" aria-label="Email addresses" value={v.ob?.invites} rows={4} placeholder="sam@company.com, lee@company.com" onChange={v.ob?.onInvites} />
                </div>
              ) : null}
              <button type="submit" tabIndex="-1" aria-hidden="true" style={{ position: "absolute", width: "1px", height: "1px", opacity: "0", pointerEvents: "none" }} />
              <div style={{ display: "flex", alignItems: "center", gap: "8px", marginTop: "8px" }}>
                {v.ob?.canBack ? (
                  <DS.Button variant="subtle" size="md" flush="start" iconLeft="arrow-left" onClick={v.ob?.onBack}>
                    Back
                  </DS.Button>
                ) : null}
                <div style={{ flex: "1" }} />
                {v.ob?.canSkip ? (
                  <DS.Button variant="subtle" size="md" onClick={v.ob?.onSkip}>
                    Skip for now
                  </DS.Button>
                ) : null}
                <DS.Button variant="primary" size="md" onClick={v.ob?.onNext}>
                  {v.ob?.next}
                </DS.Button>
              </div>
            </form>
          </div>
        </div>
      </div>
  );
}
