"use client";

/*
 * /connect — where people approve an agent (MCP client) to use Taskeni as them.
 * Other services that want the REST API come here too (AppConsent): those also ask which workspace.
 * Agents send people to /connect?request=<id>; agents that started from a pasted URL (device
 * flow) show a code the person can type here instead. Must be signed in, and refuses to render
 * inside a frame so another site can't trick someone into clicking Allow.
 */
import { useAction, useConvexAuth, useMutation, useQuery } from "convex/react";
import type { FunctionReturnType } from "convex/server";
import { ConvexError } from "convex/values";
import { useRouter, useSearchParams } from "next/navigation";
import { Component, useEffect, useState, useSyncExternalStore, type FormEvent, type ReactNode } from "react";
import { api } from "../../../../convex/_generated/api";
import { DS } from "@/auth-view/ds";
import { Alert, Lead, PublicShell, Title } from "@/auth-view/PublicShell";

const subscribeNever = () => () => {};
/** true inside an iframe, false at the top level, null while rendering on the server. */
function useFramed(): boolean | null {
  return useSyncExternalStore(subscribeNever, () => window.top !== window.self, () => null);
}

function friendly(err: unknown, fallback: string): string {
  return err instanceof ConvexError && typeof err.data === "string" ? err.data : fallback;
}

/** What a person should recognise in a redirect URI: the host, or the app scheme for native clients. */
function redirectHost(uri: string | undefined): string | null {
  if (!uri) return null;
  try {
    const u = new URL(uri);
    return u.protocol === "https:" || u.protocol === "http:" ? u.host : u.protocol + "//" + u.host;
  } catch {
    return null;
  }
}

function Waiting({ label }: { label: string }) {
  return (
    <PublicShell>
      <div role="status" aria-live="polite" style={{ display: "flex", alignItems: "center", gap: 10 }}>
        <DS.Spinner size={18} color="var(--text-secondary)" />
        <span style={{ font: "var(--type-body)" }}>{label}</span>
      </div>
    </PublicShell>
  );
}

export default function ConnectAgent() {
  const framed = useFramed();
  const router = useRouter();
  const requestId = useSearchParams().get("request");
  const { isAuthenticated, isLoading } = useConvexAuth();
  const boot = useQuery(api.app.bootstrap, isAuthenticated ? {} : "skip");
  // Signed out, or signed in but still owing the two-step code: sign-in handles both, then comes back.
  const needsSignIn = !isLoading && (!isAuthenticated || (!!boot && (!boot.signedIn || boot.mfaRequired)));

  useEffect(() => {
    if (!needsSignIn || framed !== false) return;
    router.replace("/signin?next=" + encodeURIComponent(window.location.pathname + window.location.search));
  }, [needsSignIn, framed, router]);

  if (framed === null) return null;
  if (framed) {
    return (
      <PublicShell>
        <Title>Open this page in its own tab</Title>
        <Lead style={{ marginBottom: 0 }}>
          For your safety, Taskeni won&apos;t ask you to approve an agent inside another site.{" "}
          <a href={window.location.href} target="_blank" rel="noopener" style={{ color: "var(--text-primary)", textDecoration: "underline", textUnderlineOffset: 3 }}>
            Open Taskeni
          </a>
        </Lead>
      </PublicShell>
    );
  }
  if (isLoading || needsSignIn || !boot || !boot.signedIn || boot.mfaRequired) return <Waiting label="Checking that you're signed in…" />;

  const email = boot.account.email;
  if (!requestId) {
    return <CodeEntry email={email} onFound={(id) => router.replace("/connect?request=" + encodeURIComponent(id))} />;
  }
  return (
    <LoadBoundary key={requestId}>
      <RequestView requestId={requestId} email={email} />
    </LoadBoundary>
  );
}

function SignedInAs({ email }: { email: string }) {
  if (!email) return null;
  return (
    <p style={{ font: "var(--type-meta)", color: "var(--text-tertiary)", margin: "18px 0 0", textAlign: "center" }}>
      Signed in as {email}
    </p>
  );
}

/* ───────── no ?request=: type the code the agent shows ───────── */

