"use client";

/* Posts to the Convex /contact endpoint (convex/support.ts), which emails the support inbox. */
import { useState } from "react";
import { SUPPORT_EMAIL } from "./ui";

const TOPICS = [["support", "Help with Taskeni"], ["pro", "Pro plan"], ["business", "Business plan"], ["security", "Security"], ["privacy", "Privacy or my data"], ["other", "Something else"]];
const field = { width: "100%", height: 46, padding: "0 14px", borderRadius: "var(--radius-control)", border: "1px solid var(--s-line-2)", background: "var(--s-panel)", font: "var(--type-body)", color: "var(--s-ink)" } as const;
const label = { display: "block", marginBottom: 6, font: "var(--weight-medium) 14px/1.3 var(--font-core)", color: "var(--s-ink)" } as const;

export function ContactForm({ endpoint, initialTopic }: { endpoint: string; initialTopic?: string }) {
  const [state, setState] = useState<"idle" | "sending" | "sent" | "error">("idle");
  const [error, setError] = useState("");
  const onSubmit = async (e: React.FormEvent<HTMLFormElement>) => {
    e.preventDefault();
    const data = Object.fromEntries(new FormData(e.currentTarget).entries());
    setState("sending");
    setError("");
    try {
      const res = await fetch(endpoint, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ ...data, page: document.referrer ? new URL(document.referrer).pathname : "/contact" }) });
      const body = (await res.json().catch(() => ({}))) as { ok?: boolean; error?: string };
      if (!res.ok || !body.ok) throw new Error(body.error || "Something went wrong.");
      setState("sent");
    } catch (err) {
      setError(err instanceof Error ? err.message : "Something went wrong.");
      setState("error");
    }
  };
  if (state === "sent") {
    return (
      <div role="status" style={{ padding: 28, borderRadius: "var(--radius-card)", background: "#B4D18E" }}>
        <h2 style={{ margin: 0, font: "400 26px/1.2 var(--font-display)", color: "#1E2120" }}>Thanks, it&apos;s on its way.</h2>
        <p style={{ margin: "10px 0 0", font: "var(--type-body)", color: "#2E3A1C" }}>We&apos;ll reply to the email address you gave, usually within a working day.</p>
      </div>
    );
  }
  return (
    <form onSubmit={onSubmit} style={{ display: "grid", gap: 16, padding: 28, borderRadius: "var(--radius-card)", background: "var(--s-panel)", border: "1px solid var(--s-line)" }}>
      <div style={{ display: "grid", gap: 16, gridTemplateColumns: "repeat(auto-fit, minmax(220px, 1fr))" }}>
        <div><label htmlFor="c-name" style={label}>Your name</label><input id="c-name" name="name" autoComplete="name" maxLength={120} style={field} /></div>
        <div><label htmlFor="c-email" style={label}>Email</label><input id="c-email" name="email" type="email" required autoComplete="email" maxLength={320} style={field} /></div>
      </div>
      <div>
        <label htmlFor="c-topic" style={label}>Topic</label>
        <select id="c-topic" name="topic" defaultValue={TOPICS.some(([v]) => v === initialTopic) ? initialTopic : "support"} style={{ ...field, appearance: "auto" }}>
          {TOPICS.map(([v, l]) => <option key={v} value={v}>{l}</option>)}
        </select>
      </div>
      <div>
        <label htmlFor="c-message" style={label}>Message</label>
        <textarea id="c-message" name="message" required minLength={10} maxLength={8000} rows={7} style={{ ...field, height: "auto", padding: "12px 14px", resize: "vertical" }} />
      </div>
      {/* Left empty by people; filled by bots. */}
      <div aria-hidden="true" style={{ position: "absolute", left: -9999, width: 1, height: 1, overflow: "hidden" }}>
        <label htmlFor="c-website">Website</label><input id="c-website" name="website" tabIndex={-1} autoComplete="off" />
      </div>
      {state === "error" ? <p role="alert" style={{ margin: 0, font: "var(--type-body-sm)", color: "#A93A27" }}>{error} You can also email <a href={`mailto:${SUPPORT_EMAIL}`}>{SUPPORT_EMAIL}</a>.</p> : null}
      <div style={{ display: "flex", alignItems: "center", gap: 14, flexWrap: "wrap" }}>
        <button type="submit" className="site-btn site-btn-dark" disabled={state === "sending"}>{state === "sending" ? "Sending…" : "Send message"}</button>
        <span style={{ font: "var(--type-meta)", color: "var(--s-ink-3)" }}>We use your email only to reply.</span>
      </div>
    </form>
  );
}
