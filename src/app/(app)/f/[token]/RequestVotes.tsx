"use client";

/*
 * The request page's open requests (boards with "Let visitors vote on the request page" on): titles
 * and vote counts only, most votes first. A visitor votes with their email (one vote per request)
 * and gets one email when a request they voted for is done. This browser remembers the email and
 * which requests it voted for, so the server never has to say whether an address voted.
 */
import { useMutation, useQuery } from "convex/react";
import { ConvexError } from "convex/values";
import { useEffect, useState } from "react";
import { api } from "../../../../../convex/_generated/api";
import { DS } from "@/auth-view/ds";
import { Alert } from "@/auth-view/PublicShell";

const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const EMAIL_KEY = "taskeni.voteEmail";
const votedKey = (token: string) => "taskeni.voted." + token.slice(0, 12);

function readJson<T>(key: string, fallback: T): T {
  try {
    const raw = window.localStorage.getItem(key);
    return raw ? (JSON.parse(raw) as T) : fallback;
  } catch {
    return fallback;
  }
}

export default function RequestVotes({ token, emailHint }: { token: string; emailHint: string }) {
  const requests = useQuery(api.forms.publicRequests, { token });
  const vote = useMutation(api.forms.vote);
  const [email, setEmail] = useState("");
  const [saved, setSaved] = useState("");
  const [voted, setVoted] = useState<string[]>([]);
  const [busy, setBusy] = useState<string | null>(null);
  const [error, setError] = useState("");

  useEffect(() => {
    // Reading this browser's own storage after mount (it isn't there during the server render).
    /* eslint-disable react-hooks/set-state-in-effect */
    setSaved(readJson<string>(EMAIL_KEY, ""));
    setVoted(readJson<string[]>(votedKey(token), []));
    /* eslint-enable react-hooks/set-state-in-effect */
  }, [token]);

  if (!requests || !requests.length) return null;
  const using = saved || email.trim() || emailHint.trim();

  // Votes are add-only: the page can't take one back, so it never has to say whether an address voted.
  const cast = async (id: string) => {
    if (busy || voted.includes(id)) return;
    const addr = using.toLowerCase();
    if (!EMAIL_RE.test(addr)) {
      setError("Enter your email to vote. You'll get one email when the request is done.");
      return;
    }
    setError("");
    setBusy(id);
    try {
      await vote({ token, taskId: id, email: addr });
      const next = Array.from(new Set(voted.concat([id])));
      setVoted(next);
      setSaved(addr);
      try {
        window.localStorage.setItem(EMAIL_KEY, JSON.stringify(addr));
        window.localStorage.setItem(votedKey(token), JSON.stringify(next));
      } catch {
        /* private mode: votes still count, this browser just forgets them */
      }
    } catch (err) {
      setError(err instanceof ConvexError && typeof err.data === "string" ? err.data : "Couldn't save your vote. Check your connection and try again.");
    } finally {
      setBusy(null);
    }
  };

  return (
    <section aria-labelledby="open-requests" style={{ marginTop: 32, paddingTop: 24, borderTop: "1px solid var(--border-subtle)" }}>
      <h2 id="open-requests" style={{ font: "var(--type-label)", color: "var(--text-primary)", margin: "0 0 4px" }}>Vote on open requests</h2>
      <p style={{ font: "var(--type-body-sm)", color: "var(--text-secondary)", margin: "0 0 16px", textWrap: "pretty" }}>
        Already asked for? Vote for it instead. You&apos;ll get one email when it&apos;s done.
      </p>
      {saved ? (
        <div style={{ display: "flex", alignItems: "center", gap: 8, marginBottom: 12, font: "var(--type-meta)", color: "var(--text-tertiary)" }}>
          <span style={{ minWidth: 0, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>Voting as {saved}</span>
          <DS.Button variant="subtle" size="sm" onClick={() => { setSaved(""); setVoted([]); try { window.localStorage.removeItem(EMAIL_KEY); window.localStorage.removeItem(votedKey(token)); } catch { /* ignore */ } }}>
            Change
          </DS.Button>
        </div>
      ) : (
        <div style={{ marginBottom: 12 }}>
          <DS.Input
            label="Your email, to vote" size="md" type="email" autoComplete="email" inputMode="email" placeholder={emailHint || "you@company.com"}
            value={email} onChange={(e: { target: { value: string } }) => setEmail(e.target.value)}
          />
        </div>
      )}
      {error ? <Alert style={{ marginBottom: 12 }}>{error}</Alert> : null}
      <ul style={{ listStyle: "none", margin: 0, padding: 0, borderRadius: "var(--radius-xl)", border: "1px solid var(--border-subtle)", overflow: "hidden" }}>
        {requests.map((r, i) => {
          const mine = voted.includes(r.id);
          return (
            <li key={r.id} style={{ display: "flex", alignItems: "center", gap: 12, minHeight: 48, padding: "8px 8px 8px 16px", borderTop: i ? "1px solid var(--border-subtle)" : "none" }}>
              <span style={{ flex: 1, minWidth: 0, font: "var(--type-body-sm)", color: "var(--text-primary)", textWrap: "pretty" }}>{r.title}</span>
              <DS.Button
                variant={mine ? "primary" : "secondary"} size="sm" iconLeft="thumbs-up" loading={busy === r.id}
                aria-pressed={mine} aria-label={(mine ? "You voted for " : "Vote for ") + r.title + ", " + r.votes + (r.votes === 1 ? " vote" : " votes")}
                title={mine ? "You voted for this" : undefined}
                onClick={() => cast(r.id)}
              >
                {String(r.votes)}
              </DS.Button>
            </li>
          );
        })}
      </ul>
    </section>
  );
}