function CodeEntry({ email, onFound }: { email: string; onFound: (id: string) => void }) {
  const find = useMutation(api.mcp.findAuthRequest);
  const [code, setCode] = useState("");
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);

  const submit = (e: FormEvent) => {
    e.preventDefault();
    if (busy) return;
    const userCode = code.trim();
    if (!userCode) return setError("Enter the code your agent shows.");
    setBusy(true);
    setError("");
    find({ userCode })
      .then((id) => {
        if (id) onFound(id);
        else setError("We couldn't find that code. Check it against your agent; codes expire after a few minutes.");
      })
      .catch((err) => setError(friendly(err, "Couldn't look up that code. Try again.")))
      .finally(() => setBusy(false));
  };

  return (
    <PublicShell>
      <Title>Connect an agent</Title>
      <Lead>Enter the code your agent shows you.</Lead>
      {error ? <Alert style={{ marginBottom: 16 }}>{error}</Alert> : null}
      <form onSubmit={submit} style={{ display: "flex", flexDirection: "column", gap: 14, margin: 0 }}>
        <DS.Input
          label="Code"
          size="lg"
          value={code}
          placeholder="ABCD-EFGH"
          autoComplete="off"
          autoCapitalize="characters"
          spellCheck={false}
          name="userCode"
          onChange={(e: { target: { value: string } }) => { setCode(e.target.value); setError(""); }}
          style={{ fontVariantNumeric: "tabular-nums" }}
        />
        <DS.Button type="submit" variant="primary" size="lg" fullWidth loading={busy}>
          {busy ? "Looking it up…" : "Continue"}
        </DS.Button>
      </form>
      <SignedInAs email={email} />
    </PublicShell>
  );
}

/* ───────── a specific request ───────── */

function ScopeList({ scopes }: { scopes: { name: string; description: string }[] }) {
  return (
    <ul aria-label="What it will be able to do" style={{ listStyle: "none", margin: 0, padding: 0, display: "flex", flexDirection: "column", gap: 10 }}>
      {scopes.map((s) => (
        <li key={s.name} style={{ display: "flex", alignItems: "flex-start", gap: 10, font: "var(--type-body-sm)" }}>
          {/* A ticked box, not a control: scopes are fixed by the agent's request. */}
          <span
            aria-hidden="true"
            style={{
              flex: "0 0 auto", display: "inline-flex", alignItems: "center", justifyContent: "center", width: 18, height: 18, marginTop: 1,
              borderRadius: "var(--radius-sm)", background: "var(--surface-accent)",
            }}
          >
            <DS.Icon name="check" size={12} color="var(--text-inverse)" strokeWidth={2.25} />
          </span>
          <span>{s.description}</span>
        </li>
      ))}
    </ul>
  );
}

type AppRequest = Extract<FunctionReturnType<typeof api.connectApps.getRequest>, { clientName: string }>;

function RequestView({ requestId, email }: { requestId: string; email: string }) {
  // Another service asking for the REST API ("Connect, Allow"), or an agent.
  const app = useQuery(api.connectApps.getRequest, { requestId });
  if (app === undefined) return <Waiting label="Loading the request…" />;
  if (app === null) return <AgentRequest requestId={requestId} email={email} />;
  if (app.status === "expired") return <Settled title="This request has expired">Press Connect again in the other app.</Settled>;
  return <AppConsent requestId={requestId} email={email} request={app as AppRequest} />;
}

function Settled({ title, children }: { title: string; children: ReactNode }) {
  return (
    <PublicShell>
      <Title>{title}</Title>
      <Lead style={{ marginBottom: 0 }}>{children}</Lead>
    </PublicShell>
  );
}

