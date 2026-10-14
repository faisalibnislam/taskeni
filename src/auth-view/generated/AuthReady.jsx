/* Generated from Taskeni Auth.dc.html by scripts/convert-dc.mjs, and maintained by hand since. */
import { Fragment } from 'react';
import { DS } from '@/ds';

export default function AuthReady({ v }) {
  return (
    <div style={{ minHeight: "100vh", display: "flex", flexDirection: "column", alignItems: "center", justifyContent: "center", gap: "24px", padding: "40px 20px", background: "var(--surface-page)" }}>
        <div style={{ display: "flex", alignItems: "center", gap: "10px" }}>
          <img src="/brand/taskeni-logo.svg" alt="Taskeni" style={{ display: "block", height: "32px", width: "auto" }} />
        </div>
        <div style={{ width: "100%", maxWidth: "420px" }}>
          <div style={{ width: "100%", padding: "32px", borderRadius: "14px", background: "var(--surface-default)", border: "1px solid var(--border-subtle)", boxShadow: "var(--shadow-card)" }}>
            <h1 style={{ font: "var(--type-h2)", letterSpacing: "var(--tracking-display)", margin: "0" }}>
              {v.auth?.title}
            </h1>
            <p style={{ font: "var(--type-body-sm)", color: "var(--text-secondary)", margin: "8px 0 22px", textWrap: "pretty" }}>
              {v.auth?.subtitle}
            </p>
            {v.auth?.hasError ? (
              <div role="alert" style={{ marginBottom: "16px", padding: "10px 12px", borderRadius: "8px", background: "var(--surface-danger-subtle)", color: "var(--text-danger)", font: "var(--type-body-sm)", textWrap: "pretty" }}>
                {v.auth?.error}
              </div>
            ) : null}
            {v.auth?.hasNotice ? (
              <div role="status" style={{ marginBottom: "16px", padding: "10px 12px", borderRadius: "8px", background: "var(--surface-success-subtle)", color: "var(--text-primary)", font: "var(--type-body-sm)", textWrap: "pretty" }}>
                {v.auth?.notice}
              </div>
            ) : null}
            <form onSubmit={v.auth?.onSubmit} style={{ display: "flex", flexDirection: "column", gap: "14px", margin: "0" }}>
              {v.auth?.usernameHint ? (
                /* Tells password managers which account a new password belongs to. */
                <input type="email" name="username" autoComplete="username" value={v.auth.usernameHint} readOnly tabIndex={-1} aria-hidden="true" style={{ display: "none" }} />
              ) : null}
              {(v.auth?.fields || []).map((fl, i0) => (
                <Fragment key={fl != null && typeof fl === 'object' && (fl.id ?? fl.key) != null ? String(fl.id ?? fl.key) + ':' + i0 : i0}>
                  <DS.Input label={fl.label} type={fl.type} value={fl.value} placeholder={fl.placeholder} hint={fl.hint} onChange={fl.onChange} size="lg" autoComplete={fl.autoComplete} inputMode={fl.inputMode} maxLength={fl.maxLength} name={fl.key} />
                </Fragment>
              ))}
              {v.auth?.showTerms ? (
                <div style={{ display: "flex", alignItems: "flex-start", gap: "10px" }}>
                  <button type="button" role="checkbox" aria-checked={v.auth?.termsOn} aria-label="Agree to the terms" onClick={v.auth?.onTerms} style={{ flex: "0 0 auto", display: "inline-flex", alignItems: "center", justifyContent: "center", width: "20px", height: "20px", marginTop: "1px", borderRadius: "6px", border: `1.5px solid ${v.auth?.termsBorder ?? ''}`, background: v.auth?.termsBg, cursor: "pointer", padding: "0" }}>
                    {v.auth?.termsOn ? (
                      <DS.Icon name="check" size={13} color="var(--text-inverse)" />
                    ) : null}
                  </button>
                  <span style={{ font: "var(--type-body-sm)", color: "var(--text-secondary)", textWrap: "pretty" }}>
                    I agree to the{" "}
                    <a href={v.termsUrl} target="_blank" rel="noopener" style={{ color: "var(--text-primary)", textDecoration: "underline", textUnderlineOffset: "3px" }}>
                      Terms of Service
                    </a>
                    {" "}and{" "}
                    <a href={v.privacyUrl} target="_blank" rel="noopener" style={{ color: "var(--text-primary)", textDecoration: "underline", textUnderlineOffset: "3px" }}>
                      Privacy Policy
                    </a>
                    .
                  </span>
                </div>
              ) : null}
              {v.auth?.showForgot ? (
                <button type="button" onClick={v.auth?.onForgot} style={{ alignSelf: "flex-end", marginTop: "-4px", border: "none", background: "none", padding: "0", cursor: "pointer", font: "var(--type-label)", color: "var(--text-secondary)", textDecoration: "underline", textUnderlineOffset: "3px" }}>
                  Forgot password?
                </button>
              ) : null}
              {v.auth?.link ? (
                <button type="button" onClick={v.auth.link.onClick} disabled={v.auth.link.disabled} style={{ alignSelf: "flex-end", marginTop: "-4px", border: "none", background: "none", padding: "0", cursor: v.auth.link.disabled ? "default" : "pointer", font: "var(--type-label)", color: v.auth.link.disabled ? "var(--text-tertiary)" : "var(--text-secondary)", textDecoration: v.auth.link.disabled ? "none" : "underline", textUnderlineOffset: "3px" }}>
                  {v.auth.link.label}
                </button>
              ) : null}
              <button type="submit" tabIndex="-1" aria-hidden="true" style={{ position: "absolute", width: "1px", height: "1px", opacity: "0", pointerEvents: "none" }} />
              <DS.Button variant="primary" size="lg" onClick={v.auth?.onSubmit} {...v.fullBtn} style={{ marginTop: "4px" }}>
                {v.auth?.submitLabel}
              </DS.Button>
            </form>
          </div>
        </div>
        <div style={{ display: "flex", alignItems: "center", gap: "6px", flexWrap: "wrap", justifyContent: "center", font: "var(--type-body-sm)", color: "var(--text-secondary)" }}>
          <span>
            {v.auth?.altText}
          </span>
          <button type="button" onClick={v.auth?.onAlt} style={{ border: "none", background: "none", padding: "0", cursor: "pointer", font: "var(--weight-medium) var(--text-sm)/1.3 var(--font-core)", color: "var(--text-primary)", textDecoration: "underline", textUnderlineOffset: "3px" }}>
            {v.auth?.altLabel}
          </button>
        </div>
      </div>
  );
}
