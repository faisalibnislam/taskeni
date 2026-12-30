/* Generated from Taskeni Auth.dc.html by scripts/convert-dc.mjs, and maintained by hand since. */
import { Fragment } from 'react';
import { DS } from '@/ds';

export default function AuthReady({ v }) {
  return (
    <div style={{ minHeight: "100vh", display: "flex", flexDirection: "column", alignItems: "center", justifyContent: "center", gap: "24px", padding: "40px 20px", background: "var(--surface-page)" }}>
        <div style={{ display: "flex", alignItems: "center", gap: "6px" }}>
          {/* The mark, and the wordmark drawn in the text colour so it reads in dark mode too. */}
          <img src="/brand/taskeni-mark.svg" alt="" style={{ display: "block", width: "32px", height: "32px" }} />
          <span role="img" aria-label="Taskeni" style={{ display: "block", width: "81px", height: "19px", background: "var(--text-primary)", WebkitMask: "url(/brand/taskeni-wordmark.svg) center / contain no-repeat", mask: "url(/brand/taskeni-wordmark.svg) center / contain no-repeat" }} />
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
              <div id="auth-error" role="alert" style={{ scrollMargin: "16px", marginBottom: "16px", padding: "10px 12px", borderRadius: "8px", background: "var(--surface-danger-subtle)", color: "var(--text-danger)", font: "var(--type-body-sm)", textWrap: "pretty" }}>
                {v.auth?.error}
              </div>
            ) : null}
            {v.auth?.hasNotice ? (
              <div role="status" style={{ marginBottom: "16px", padding: "10px 12px", borderRadius: "8px", background: "var(--surface-success-subtle)", color: "var(--text-primary)", font: "var(--type-body-sm)", textWrap: "pretty" }}>
                {v.auth?.notice}
              </div>
            ) : null}
            {v.auth?.google || v.auth?.apple ? (
              <>
                {v.auth?.google ? (
                  // Google's own button style: white, neutral border, the four-colour G.
                  <button type="button" onClick={v.auth.google.onClick} disabled={v.auth.google.disabled} className="tk-google-btn" style={{ display: "flex", alignItems: "center", justifyContent: "center", gap: "10px", width: "100%", height: "44px", padding: "0 16px", borderRadius: "8px", border: "1px solid #747775", background: "#FFFFFF", color: "#1F1F1F", font: "500 15px/1 var(--font-core)", cursor: v.auth.google.disabled ? "default" : "pointer", opacity: v.auth.google.disabled ? 0.6 : 1 }}>
                    <svg width="18" height="18" viewBox="0 0 48 48" aria-hidden="true"><path fill="#EA4335" d="M24 9.5c3.54 0 6.71 1.22 9.21 3.6l6.85-6.85C35.9 2.38 30.47 0 24 0 14.62 0 6.51 5.38 2.56 13.22l7.98 6.19C12.43 13.72 17.74 9.5 24 9.5z" /><path fill="#4285F4" d="M46.98 24.55c0-1.57-.15-3.09-.38-4.55H24v9.02h12.94c-.58 2.96-2.26 5.48-4.78 7.18l7.73 6c4.51-4.18 7.09-10.36 7.09-17.65z" /><path fill="#FBBC05" d="M10.53 28.59c-.48-1.45-.76-2.99-.76-4.59s.27-3.14.76-4.59l-7.98-6.19C.92 16.46 0 20.12 0 24c0 3.88.92 7.54 2.56 10.78l7.97-6.19z" /><path fill="#34A853" d="M24 48c6.48 0 11.93-2.13 15.89-5.81l-7.73-6c-2.15 1.45-4.92 2.3-8.16 2.3-6.26 0-11.57-4.22-13.47-9.91l-7.98 6.19C6.51 42.62 14.62 48 24 48z" /></svg>
                    {v.auth.google.label}
                  </button>
                ) : null}
                {v.auth?.apple ? (
                  // Apple's button style: black, the white Apple logo, same size as the others.
                  <button type="button" onClick={v.auth.apple.onClick} disabled={v.auth.apple.disabled} className="tk-apple-btn" style={{ display: "flex", alignItems: "center", justifyContent: "center", gap: "8px", width: "100%", height: "44px", marginTop: v.auth?.google ? "10px" : 0, padding: "0 16px", borderRadius: "8px", border: "1px solid #000000", background: "#000000", color: "#FFFFFF", font: "500 15px/1 var(--font-core)", cursor: v.auth.apple.disabled ? "default" : "pointer", opacity: v.auth.apple.disabled ? 0.6 : 1 }}>
                    <svg width="15" height="18" viewBox="0 0 814 1000" aria-hidden="true"><path fill="#FFFFFF" d="M788.1 340.9c-5.8 4.5-108.2 62.2-108.2 190.5 0 148.4 130.3 200.9 134.2 202.2-.6 3.2-20.7 71.9-68.7 141.9-42.8 61.6-87.5 123.1-155.5 123.1s-85.5-39.5-164-39.5c-76.5 0-103.7 40.8-165.9 40.8s-105.6-57-155.5-127C46.7 790.7 0 663 0 541.8c0-194.4 126.4-297.5 250.8-297.5 66.1 0 121.2 43.4 162.7 43.4 39.5 0 101.1-46 176.3-46 28.5 0 130.9 2.6 198.3 99.2zm-234-181.5c31.1-36.9 53.1-88.1 53.1-139.3 0-7.1-.6-14.3-1.9-20.1-50.6 1.9-110.8 33.7-147.1 75.8-28.5 32.4-55.1 83.6-55.1 135.5 0 7.8 1.3 15.6 1.9 18.1 3.2.6 8.4 1.3 13.6 1.3 45.4 0 102.5-30.4 135.5-71.3z" /></svg>
                    {v.auth.apple.label}
                  </button>
                ) : null}
                {v.auth.google?.note || v.auth.apple?.note ? (
                  <p style={{ margin: "10px 0 0", font: "var(--type-caption, 400 12.5px/1.45 var(--font-core))", color: "var(--text-secondary)", textAlign: "center", textWrap: "pretty" }}>
                    {v.auth.google?.note || v.auth.apple?.note}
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
