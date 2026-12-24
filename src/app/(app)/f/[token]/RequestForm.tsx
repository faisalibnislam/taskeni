"use client";

/*
 * /f/<token> — a board's public request form. Anyone with the link can file a request; it becomes
 * a task on the board and the requester gets an email when it's done. No sign-in needed.
 */
import { useMutation, useQuery } from "convex/react";
import { ConvexError } from "convex/values";
import { useEffect, useId, useRef, useState, type ChangeEvent, type FormEvent } from "react";
import { api } from "../../../../../convex/_generated/api";
import type { Id } from "../../../../../convex/_generated/dataModel";
import { DS } from "@/auth-view/ds";
import { Alert, Lead, PublicShell, Title } from "@/auth-view/PublicShell";
import RequestVotes from "./RequestVotes";

const MAX_FILE = 10 * 1024 * 1024;
const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

type Field = { id: string; name: string; type: string; options: string[] };
type CustomValue = string | boolean;
type Phase = "idle" | "uploading" | "sending";

function formatSize(bytes: number): string {
  if (bytes < 1024) return bytes + " B";
  if (bytes < 1024 * 1024) return Math.round(bytes / 1024) + " KB";
  return (bytes / (1024 * 1024)).toFixed(1) + " MB";
}

/** Uploads to a Convex storage URL with progress (fetch can't report upload progress). */
function uploadFile(url: string, file: File, onProgress: (pct: number) => void): Promise<Id<"_storage">> {
  return new Promise((resolve, reject) => {
    const xhr = new XMLHttpRequest();
    xhr.open("POST", url);
    xhr.setRequestHeader("Content-Type", file.type || "application/octet-stream");
    xhr.upload.onprogress = (e) => {
      if (e.lengthComputable) onProgress(Math.round((e.loaded / e.total) * 100));
    };
    xhr.onload = () => {
      try {
        const { storageId } = JSON.parse(xhr.responseText) as { storageId?: string };
        if (xhr.status >= 200 && xhr.status < 300 && storageId) return resolve(storageId as Id<"_storage">);
      } catch {
        /* fall through */
      }
      reject(new Error("upload failed"));
    };
    xhr.onerror = () => reject(new Error("upload failed"));
    xhr.send(file);
  });
}

const visuallyHidden = {
  position: "absolute", width: 1, height: 1, padding: 0, margin: -1, overflow: "hidden", clip: "rect(0 0 0 0)", whiteSpace: "nowrap", border: 0,
} as const;