function AppConsent({ requestId, email, request }: { requestId: string; email: string; request: AppRequest }) {
  const authorize = useAction(api.connectApps.authorize);
  const known = request.workspaces.some((w) => w.id === request.currentWorkspaceId);
  const [workspace, setWorkspace] = useState((known ? request.currentWorkspaceId : request.workspaces[0]?.id) ?? "");
  const [write, setWrite] = useState(true);
  const [busy, setBusy] = useState<"allow" | "deny" | null>(null);
  const [leaving, setLeaving] = useState(false);
  const [error, setError] = useState("");
  const name = request.clientName;

  if (leaving) return <Waiting label={"Taking you back to " + name + "…"} />;
  if (request.status === "approved") return <Settled title="Already allowed">{name} is connected. You can disconnect it any time in Settings.</Settled>;
  if (request.status !== "pending") return <Settled title="Not connected">You said no to this request. Press Connect again in the other app if that was a mistake.</Settled>;

  const decide = (approve: boolean) => {
    if (busy || (approve && !workspace)) return;
    setBusy(approve ? "allow" : "deny");
    setError("");
    authorize({ requestId, approve, ...(approve ? { workspace, write: request.write && write } : {}) })
      .then(({ redirectUrl }) => {
        setLeaving(true);
        window.location.assign(redirectUrl);
      })
      .catch((err) => setError(friendly(err, "Couldn't save your choice. Try again.")))
      .finally(() => setBusy(null));
  };

  return (
    <PublicShell maxWidth={460}>
      <Title>Connect {name} to Taskeni?</Title>
      <Lead>Only continue if you just pressed Connect there.</Lead>
      <div style={{ padding: "14px 16px", borderRadius: 10, background: "var(--surface-subtle)", border: "1px solid var(--border-subtle)", marginBottom: 20, font: "var(--type-body-sm)", color: "var(--text-secondary)", overflowWrap: "anywhere" }}>
        The app calls itself “{name}”. Taskeni hasn&apos;t checked that name, so check the address you&apos;ll go back to:{" "}
        <strong style={{ fontWeight: 500, color: "var(--text-primary)" }}>{redirectHost(request.redirectUri)}</strong>
      </div>
      {request.workspaces.length ? (
        <DS.Select
          label="Workspace"
          value={workspace}
          options={request.workspaces.map((w) => ({ value: w.id, label: w.name }))}
          onChange={setWorkspace}
          hint="It can use only this one."
          style={{ width: "100%", maxWidth: "none" }}
        />
      ) : <Alert>You don&apos;t have a workspace yet. Create one in Taskeni, then press Connect again.</Alert>}
      <div style={{ font: "var(--type-label)", color: "var(--text-secondary)", margin: "20px 0 10px" }}>It will be able to</div>
      <div style={{ display: "flex", alignItems: "flex-start", gap: 10, font: "var(--type-body-sm)" }}>
        {/* A plain check, not a box: reading is always part of it. */}
        <span aria-hidden="true" style={{ flex: "0 0 auto", width: 18, marginTop: 2, display: "inline-flex", justifyContent: "center" }}><DS.Icon name="check" size={16} /></span>
        <span>{request.descriptions.read}</span>
      </div>
      {request.write ? (
        <DS.Checkbox
          checked={write}
          onChange={(e: { target: { checked: boolean } }) => setWrite(e.target.checked)}
          label={request.descriptions.write}
          description="Optional. Untick it to let it read only."
          style={{ marginTop: 12 }}
        />
      ) : null}
      {error ? <Alert style={{ marginTop: 20 }}>{error}</Alert> : null}
      <div style={{ display: "flex", gap: 10, marginTop: 24, flexWrap: "wrap" }}>
        <DS.Button variant="secondary" size="lg" onClick={() => decide(false)} loading={busy === "deny"} disabled={!!busy} style={{ flex: "1 1 120px" }}>
          Cancel
        </DS.Button>
        <DS.Button variant="primary" size="lg" onClick={() => decide(true)} loading={busy === "allow"} disabled={!!busy || !workspace} style={{ flex: "1 1 120px" }}>
          Allow
        </DS.Button>
      </div>
      <SignedInAs email={email} />
    </PublicShell>
  );
}

