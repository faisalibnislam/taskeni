"use client";

/* Posts to the Convex /contact endpoint (convex/support.ts), which emails the support inbox.
   Styles: landing/pages/pages.css (.mp-form, .mp-field). */
import { useState } from "react";
import { SUPPORT_EMAIL } from "./ui";
import "./landing/pages/pages.css";

const TOPICS = [["support", "Help with Taskeni"], ["pro", "Pro plan"], ["business", "Business plan"], ["security", "Security"], ["privacy", "Privacy or my data"], ["other", "Something else"]];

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
      if (!res.ok || !body.ok) throw new Error(body.error || "Couldn't send your message. Try again, or email us directly.");
      setState("sent");
    } catch (err) {
      setError(err instanceof Error ? err.message : "Couldn't send your message. Try again, or email us directly.");
      setState("error");
    }
  };
  if (state === "sent") {
    return (
      <div role="status" className="mp-sent">
        <h2 className="mp-h3" style={{ color: "#1E2120" }}>Thanks, your message is on its way.</h2>
        <p>We&apos;ll reply to the email address you gave, usually within a working day.</p>
      </div>
    );
  }
  return (
    <form onSubmit={onSubmit} className="mp-form">
      <div className="mp-form-row">
        <div><label htmlFor="c-name">Your name</label><input id="c-name" name="name" autoComplete="name" maxLength={120} className="mp-field" /></div>
        <div><label htmlFor="c-email">Email</label><input id="c-email" name="email" type="email" required autoComplete="email" maxLength={320} className="mp-field" /></div>
      </div>
      <div>
        <label htmlFor="c-topic">Topic</label>
        <select id="c-topic" name="topic" defaultValue={TOPICS.some(([v]) => v === initialTopic) ? initialTopic : "support"} className="mp-field">
          {TOPICS.map(([v, l]) => <option key={v} value={v}>{l}</option>)}
        </select>
      </div>
      <div>
        <label htmlFor="c-message">Message</label>
        <textarea id="c-message" name="message" required minLength={10} maxLength={8000} rows={7} className="mp-field" />
      </div>
      {/* Left empty by people; filled by bots. */}
      <div aria-hidden="true" style={{ position: "absolute", left: -9999, width: 1, height: 1, overflow: "hidden" }}>
        <label htmlFor="c-website">Website</label><input id="c-website" name="website" tabIndex={-1} autoComplete="off" />
      </div>
      {state === "error" ? <p role="alert" className="mp-form-error">{error} You can also email <a href={`mailto:${SUPPORT_EMAIL}`}>{SUPPORT_EMAIL}</a>.</p> : null}
      <div className="mp-form-foot">
        <button type="submit" className="site-btn site-btn-dark" disabled={state === "sending"}>{state === "sending" ? "Sending…" : "Send message"}</button>
        <span className="mp-meta">We use your email only to reply.</span>
      </div>
    </form>
  );
}
