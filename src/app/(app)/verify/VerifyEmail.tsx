"use client";

/* /verify?token=… — confirms the email address from the link in the welcome message. Works signed in or out. */
import { useMutation } from "convex/react";
import { ConvexError } from "convex/values";
import { useSearchParams } from "next/navigation";
import { useEffect, useRef, useState } from "react";
import { api } from "../../../../convex/_generated/api";
import { DS } from "@/auth-view/ds";
import { Alert, ButtonLink, Lead, PublicShell, Title } from "@/auth-view/PublicShell";

type Result = { state: "confirmed" } | { state: "failed"; message: string };

const EXPIRED = "That confirmation link has expired or was already used. Sign in and send a new one from the banner.";

export default function VerifyEmail() {
  const token = useSearchParams().get("token") ?? "";
  const confirmEmail = useMutation(api.emails.confirmEmail);
  const [result, setResult] = useState<Result | null>(null);
  // The token works once, so the call must not repeat when Strict Mode runs effects twice.
  const started = useRef(false);

  useEffect(() => {
    if (!token || started.current) return;
    started.current = true;
    confirmEmail({ token })
      .then(() => setResult({ state: "confirmed" }))
      .catch((err) =>
        setResult({ state: "failed", message: err instanceof ConvexError && typeof err.data === "string" ? err.data : EXPIRED }),
      );
  }, [token, confirmEmail]);

  if (!token) {
    return (
      <PublicShell>
        <Title>Link not valid</Title>
        <Lead>This confirmation link is missing its code. Open the link from the email again, or sign in and send a new one.</Lead>
        <ButtonLink href="/">Open Taskeni</ButtonLink>
      </PublicShell>
    );
  }

  if (!result) {
    return (
      <PublicShell>
        <div role="status" aria-live="polite" style={{ display: "flex", alignItems: "center", gap: 10 }}>
          <DS.Spinner size={18} color="var(--text-secondary)" />
          <span style={{ font: "var(--type-body)" }}>Confirming your email…</span>
        </div>
      </PublicShell>
    );
  }

  if (result.state === "confirmed") {
    return (
      <PublicShell>
        <Title>Your email is confirmed</Title>
        <Lead>Thanks. You&apos;ll get Taskeni notifications at this address.</Lead>
        <ButtonLink href="/">Open Taskeni</ButtonLink>
      </PublicShell>
    );
  }

  return (
    <PublicShell>
      <Title>Link expired</Title>
      <Alert style={{ margin: "14px 0 22px" }}>{result.message}</Alert>
      <ButtonLink href="/">Open Taskeni</ButtonLink>
    </PublicShell>
  );
}
