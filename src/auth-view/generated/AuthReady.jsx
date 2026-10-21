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
            {v.auth?.google ? (
              <>
                {/* Google's own button style: white, neutral border, the four-colour G. */}
                <button type="button" onClick={v.auth.google.onClick} disabled={v.auth.google.disabled} className="tk-google-btn" style={{ display: "flex", alignItems: "center", justifyContent: "center", gap: "10px", width: "100%", height: "44px", padding: "0 16px", borderRadius: "8px", border: "1px solid #747775", background: "#FFFFFF", color: "#1F1F1F", font: "500 15px/1 var(--font-core)", cursor: v.auth.google.disabled ? "default" : "pointer", opacity: v.auth.google.disabled ? 0.6 : 1 }}>
                  <svg width="18" height="18" viewBox="0 0 48 48" aria-hidden="true"><path fill="#EA4335" d="M24 9.5c3.54 0 6.71 1.22 9.21 3.6l6.85-6.85C35.9 2.38 30.47 0 24 0 14.62 0 6.51 5.38 2.56 13.22l7.98 6.19C12.43 13.72 17.74 9.5 24 9.5z" /><path fill="#4285F4" d="M46.98 24.55c0-1.57-.15-3.09-.38-4.55H24v9.02h12.94c-.58 2.96-2.26 5.48-4.78 7.18l7.73 6c4.51-4.18 7.09-10.36 7.09-17.65z" /><path fill="#FBBC05" d="M10.53 28.59c-.48-1.45-.76-2.99-.76-4.59s.27-3.14.76-4.59l-7.98-6.19C.92 16.46 0 20.12 0 24c0 3.88.92 7.54 2.56 10.78l7.97-6.19z" /><path fill="#34A853" d="M24 48c6.48 0 11.93-2.13 15.89-5.81l-7.73-6c-2.15 1.45-4.92 2.3-8.16 2.3-6.26 0-11.57-4.22-13.47-9.91l-7.98 6.19C6.51 42.62 14.62 48 24 48z" /></svg>
                  {v.auth.google.label}
                </button>
                {v.auth.google.note ? (
                  <p style={{ margin: "10px 0 0", font: "var(--type-caption, 400 12.5px/1.45 var(--font-core))", color: "var(--text-secondary)", textAlign: "center", textWrap: "pretty" }}>
                    {v.auth.google.note}
                  </p>
                ) : null}
                <div role="separator" style={{ display: "flex", alignItems: "center", gap: "12px", margin: "18px 0", font: "var(--type-label)", color: "var(--text-tertiary)" }}>
                  <span style={{ flex: "1", height: "1px", background: "var(--border-subtle)" }} />
                  or
                  <span style={{ flex: "1", height: "1px", background: "var(--border-subtle)" }} />
                </div>
              </>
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