export default function RequestForm({ token }: { token: string }) {
  const form = useQuery(api.forms.publicForm, { token });
  const getUploadUrl = useMutation(api.forms.uploadUrl);
  const submitRequest = useMutation(api.forms.submit);

  const [email, setEmail] = useState("");
  const [title, setTitle] = useState("");
  const [details, setDetails] = useState("");
  const [due, setDue] = useState("");
  const [custom, setCustom] = useState<Record<string, CustomValue>>({});
  const [file, setFile] = useState<File | null>(null);
  const [website, setWebsite] = useState(""); // honeypot
  const [phase, setPhase] = useState<Phase>("idle");
  const [progress, setProgress] = useState(0);
  const [error, setError] = useState("");
  const [invalid, setInvalid] = useState<{ email?: string; title?: string }>({});
  const [done, setDone] = useState<{ key?: string } | null>(null);
  const fileInput = useRef<HTMLInputElement>(null);
  // Real people take a few seconds to fill a form in; the server uses this to spot bots.
  const startedAt = useRef<number | null>(null);
  useEffect(() => {
    if (startedAt.current === null) startedAt.current = Date.now();
  }, []);

  if (form === undefined) {
    return (
      <PublicShell maxWidth={560}>
        <div role="status" aria-live="polite" style={{ display: "flex", alignItems: "center", gap: 10 }}>
          <DS.Spinner size={18} color="var(--text-secondary)" />
          <span style={{ font: "var(--type-body)" }}>Loading the form…</span>
        </div>
      </PublicShell>
    );
  }

  if (form === null) {
    return (
      <PublicShell>
        <Title>This form is closed</Title>
        <Lead style={{ marginBottom: 0 }}>The link may be old, or the team has stopped taking requests here. Ask them for a new link.</Lead>
      </PublicShell>
    );
  }

  if (done) {
    return (
      <PublicShell>
        <Title>Request sent</Title>
        <div role="status" style={{ font: "var(--type-body)", color: "var(--text-secondary)", margin: "8px 0 0", textWrap: "pretty" }}>
          Thanks, your request is in{done.key ? " (" + done.key + ")" : ""}. You&apos;ll get an email when it&apos;s done.
        </div>
      </PublicShell>
    );
  }

  const busy = phase !== "idle";
  const setValue = (id: string, value: CustomValue) => setCustom((c) => ({ ...c, [id]: value }));

  const pickFile = (e: ChangeEvent<HTMLInputElement>) => {
    const picked = e.target.files?.[0] ?? null;
    e.target.value = "";
    if (!picked) return;
    if (picked.size > MAX_FILE) {
      setError("Files can be up to 10 MB. " + picked.name + " is " + formatSize(picked.size) + ".");
      return;
    }
    setError("");
    setFile(picked);
  };

  const customPayload = () => {
    const out: Record<string, string | number | boolean | null> = {};
    for (const f of form.fields as Field[]) {
      const raw = custom[f.id];
      if (raw === undefined || raw === "") continue;
      if (f.type === "checkbox") out[f.id] = raw === true;
      else if (f.type === "number") {
        const n = Number(raw);
        out[f.id] = Number.isFinite(n) ? n : null;
      } else out[f.id] = String(raw).trim();
    }
    return out;
  };

  const submit = async (e: FormEvent) => {
    e.preventDefault();
    if (busy) return;
    const cleanEmail = email.trim();
    const cleanTitle = title.trim();
    const problems: { email?: string; title?: string } = {};
    if (!EMAIL_RE.test(cleanEmail)) problems.email = "Enter your email so they can reply.";
    if (!cleanTitle) problems.title = "Give your request a short title.";
    setInvalid(problems);
    if (problems.email || problems.title) {
      setError(problems.email || problems.title || "");
      return;
    }
    setError("");
    try {
      let attached: { storageId: Id<"_storage">; name: string } | null = null;
      if (file) {
        setPhase("uploading");
        setProgress(0);
        const url = await getUploadUrl({ token });
        attached = { storageId: await uploadFile(url, file, setProgress), name: file.name };
      }
      setPhase("sending");
      const res = await submitRequest({
        token,
        email: cleanEmail,
        title: cleanTitle,
        details: details.trim(),
        dueDate: due || null,
        custom: customPayload(),
        file: attached,
        website,
        elapsedMs: Date.now() - (startedAt.current ?? Date.now()),
      });
      setDone({ key: res.key });
    } catch (err) {
      setError(
        err instanceof ConvexError && typeof err.data === "string"
          ? err.data
          : "Couldn't send that. Check your connection and try again.",
      );
    } finally {
      setPhase("idle");
    }
  };

  const submitLabel = phase === "uploading" ? "Uploading… " + progress + "%" : phase === "sending" ? "Sending…" : "Send request";

  return (
    <PublicShell maxWidth={560} footer={<span>Powered by Taskeni</span>}>
      {form.workspaceName ? (
        <div style={{ font: "var(--type-eyebrow)", letterSpacing: "var(--tracking-caps)", textTransform: "uppercase", color: "var(--text-tertiary)", marginBottom: 8 }}>
          {form.workspaceName}
        </div>
      ) : null}
      <Title>{form.title || "Send a request"}</Title>
      <Lead style={{ whiteSpace: "pre-line" }}>{form.intro || "Tell the team what you need. You'll get an email when it's done."}</Lead>

      {error ? <Alert style={{ marginBottom: 16 }}>{error}</Alert> : null}

      <form onSubmit={submit} noValidate style={{ display: "flex", flexDirection: "column", gap: 16, margin: 0 }}>
        <DS.Input
          label="Your email" required size="lg" type="email" name="email" autoComplete="email" inputMode="email"
          placeholder="you@company.com" value={email} error={invalid.email} aria-required="true"
          onChange={(e: { target: { value: string } }) => { setEmail(e.target.value); setInvalid((p) => ({ ...p, email: undefined })); }}
        />
        <DS.Input
          label="Title" required size="lg" name="title" autoComplete="off" maxLength={300}
          placeholder="What do you need?" value={title} error={invalid.title} aria-required="true"
          onChange={(e: { target: { value: string } }) => { setTitle(e.target.value); setInvalid((p) => ({ ...p, title: undefined })); }}
        />
        <DS.Textarea size="lg"
          label="Details" name="details" rows={5} maxLength={5000}
          placeholder="Anything that helps: links, context, examples."
          value={details} onChange={(e: { target: { value: string } }) => setDetails(e.target.value)}
        />
        <DS.Input
          label="Needed by" size="lg" type="date" name="dueDate" value={due}
          onChange={(e: { target: { value: string } }) => setDue(e.target.value)}
        />

        {(form.fields as Field[]).map((f) => (
          <CustomField key={f.id} field={f} value={custom[f.id]} onChange={(v) => setValue(f.id, v)} />
        ))}

        <div>
          <div style={{ font: "var(--type-label)", color: "var(--text-secondary)", marginBottom: 6 }} id="file-label">
            Attachment <span style={{ color: "var(--text-tertiary)", fontWeight: 400 }}>(optional, up to 10 MB)</span>
          </div>
          <input ref={fileInput} type="file" onChange={pickFile} style={{ display: "none" }} aria-hidden="true" tabIndex={-1} />
          {file ? (
            <div style={{ display: "flex", alignItems: "center", gap: 10, padding: "10px 12px", borderRadius: "var(--radius-xl)", border: "1px solid var(--border-default)", background: "var(--surface-subtle)" }}>
              <DS.Icon name="paperclip" size={16} color="var(--text-secondary)" />
              <span style={{ flex: 1, minWidth: 0, font: "var(--type-body-sm)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                {file.name}
              </span>
              <span style={{ font: "var(--type-meta)", color: "var(--text-tertiary)", whiteSpace: "nowrap" }}>{formatSize(file.size)}</span>
              <DS.Button variant="subtle" size="sm" onClick={() => setFile(null)} disabled={busy} aria-label={"Remove " + file.name}>
                Remove
              </DS.Button>
            </div>
          ) : (
            <DS.Button variant="secondary" iconLeft="paperclip" onClick={() => fileInput.current?.click()} disabled={busy} aria-describedby="file-label">
              Attach a file
            </DS.Button>
          )}
          {phase === "uploading" ? (
            <div style={{ marginTop: 8 }} aria-hidden="true">
              <DS.ProgressBar value={progress} />
            </div>
          ) : null}
        </div>

        {/* Honeypot: hidden from people and screen readers; bots that fill it in are ignored. */}
        <div aria-hidden="true" style={visuallyHidden}>
          <label>
            Website
            <input type="text" name="website" tabIndex={-1} autoComplete="off" value={website} onChange={(e) => setWebsite(e.target.value)} />
          </label>
        </div>

        <DS.Button type="submit" variant="primary" size="lg" fullWidth loading={busy} style={{ marginTop: 4 }}>
          {submitLabel}
        </DS.Button>
        <span role="status" style={visuallyHidden}>{phase === "uploading" ? "Uploading your file" : phase === "sending" ? "Sending your request" : ""}</span>
      </form>
      {form.voting ? <RequestVotes token={token} emailHint={email} /> : null}
    </PublicShell>
  );
}

function CustomField({ field, value, onChange }: { field: Field; value: CustomValue | undefined; onChange: (v: CustomValue) => void }) {
  const id = useId();
  const text = typeof value === "string" ? value : "";
  const onText = (e: { target: { value: string } }) => onChange(e.target.value);

  if (field.type === "checkbox") {
    return <DS.Checkbox label={field.name} checked={value === true} onChange={(e: { target: { checked: boolean } }) => onChange(e.target.checked)} />;
  }
  if (field.type === "select") {
    return (
      <div>
        <label htmlFor={id} style={{ display: "block", marginBottom: 6, font: "var(--type-label)", color: "var(--text-secondary)" }}>
          {field.name}
        </label>
        <div style={{ ...DS.fieldShellStyle({ size: "lg", focused: false, invalid: false, disabled: false, hover: false }), position: "relative", padding: 0 }}>
          <select
            id={id}
            value={text}
            onChange={onText}
            style={{ appearance: "none", width: "100%", height: "100%", border: "none", background: "transparent", padding: "0 36px 0 14px", font: "inherit", color: "inherit", borderRadius: "inherit", cursor: "pointer" }}
          >
            <option value="">Choose…</option>
            {field.options.map((o) => (
              <option key={o} value={o}>{o}</option>
            ))}
          </select>
          <DS.Icon name="chevron-down" size={16} color="var(--text-tertiary)" style={{ position: "absolute", right: 12, top: "50%", transform: "translateY(-50%)", pointerEvents: "none" }} />
        </div>
      </div>
    );
  }
  const type = field.type === "number" ? "number" : field.type === "date" ? "date" : field.type === "url" ? "url" : "text";
  return (
    <DS.Input
      id={id} label={field.name} size="lg" type={type} value={text} onChange={onText} autoComplete="off"
      inputMode={field.type === "number" ? "decimal" : field.type === "url" ? "url" : undefined}
      placeholder={field.type === "url" ? "https://" : undefined} maxLength={1000}
    />
  );
}