function AgentRequest({ requestId, email }: { requestId: string; email: string }) {
  const request = useQuery(api.mcp.getAuthRequest, { requestId });
  const authorize = useAction(api.mcp.authorize);
  const [matched, setMatched] = useState(false);
  const [busy, setBusy] = useState<"allow" | "deny" | null>(null);
  const [error, setError] = useState("");
  const [outcome, setOutcome] = useState<{ approved: boolean; redirecting: boolean } | null>(null);

  if (request === undefined) return <Waiting label="Loading the request…" />;

  const name = request ? request.clientName || request.clientId : "";
  const device = request?.kind === "device";

  if (outcome) {
    if (outcome.redirecting) return <Waiting label={"Taking you back to " + name + "…"} />;
    return (
      <PublicShell>
        <Title>{outcome.approved ? "Agent connected" : "Access denied"}</Title>
        <Lead style={{ marginBottom: 0 }}>
          {outcome.approved
            ? "You can go back to your agent."
            : "That agent can't use your Taskeni. You can go back to your agent or close this page."}
        </Lead>
      </PublicShell>
    );
  }

  if (!request) {
    return (
      <PublicShell>
        <Title>This request has expired</Title>
        <Lead style={{ marginBottom: 0 }}>Requests only last a few minutes. Start connecting again from your agent.</Lead>
      </PublicShell>
    );
  }

  if (request.status !== "pending") {
    return (
      <PublicShell>
        <Title>{request.status === "approved" ? "Already approved" : "Already denied"}</Title>
        <Lead style={{ marginBottom: 0 }}>
          {request.status === "approved"
            ? "This agent is already connected. You can go back to it, or disconnect it any time in Settings."
            : "This request was denied. Start again from your agent if that was a mistake."}
        </Lead>
      </PublicShell>
    );
  }

  const host = device ? null : redirectHost(request.redirectUri);
  const canAllow = !busy && (!device || matched);

  const decide = (approve: boolean) => {
    if (busy || (approve && !canAllow)) return;
    setBusy(approve ? "allow" : "deny");
    setError("");
    authorize({ requestId, approve, ...(approve && device && request.userCode ? { userCode: request.userCode } : {}) })
      .then(({ redirectUrl }) => {
        setOutcome({ approved: approve, redirecting: !!redirectUrl });
        if (redirectUrl) window.location.assign(redirectUrl);
      })
      .catch((err) => setError(friendly(err, "Couldn't save your choice. Try again.")))
      .finally(() => setBusy(null));
  };

  return (
    <PublicShell maxWidth={460}>
      <Title>Allow an agent to use Taskeni?</Title>
      <Lead>
        An agent wants to work in Taskeni as you. Only continue if you just started connecting it.
      </Lead>

      <div style={{ padding: "14px 16px", borderRadius: 10, background: "var(--surface-subtle)", border: "1px solid var(--border-subtle)", marginBottom: 20 }}>
        <div style={{ display: "flex", alignItems: "center", gap: 8, flexWrap: "wrap" }}>
          <span style={{ font: "var(--type-body)", color: "var(--text-primary)", overflowWrap: "anywhere" }}>
            It says it&apos;s <strong style={{ fontWeight: 500 }}>“{name}”</strong>
          </span>
          <span style={{ font: "var(--type-label-sm)", color: "var(--text-warning)", background: "var(--surface-warning-subtle)", padding: "2px 6px", borderRadius: "var(--radius-sm)" }}>
            Unverified
          </span>
        </div>
        <p style={{ font: "var(--type-meta)", color: "var(--text-tertiary)", margin: "4px 0 0" }}>
          Agents name themselves, so Taskeni can&apos;t confirm this.
        </p>
        {host ? (
          <p style={{ font: "var(--type-body-sm)", color: "var(--text-secondary)", margin: "10px 0 0", overflowWrap: "anywhere" }}>
            After you choose, you&apos;ll go back to <strong style={{ fontWeight: 500, color: "var(--text-primary)" }}>{host}</strong>.
          </p>
        ) : null}
      </div>

      {device ? (
        <div style={{ marginBottom: 20 }}>
          <div style={{ font: "var(--type-label)", color: "var(--text-secondary)", marginBottom: 6 }}>Code</div>
          <div
            style={{
              font: "500 32px/1.1 var(--font-core)", letterSpacing: ".08em", fontVariantNumeric: "tabular-nums",
              padding: "12px 0", textAlign: "center", borderRadius: 10, border: "1px dashed var(--border-strong)", overflowWrap: "anywhere",
            }}
          >
            {request.userCode}
          </div>
          <DS.Checkbox
            checked={matched}
            onChange={(e: { target: { checked: boolean } }) => setMatched(e.target.checked)}
            label="This code matches what my agent shows"
            style={{ marginTop: 12 }}
          />
        </div>
      ) : null}

      <div style={{ font: "var(--type-label)", color: "var(--text-secondary)", marginBottom: 10 }}>It will be able to</div>
      <ScopeList scopes={request.scopes} />

      {error ? <Alert style={{ marginTop: 20 }}>{error}</Alert> : null}

      <div style={{ display: "flex", gap: 10, marginTop: 24, flexWrap: "wrap" }}>
        <DS.Button variant="secondary" size="lg" onClick={() => decide(false)} loading={busy === "deny"} disabled={!!busy} style={{ flex: "1 1 120px" }}>
          Deny
        </DS.Button>
        <DS.Button variant="primary" size="lg" onClick={() => decide(true)} loading={busy === "allow"} disabled={!canAllow} style={{ flex: "1 1 120px" }}>
          Allow
        </DS.Button>
      </div>
      <SignedInAs email={email} />
    </PublicShell>
  );
}

/* A query error (for example the session ending mid-way) shows a message instead of a blank page. */
class LoadBoundary extends Component<{ children: ReactNode }, { failed: boolean }> {
  state = { failed: false };
  static getDerivedStateFromError() {
    return { failed: true };
  }
  render() {
    if (!this.state.failed) return this.props.children;
    return (
      <PublicShell>
        <Title>Couldn&apos;t load this request</Title>
        <Lead style={{ marginBottom: 0 }}>Reload the page to try again. If it keeps happening, start connecting again from your agent.</Lead>
      </PublicShell>
    );
  }
}
